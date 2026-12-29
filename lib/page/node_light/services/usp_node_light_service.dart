import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/errors/usp_error.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/core/utils/logger.dart';
import 'package:privacy_gui/generated/leds.g.dart';
import 'package:privacy_gui/page/node_light/models/night_mode_schedule.dart';
import 'package:privacy_gui/page/node_light/models/node_light_ui_model.dart';
import 'package:privacy_gui/page/node_light/services/led_row_key_parser.dart';

final uspNodeLightServiceProvider = Provider<UspNodeLightService>((ref) {
  final usp = ref.read(uspClientProvider);
  if (usp == null) {
    throw const ServiceNotInitializedError(detail: 'USP service not available');
  }
  return UspNodeLightService(usp);
});

/// Reads and writes the router's node lights, `Device.LEDs.LED.{i}`, as
/// FL-WRT's ledsmngr serves them (linksys/feed_usp#81, #897).
///
/// The whole table is one Get. Rows are matched to nodes by [LedRowKey] and
/// never by instance number: ledsmngr numbers the table 1..N in topology order
/// on every read, so a node joining or leaving shifts every row after it. A
/// write therefore reads the table again first, from the router and not from
/// the throttler's cache, and sends its Set to the row that read names.
class UspNodeLightService {
  final UspClient _usp;

  UspNodeLightService(this._usp);

  static const _tag = '[USP][NodeLight]';

  /// The table as it is now.
  ///
  /// [fresh] drops the throttler's GET cache first, as for a page that opens
  /// to show what the router holds rather than what was read seconds ago.
  ///
  /// A router without `Device.LEDs` answers each path with 7026, which the
  /// client leaves out, so the table reads empty: that is
  /// [NodeLightsUIModel.unsupported], not an error. A
  /// [ResourceNotFoundError] reads the same, should a firmware refuse the Get
  /// as a whole instead. Any other failure throws a [ServiceError].
  Future<NodeLightsUIModel> fetch({bool fresh = false}) async {
    try {
      return _toUIModel(await _readRows(fresh: fresh));
    } on ResourceNotFoundError catch (e) {
      logger.d('$_tag no Device.LEDs on this router: $e');
      return const NodeLightsUIModel.unsupported();
    }
  }

  /// Starts ([on] true) or stops the blink on [node]'s `Identified_LED` row.
  ///
  /// Starting again while it blinks restarts the firmware's 20 s. The row is
  /// found on a fresh read; a node the router no longer lists a row for throws
  /// [ResourceNotFoundError] without writing anything. The firmware refuses
  /// an agent it can no longer reach with 9007, which throws as a
  /// [NodeUnreachableError].
  Future<void> setBlink(NodeLightTarget node, {required bool on}) async {
    final rows = await _readRows(fresh: true);
    final row = rows
        .where((r) => r.key.kind == LedRowKind.identify && r.key.matches(node))
        .firstOrNull;
    if (row == null) {
      throw ResourceNotFoundError(
          detail: 'no Identified_LED row for ${node.alMac}');
    }
    try {
      await _set(
        'Blink ${on ? 'start' : 'stop'}',
        () => Leds.update(
            _usp, [LedUpdate(instancePath: row.instancePath, enabled: on)]),
      );
    } on WriteRefusedError catch (e) {
      // ledsmngr's answer for an agent it can no longer reach (#2169: the
      // view read this code before).
      if (e.refusals.any((r) => r.code == 9007)) {
        throw NodeUnreachableError(code: 9007, detail: e.summary);
      }
      rethrow;
    }
  }

