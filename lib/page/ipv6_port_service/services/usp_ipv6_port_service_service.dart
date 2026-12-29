import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/errors/usp_error.dart';
import 'package:privacy_gui/core/usp/models/usp_row_id.dart';
import 'package:privacy_gui/generated/ipv6port_service.g.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/page/_shared/utils/firewall_chain_pick.dart';
import 'package:privacy_gui/page/_shared/services/batch_tally.dart';
import 'package:privacy_gui/page/ipv6_port_service/models/ipv6_port_service_page_data.dart';
import 'package:privacy_gui/page/ipv6_port_service/models/ipv6_port_service_ui_model.dart';

/// Also read by the dashboard's Firewall card through
/// `ipv6PortServiceDataProvider` (#1130), so a missing client is a
/// [ServiceError], as for the firewall and port forwarding services the
/// dashboard reads.
final uspIpv6PortServiceServiceProvider =
    Provider<UspIpv6PortServiceService>((ref) {
  final usp = ref.read(uspClientProvider);
  if (usp == null) {
    throw const ServiceNotInitializedError(detail: 'USP service not available');
  }
  return UspIpv6PortServiceService(usp);
});

/// Service layer for IPv6 Port Service — encapsulates codegen CRUD + transform + validation.
class UspIpv6PortServiceService {
  final UspClient _usp;

  UspIpv6PortServiceService(this._usp);
  // ---------------------------------------------------------------------------
  // CRUD
  // ---------------------------------------------------------------------------

  /// Fetch IPv6 port service rules and transform to UI models.
  Future<List<Ipv6PortServiceRuleUIModel>> fetch() async =>
      (await fetchPage()).rules;

  /// Fetch the rules the page lists, with the descriptions of every firewall
  /// rule it does not list, which the rule dialog checks a description
  /// against.
  Future<Ipv6PortServicePageData> fetchPage() async {
    try {
      final data = await Ipv6PortService.fetch(_usp);
      return Ipv6PortServicePageData(
        rules: buildRuleUIModels(data),
        hiddenRuleDescriptions: {
          for (final r in _defaultChainRules(data))
            if (!_isListed(r) && r.description.isNotEmpty) r.description,
        },
      );
    } catch (e) {
      throw mapUspErrorToServiceError(e);
    }
  }

  /// Batch save: diff original vs current, then Delete, Set and Add.
  ///
  /// Every step runs; any failed step fails the batch once they are done
  /// ([WriteRefusedError] when every step failed, otherwise
  /// [WritePartlyRefusedError]), with the reason the router named. FW refuses a rule
  /// that breaks FWDEV#204's checks (feed_usp#50), and the batch used to log
  /// that and report success. Counts are returned only when every step
  /// succeeded.
  Future<({int added, int updated, int deleted})> saveBatch({
    required List<Ipv6PortServiceRuleUIModel> original,
    required List<Ipv6PortServiceRuleUIModel> current,
  }) async {
    try {
      final tally = BatchTally('[IPv6PortService]');

      // 1. Delete (in original, not in current)
      final currentPaths = <String>{
        for (final r in current)
          if (r.rowId != null) r.rowId!.serviceValue,
      };
      final toDelete = original
          .where((r) =>
              r.rowId != null && !currentPaths.contains(r.rowId?.serviceValue))
          .toList();

      // Delete in reverse instance order to avoid firmware renumbering issues
      for (final r in toDelete.reversed) {
        final result = await writeOrUnanswered(
            () => Ipv6PortService.deleteRules(_usp, [r.rowId!.serviceValue]));
        tally.record('Delete', UspResultParser.parseDeleteResult(result));
      }

      // 2. Update (same path, different content), before Add: a rule renamed
      // or moved off a port in this save frees it for a rule added in it,
      // and FW checks an Add against the rules as they are when it arrives.
      final originalByPath = <String, Ipv6PortServiceRuleUIModel>{
        for (final r in original)
          if (r.rowId != null) r.rowId!.serviceValue: r,
      };

      final toUpdate = <Ipv6PortServiceRuleUpdate>[];
      for (final cur in current) {
        if (cur.rowId == null) continue;
        final orig = originalByPath[cur.rowId!.serviceValue];
        if (orig == null) continue;
        if (cur != orig) {
          toUpdate.add(Ipv6PortServiceRuleUpdate(
            instancePath: cur.rowId!.serviceValue,
            enable: cur.enabled,
            description: cur.description,
            destIp: cur.ipv6Address,
            destPort: cur.startPort,
            destPortRangeMax: cur.endPort,
            protocol: mapDisplayToIana(cur.protocol),
            // FW runs its checks when Target is written, so it goes last.
            target: 'Accept',
          ));
        }
      }

      if (toUpdate.isNotEmpty) {
        final result = await writeOrUnanswered(
            () => Ipv6PortService.updateRules(_usp, toUpdate));
        tally.record('Update', UspResultParser.parseSetResult(result));
      }

      // 3. Add (instancePath == null → new)
      final toAdd = current.where((r) => r.rowId == null).toList();
      if (toAdd.isNotEmpty) {
        final chainPath = await _defaultChainPath();
        final result = await writeOrUnanswered(() => Ipv6PortService.addRules(
              _usp,
              toAdd
                  .map((r) => Ipv6PortServiceRuleAdd(
                        parentInstancePath: chainPath,
                        enable: r.enabled,
                        description: r.description,
                        ipVersion: 6,
                        destIp: r.ipv6Address,
                        destPort: r.startPort,
                        destPortRangeMax: r.endPort,
                        protocol: mapDisplayToIana(r.protocol),
                        // FW runs its checks when Target is written, so it
                        // goes last.
                        target: 'Accept',
                      ))
                  .toList(),
            ));
        await tally.recordAdd(_usp, 'Add', result);
      }

      tally.throwIfAnyFailed();

      return (
        added: toAdd.length,
        updated: toUpdate.length,
        deleted: toDelete.length,
      );
    } catch (e) {
      if (e is ServiceError) rethrow;
      throw mapUspErrorToServiceError(e);
    }
  }

  // ---------------------------------------------------------------------------
  // Protocol IANA <-> display mapping
  // ---------------------------------------------------------------------------

  static const _ianaToDisplay = {
    6: 'TCP',
    17: 'UDP',
    255: 'Both',
  };

  static const _displayToIana = {
    'TCP': 6,
    'UDP': 17,
    'Both': 255,
  };

  /// Convert display name to IANA protocol number.
  int mapDisplayToIana(String display) => _displayToIana[display] ?? 255;

  /// Convert IANA protocol number to display name.
  String mapIanaToDisplay(int iana) => _ianaToDisplay[iana] ?? 'Both';

  // ---------------------------------------------------------------------------
  // Build UI models
  // ---------------------------------------------------------------------------

  // ---------------------------------------------------------------------------
  // System rule filtering
  // ---------------------------------------------------------------------------

  /// System/firmware rules have CreationDate set to the zero epoch value
  /// (`0001-01-01T00:00:00Z`). User-created rules always have a real timestamp.
  static final _systemRuleCreationDate = DateTime.parse('0001-01-01T00:00:00Z');

  /// Filter to IPv6 user rules (IPVersion == 6, Target == Accept,
  /// not a system rule by CreationDate) and transform to UI models.
  List<Ipv6PortServiceRuleUIModel> buildRuleUIModels(Ipv6PortService data) {
    return _defaultChainRules(data)
        .where(_isListed)
        .map((r) => Ipv6PortServiceRuleUIModel(
              rowId: uspRowId(r.instancePath),
              enabled: r.enable,
              description: r.description,
              ipv6Address: r.destIp,
              protocol: mapIanaToDisplay(r.protocol),
              startPort: r.destPort,
              endPort: r.destPortRangeMax,
            ))
        .toList();
  }

  /// The rules of the `Defaults Configuration` chain, where the router keeps
  /// these rules; none when the router lists no such chain.
  static List<Ipv6PortServiceRule> _defaultChainRules(Ipv6PortService data) =>
      defaultFirewallChainOf(data.items, (c) => c.name)?.rules ??
      const <Ipv6PortServiceRule>[];

  /// The path new rules are added under: the default chain's.
  Future<String> _defaultChainPath() async {
    final chain = defaultFirewallChainOf(
        (await Ipv6PortService.fetch(_usp)).items, (c) => c.name);
    if (chain == null) {
      throw const ResourceNotFoundError(
          detail: 'No $defaultFirewallChainName chain on the router');
    }
    return chain.instancePath;
  }

  static bool _isListed(Ipv6PortServiceRule r) =>
      r.ipVersion == 6 &&
      r.target == 'Accept' &&
      r.creationDate != _systemRuleCreationDate;
}