  /// Writes [target] to the controller's `night_mode_LED` row (#1900).
  ///
  /// The row and its ranges are read fresh first. Then, with the fewest Sets
  /// that get there:
  /// - On is `Enable=false`, or nothing when night mode is already off.
  /// - Off or Scheduled that the stored ranges already express is
  ///   `Enable=true`, or nothing when it is already on.
  /// - Otherwise three Sets, each its own request, in this order:
  ///   `Enable=false` (skipped when already false), every range's `Color`
  ///   and `Duration`, then `Enable=true`. The firmware refuses range edits
  ///   while night mode is on, and checks the 24 h sum on `Enable=true`.
  ///
  /// The window is laid out over the ranges the router already has
  /// ([rangesFor]): they cannot be added or removed over USP. A target they
  /// cannot express, or an unrepresentable one, throws [InvalidInputError]
  /// before anything is written; a router without the row throws
  /// [ResourceNotFoundError].
  ///
  /// A step that fails after an earlier one landed throws
  /// [SavePartlyAppliedError] around the step's own error: night mode may be
  /// left off, or its ranges partly changed. Nothing is rolled back; saving
  /// again retries. The caller reads the router again to show what it holds.
  Future<void> saveNightMode(NightModeSetting target) async {
    final row = (await _readRows(fresh: true))
        .where((r) => r.key.kind == LedRowKind.nightMode)
        .firstOrNull;
    if (row == null) {
      throw const ResourceNotFoundError(detail: 'no night_mode_LED row');
    }
    final led = row.led;
    final stored = _toNightMode(led);

    Future<void> enable(bool on) => _set(
          'Night mode ${on ? 'enable' : 'disable'}',
          () => Leds.update(
              _usp, [LedUpdate(instancePath: led.instancePath, enabled: on)]),
        );

    if (target.choice == NightModeChoice.on) {
      if (stored.enabled) await enable(false);
      return;
    }

    final wanted = target.darkHours;
    if (wanted == null) {
      throw const InvalidInputError(
          detail: 'night mode target is not one window');
    }
    if (listEquals(darkHoursOf(stored.ranges), wanted)) {
      if (!stored.enabled) await enable(true);
      return;
    }

    final elements = [...led.cycleElements]
      ..sort((a, b) => a.order.compareTo(b.order));
    final ranges = rangesFor(target, elements.length);
    if (ranges == null) {
      throw InvalidInputError(
          detail: '${target.window} does not fit in ${elements.length} '
              'ranges');
    }

    var applied = false;
    try {
      if (stored.enabled) {
        await enable(false);
        applied = true;
      }
      await _set(
        'Night mode ranges',
        () => Leds.updateCycleElements(_usp, [
          for (final (i, element) in elements.indexed)
            LedCycleElementUpdate(
              instancePath: element.instancePath,
              color: ranges[i].dark ? '000000' : 'FFFFFF',
              duration: ranges[i].hours * _msPerHour,
            ),
        ]),
      );
      applied = true;
      await enable(true);
    } on ServiceError catch (e) {
      if (!applied) rethrow;
      logger.e('$_tag night mode save stopped part-way', error: e);
      throw SavePartlyAppliedError(e);
    }
  }

  static const _msPerHour = 3600000;

  /// Every row whose Alias or Name says what it is, with its key. A row that
  /// says neither is not one ledsmngr serves, and is skipped.
  Future<List<_LedRow>> _readRows({required bool fresh}) async {
    try {
      if (fresh) _usp.throttler?.clearCache();
      final leds = await Leds.fetch(_usp);
      final rows = <_LedRow>[];
      for (final led in leds.items) {
        final key = parseLedRowKey(alias: led.alias, name: led.name);
        if (key == null) {
          logger.w('$_tag ${led.instancePath} names no node light: '
              'Alias "${led.alias}", Name "${led.name}"');
          continue;
        }
        rows.add(_LedRow(key: key, led: led));
      }
      return rows;
    } catch (e) {
      if (e is ServiceError) rethrow;
      throw mapUspErrorToServiceError(e);
    }
  }

  NodeLightsUIModel _toUIModel(List<_LedRow> rows) {
    final night =
        rows.where((r) => r.key.kind == LedRowKind.nightMode).firstOrNull;
    return NodeLightsUIModel(
      identifyLights: [
        for (final r in rows)
          if (r.key.kind == LedRowKind.identify) r.key,
      ],
      nightMode: night == null ? null : _toNightMode(night.led),
    );
  }

  NightModeLightUIModel _toNightMode(Led led) {
    final elements = [...led.cycleElements]
      ..sort((a, b) => a.order.compareTo(b.order));
    return NightModeLightUIModel(
      enabled: led.enabled,
      ranges: [
        for (final e in elements)
          NightModeRangeUIModel(
            isDark: e.color.toUpperCase() == '000000',
            durationMs: e.duration,
          ),
      ],
    );
  }

  /// Sends one Set and throws when the router refused any of it.
  Future<void> _set(
    String what,
    Future<Map<String, dynamic>> Function() send,
  ) async {
    try {
      final parsed = UspResultParser.parseSetResult(await send());
      switch (parsed) {
        case UspSuccess():
          return;
        case UspPartialSuccess(:final errorSummary, :final failures):
          throw WritePartlyRefusedError(
            summary: '$what partial failure: $errorSummary',
            refusals: writeRefusalsOf(failures),
          );
        case UspFailure(:final errorSummary, :final errors):
          throw WriteRefusedError(
            summary: '$what failed: $errorSummary',
            refusals: writeRefusalsOf(errors),
          );
      }
    } catch (e) {
      if (e is ServiceError) rethrow;
      throw mapUspErrorToServiceError(e);
    }
  }
}

/// One row as read, with the instance path a Set right after the read goes
/// to. Private: a path is never kept past the operation that read it.
class _LedRow {
  const _LedRow({required this.key, required this.led});

  final LedRowKey key;
  final Led led;

  String get instancePath => led.instancePath;
}
