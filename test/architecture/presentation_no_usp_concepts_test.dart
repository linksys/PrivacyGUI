// constitution.md §5.4.5: above the service layer, no file holds a USP concept.
// Under `lib/page/`, a file outside a `services/` directory may not import,
// name, or hold a value of anything declared in `lib/core/usp/` or
// `lib/generated/`; and may not carry a TR-181 path as a string. The services
// keep USP; everything above them sees plain data. (A rule against branching
// on ServiceError's USP-only failure types went with those types in #2169:
// a write refusal is the neutral `WriteRefusedError` / `WritePartlyRefusedError`
// now.)
//
// Why a resolved analysis and not a grep of imports: Dart needs an import only
// to *name* a type. `final r = service.run(); r.status` reads a USP type the
// file never imports, so an import rule is satisfied by deleting the import and
// writing `final`. This test asks the analyzer what each identifier, type and
// expression resolves to, so a USP type counts wherever it surfaces — inferred,
// passed through, re-exported or reached through a member.
//
// Two rules are by name because a type cannot carry them: an instance path is
// a `String`, so `instancePath` (and any `…InstancePath`) is refused as an
// identifier, and a string literal starting `Device.` is refused as a TR-181
// path. `outputArgs`, the raw output map of a USP Operate, goes by name too.
//
// A `RowId` (`lib/core/data/row_id.dart`, #2168) is what replaces an instance
// path above the service layer, and it is only opaque if nothing up there can
// open it: creating one (`RowId.fromService`), reading its value
// (`serviceValue`) and turning it into a string (interpolation, `toString()`)
// are refused outside `services/`.
//
// Under `lib/page/`, scope grows one feature directory at a time and never
// shrinks. A directory in [_scanned] must hold no USP concept; a directory that
// holds none must be in [_scanned] — so cleaning a directory forces it onto the
// list, and taking a clean one off fails. There is no allowlist there: a file
// is fixed, never exempted. A listed directory that no longer exists (the
// feature was deleted) is skipped, so a deletion on another line does not turn
// this red. Every feature directory is listed now (#2166).
//
// Outside `lib/page/` (#2188), the same rules read every file under `lib/`
// except [_outsideUnread], and the files that may hold a USP concept are a
// closed list, [_uspSurface]: the replacement surface, what changes with the
// backend below the services. That list only shrinks; see its comment.
//
// Outside it, each a known gap rather than an oversight:
// - Coupling no name or type shows: a provider that assumes write, read back,
//   then confirm, or that joins rows by the shape of a path it never sees; a
//   TR-181 value (`'Up'`, `'2.4GHz'`) or a USP fault code held in a plain
//   `String` or `int` (#2189, #2190).
// - Using `UspFormatters` (`lib/core/utils/`) is not a USP concept: it is the
//   facade that keeps views off the codegen `Transforms`, and only its name
//   says USP. The file itself is on [_uspSurface], because it imports them.
//
// The two older guards stay: `generated_types_only_in_services_test.dart` and
// `presentation_no_service_import_test.dart` check narrower rules of their own.
//
// `USP_GUARD_REPORT=1` prints the remaining count per directory under
// `lib/page/`, and per file outside it.
@Timeout(Duration(minutes: 5))
library;

import 'dart:io';

import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:analyzer/diagnostic/diagnostic.dart';
import 'package:analyzer/file_system/overlay_file_system.dart';
import 'package:analyzer/file_system/physical_file_system.dart';
import 'package:flutter_test/flutter_test.dart';

/// Feature directories under `lib/page/` that hold no USP concept outside
/// `services/`. Only grows; see the header.
const _scanned = <String>{
  '_shared',
  'add_nodes',
  'admin',
  'administration',
  'advanced_settings',
  'ai_assistant',
  'apps',
  'channel_finder',
  'dashboard',
  'ddns',
  'devices',
  'dhcp',
  'dmz',
  'firewall',
  'firmware_update',
  'instant_privacy',
  'instant_safety',
  'instant_setup',
  'internet_settings',
  'ipv6_port_service',
  'landing',
  'local_network',
  'login',
  'mac_filter',
  'menu',
  'models',
  'node_light',
  'notification_history',
  'port_forwarding',
  'remote_assistance',
  'shell',
  'static_routing',
  'statistics',
  'support',
  'system_log',
  'theme_studio',
  'topology',
  'unified_diagnostics',
  'wifi_settings',
};

/// Where the rule outside `lib/page/` does not look: the USP layer itself, the
/// codegen API, and the localizations `gen-l10n` writes from the ARB files
/// (generated, ignored by git, and full of message strings that are not code).
const _outsideUnread = ['lib/core/usp/', 'lib/generated/', 'lib/l10n/gen/'];

/// The files outside `lib/page/` that may hold a USP concept, each with why.
///
/// This is the replacement surface: what has to change, besides `lib/core/usp/`
/// and `lib/generated/`, when the backend below the services is replaced. It
/// equals what the analysis finds, both ways: a file that holds a USP concept
/// and is not listed fails, and a listed file that holds none (or no longer
/// exists) fails until it comes off. So the list only shrinks: a new file that
/// needs the router reaches it through a facade below or a feature service.
const _uspSurface = <String, String>{
  // Neutral facades whose USP body lives in lib/core/usp/ (#2167, #2171).
  'lib/core/data/data_invalidation_provider.dart':
      'the invalidation feed, built on the SSE invalidation source',
  'lib/core/data/live_updates_provider.dart':
      'the live-updates providers, built on the SSE manager and bootstrap',
  'lib/core/data/router_session_provider.dart':
      'the router session facade, built on the USP router session',
  // Mode strategies (constitution Article XVII): what each mode wires below.
  'lib/core/mode/impl/local_credential_strategy.dart':
      'local credentials: the USP auth coordinator and client',
  'lib/core/mode/impl/local_session_strategy.dart':
      'local session: the USP auth coordinator',
  'lib/core/mode/impl/local_transport_strategy.dart':
      'local transport: the bridge client, its endpoints and SSE strategy',
  'lib/core/mode/impl/remote_credential_strategy.dart':
      'remote credentials: the USP auth coordinator and client',
  'lib/core/mode/impl/remote_session_strategy.dart':
      'remote session: the Remote Assistance provider in lib/core/usp/',
  'lib/core/mode/impl/remote_transport_strategy.dart':
      'remote transport: the bridge client, remote reads and SSE strategy',
  'lib/framework/mode/bridge_config.dart':
      'the bridge endpoints and client the transport contract hands out',
  'lib/framework/mode/credential_strategy.dart':
      'the credential contract: USP auth behavior and client',
  'lib/framework/mode/transport_strategy.dart':
      'the transport contract: the bridge client and SSE strategy',
  // Session, auth and connection state.
  'lib/providers/auth/auth_provider.dart':
      'login and logout: the USP auth coordinator, auth gate and SSE manager',
  'lib/providers/remote_access/remote_access_provider.dart':
      'the remote session ticket from the SSE session auth gate',
  'lib/core/session/providers/session_provider.dart':
      'the session reads the USP client to bootstrap device info',
  'lib/core/session/services/session_service.dart':
      'device info and endpoint ID read over the USP client',
  'lib/core/connection/providers/app_connection_state_provider.dart':
      'connection state from the USP client and SSE manager',
  // Device identity and capability.
  'lib/core/capability/capability_source.dart':
      'probes capabilities with a GET over the USP client',
  'lib/core/capability/capability_resolver.dart':
      'the TR-181 path that proves each capability',
  'lib/core/models/device_info.dart':
      'NodeDeviceInfo is built from the codegen SystemInfo',
  // Helpers below the services that do not live in lib/core/usp/.
  'lib/core/utils/usp_formatters.dart':
      'the facade that keeps views off the codegen Transforms',
  'lib/core/utils/tr181_path.dart':
      'TR-181 path helpers that only services and lib/core/usp/ use',
  // App bootstrap.
  'lib/main.dart': 'aborts the previous bridge session before the app runs',
  'lib/di.dart': 'registers the boot-time USP client',
  'lib/app.dart': 'reconnects the SSE manager when the app resumes',
};

/// Libraries whose declarations are USP concepts.
const _uspLibraryPrefixes = [
  'package:privacy_gui/core/usp/',
  'package:privacy_gui/generated/',
];

/// Where `RowId` is declared. Its value is for services only.
const _rowIdLibrary = 'package:privacy_gui/core/data/row_id.dart';

/// The same file from the package root. Rule 6 is not read there: the class
/// that declares `serviceValue` reads it, in its own `toString()`.
const _rowIdFile = 'lib/core/data/row_id.dart';

/// The `RowId` members only a service may use.
const _rowIdServiceMembers = {'fromService', 'serviceValue'};

/// Identifiers that carry a USP concept in a plain type.
bool _isUspName(String name) =>
    name == 'instancePath' ||
    name.endsWith('InstancePath') ||
    name == 'outputArgs';

/// Where the probe files of the self-test live. Never on disk: they exist only
/// as overlays, so the physical scan below never sees them.
const _probeDir = 'zz_usp_guard_probe';

/// The probe files, keyed by path relative to the package root. Each `flag_*`
/// file holds exactly one kind of USP concept; `clean.dart` holds near misses.
const _probes = <String, String>{
  'lib/core/usp/$_probeDir.dart': '''
class ZzUspGuardProbe {
  int get value => 1;
}

ZzUspGuardProbe zzMakeUspGuardProbe() => ZzUspGuardProbe();
''',
  // A service may hold USP; it hands the type up without the caller naming it.
  'lib/page/$_probeDir/services/zz_probe_service.dart': '''
import 'package:privacy_gui/core/data/row_id.dart';
import 'package:privacy_gui/core/usp/$_probeDir.dart';

ZzUspGuardProbe zzProbeFromService() => zzMakeUspGuardProbe();

// A service may create a RowId and read it back.
RowId zzRowFromService() => const RowId.fromService('x', identity: 'x');
String zzRowValue(RowId id) => id.serviceValue;
''',
  'lib/page/$_probeDir/flag_import.dart': '''
import 'package:privacy_gui/core/usp/$_probeDir.dart';

int zzRead() => zzMakeUspGuardProbe().value;
''',
  // No import of lib/core/usp/: the type arrives inferred.
  'lib/page/$_probeDir/flag_inferred.dart': '''
import 'services/zz_probe_service.dart';

int zzRead() {
  final probe = zzProbeFromService();
  return probe.value;
}
''',
  'lib/page/$_probeDir/flag_instance_path.dart': '''
class ZzRow {
  const ZzRow(this.instancePath);
  final String instancePath;
}
''',
  'lib/page/$_probeDir/flag_path_literal.dart': '''
String zzPath(int i) => 'Device.WiFi.SSID.\$i.';
''',
  'lib/page/$_probeDir/flag_row_id_read.dart': '''
import 'package:privacy_gui/core/data/row_id.dart';

String zzRead(RowId id) => id.serviceValue;
''',
  'lib/page/$_probeDir/flag_row_id_create.dart': '''
import 'package:privacy_gui/core/data/row_id.dart';

RowId zzMake() => const RowId.fromService('x', identity: 'x');
''',
  'lib/page/$_probeDir/flag_row_id_string.dart': '''
import 'package:privacy_gui/core/data/row_id.dart';

String zzLabel(RowId id) => 'row \$id';
String zzText(RowId id) => id.toString();
''',
  'lib/page/$_probeDir/clean.dart': '''
// import 'package:privacy_gui/core/usp/$_probeDir.dart';
import 'package:privacy_gui/core/data/row_id.dart';
import 'package:privacy_gui/core/errors/service_error.dart';

/// A doc comment may mention [instancePath] and `Device.WiFi.`.
const zzLabel = 'Device name';

bool zzIsTimeout(Object e) => e is TimeoutError;
bool zzIsPartial(Object e) => e is WritePartlyRefusedError;

// What may be done with a RowId above the service layer.
bool zzSame(RowId a, RowId b) => a == b;
final zzByRow = <RowId, int>{};
''',
  // Outside lib/page/, the same rules hold; a file may hold a USP concept only
  // if [_uspSurface] lists it.
  'lib/core/$_probeDir/flag_import.dart': '''
import 'package:privacy_gui/core/usp/$_probeDir.dart';

int zzRead() => zzMakeUspGuardProbe().value;
''',
  'lib/core/$_probeDir/flag_row_id_read.dart': '''
import 'package:privacy_gui/core/data/row_id.dart';

String zzRead(RowId id) => id.serviceValue;
''',
  'lib/core/$_probeDir/clean.dart': '''
import 'package:privacy_gui/core/data/row_id.dart';

bool zzSame(RowId a, RowId b) => a == b;
''',
};

/// One finding: `path:line: reason`.
typedef _Finding = String;

class _Scan {
  _Scan(this.byFile, this.outside, this.errorsByFile, this.probeFindings);

  /// Findings per scanned file, path relative to the package root. Every
  /// non-service file under `lib/page/` has an entry, empty when clean.
  final Map<String, Set<_Finding>> byFile;

  /// The same for every file under `lib/` outside `lib/page/` and
  /// [_outsideUnread].
  final Map<String, Set<_Finding>> outside;

  /// Resolution errors per file, from both scans. A file the analyzer cannot
  /// resolve has elements it cannot see, so the guard would be blind there.
  final Map<String, List<String>> errorsByFile;

  /// Findings per probe file, same shape as [byFile].
  final Map<String, Set<_Finding>> probeFindings;

  /// The feature directory of a `lib/page/` path: its first segment under it.
  static String featureOf(String path) => path.split('/')[2];

  Map<String, int> countByFeature() {
    final counts = <String, int>{};
    byFile.forEach((path, findings) {
      counts.update(featureOf(path), (n) => n + findings.length,
          ifAbsent: () => findings.length);
    });
    return counts;
  }

  static Future<_Scan> run() async {
    final root = Directory.current.absolute.path;
    final flutterRoot = Platform.environment['FLUTTER_ROOT'];
    if (flutterRoot == null) {
      fail('FLUTTER_ROOT is not set; run this through `flutter test`, which '
          'sets it, so the analyzer can find the Dart SDK.');
    }

    final resources =
        OverlayResourceProvider(PhysicalResourceProvider.INSTANCE);
    for (final entry in _probes.entries) {
      resources.setOverlay('$root/${entry.key}',
          content: entry.value, modificationStamp: 0);
    }
    final collection = AnalysisContextCollection(
      includedPaths: ['$root/lib'],
      resourceProvider: resources,
      sdkPath: '$flutterRoot/bin/cache/dart-sdk',
    );
    final session = collection.contextFor('$root/lib/main.dart').currentSession;

    Future<(Set<_Finding>, List<String>)> scanFile(String relative) async {
      final result = await session.getResolvedUnit('$root/$relative');
      if (result is! ResolvedUnitResult) {
        return (<_Finding>{}, ['not resolved: ${result.runtimeType}']);
      }
      final errors = result.diagnostics
          .where((d) => d.severity == Severity.error)
          .map((d) => '${d.diagnosticCode.lowerCaseName}: ${d.message}')
          .toList();
      final collector = _Collector(relative, result.unit);
      result.unit.accept(collector);
      collector.scanTokens();
      return (collector.findings, errors);
    }

    final byFile = <String, Set<_Finding>>{};
    final outside = <String, Set<_Finding>>{};
    final errorsByFile = <String, List<String>>{};
    final files = Directory('$root/lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .map((f) => f.path.substring(root.length + 1))
        .where(_isScanned)
        .toList()
      ..sort();
    for (final relative in files) {
      final (findings, errors) = await scanFile(relative);
      (isPage(relative) ? byFile : outside)[relative] = findings;
      if (errors.isNotEmpty) errorsByFile[relative] = errors;
    }

    final probeFindings = <String, Set<_Finding>>{};
    for (final relative in _probes.keys) {
      if (!relative.contains('/$_probeDir/')) continue;
      if (!_isScanned(relative)) continue;
      final (findings, errors) = await scanFile(relative);
      if (errors.isNotEmpty) fail('probe $relative does not resolve: $errors');
      probeFindings[relative] = findings;
    }

    return _Scan(byFile, outside, errorsByFile, probeFindings);
  }

  static bool isPage(String path) => path.startsWith('lib/page/');

  /// Whether a file under `lib/` is read: under `lib/page/`, every file outside
  /// a `services/` directory; elsewhere, every file outside [_outsideUnread].
  static bool _isScanned(String path) => isPage(path)
      ? !path.split('/').contains('services')
      : !_outsideUnread.any(path.startsWith);
}

/// Files outside `lib/page/` that hold a USP concept but are not on [surface].
List<_Finding> _unlisted(
  Map<String, Set<_Finding>> outside,
  Map<String, String> surface,
) =>
    [
      for (final entry in outside.entries)
        if (!surface.containsKey(entry.key)) ...entry.value,
    ]..sort();

/// Entries of [surface] whose file holds no USP concept, or is not there.
List<String> _stale(
  Map<String, Set<_Finding>> outside,
  Map<String, String> surface,
) =>
    [
      for (final path in surface.keys)
        if (outside[path]?.isNotEmpty != true) path,
    ]..sort();

/// Collects the USP concepts in one resolved unit.
class _Collector extends GeneralizingAstVisitor<void> {
  _Collector(this.path, this.unit);

  final String path;
  final CompilationUnit unit;
  final findings = <_Finding>{};

  /// Whether rule 6 (what may be done with a `RowId`) is read in this file.
  late final bool _readsRowIdRule = path != _rowIdFile;

  void _add(int offset, String reason) {
    final line = unit.lineInfo.getLocation(offset).lineNumber;
    findings.add('$path:$line: $reason');
  }

  /// The top-level declaration an element belongs to, for the message.
  static Element _topLevel(Element e) {
    var current = e;
    while (current.enclosingElement != null &&
        current.enclosingElement is! LibraryElement) {
      current = current.enclosingElement!;
    }
    return current;
  }

  static String? _reasonForElement(Element? e) {
    if (e == null) return null;
    final uri = e.library?.uri.toString();
    if (uri == null) return null;
    final top = _topLevel(e);
    if (_uspLibraryPrefixes.any(uri.startsWith)) {
      return '`${top.displayName}` from $uri';
    }
    return null;
  }

  static String? _reasonForType(DartType? type) {
    if (type == null) return null;
    final alias = type.alias;
    if (alias != null) {
      final reason = _reasonForElement(alias.element);
      if (reason != null) return reason;
      for (final argument in alias.typeArguments) {
        final reason = _reasonForType(argument);
        if (reason != null) return reason;
      }
    }
    switch (type) {
      case InterfaceType():
        final reason = _reasonForElement(type.element);
        if (reason != null) return reason;
        for (final argument in type.typeArguments) {
          final reason = _reasonForType(argument);
          if (reason != null) return reason;
        }
      case FunctionType():
        final reason = _reasonForType(type.returnType);
        if (reason != null) return reason;
        for (final parameter in type.formalParameters) {
          final reason = _reasonForType(parameter.type);
          if (reason != null) return reason;
        }
      case RecordType():
        for (final field in [...type.positionalFields, ...type.namedFields]) {
          final reason = _reasonForType(field.type);
          if (reason != null) return reason;
        }
      default:
        break;
    }
    return null;
  }

  static bool _isRowId(DartType? type) =>
      type is InterfaceType &&
      type.element.name == 'RowId' &&
      type.element.library.uri.toString() == _rowIdLibrary;

  /// A `RowId` member only a service may use, or null.
  static String? _rowIdServiceMember(Element? e) {
    final owner = e?.enclosingElement;
    if (owner is! InterfaceElement || owner.name != 'RowId') return null;
    if (owner.library.uri.toString() != _rowIdLibrary) return null;
    return _rowIdServiceMembers.contains(e!.name) ? e.name : null;
  }

  bool _isUspLibrary(LibraryElement? library) {
    final uri = library?.uri.toString();
    return uri != null && _uspLibraryPrefixes.any(uri.startsWith);
  }

  @override
  void visitImportDirective(ImportDirective node) {
    if (_isUspLibrary(node.libraryImport?.importedLibrary)) {
      _add(node.offset, 'imports ${node.uri.stringValue}');
    }
    super.visitImportDirective(node);
  }

  @override
  void visitExportDirective(ExportDirective node) {
    if (_isUspLibrary(node.libraryExport?.exportedLibrary)) {
      _add(node.offset, 'exports ${node.uri.stringValue}');
    }
    super.visitExportDirective(node);
  }

  @override
  void visitNamedType(NamedType node) {
    final reason = _reasonForElement(node.element) ?? _reasonForType(node.type);
    if (reason != null) _add(node.offset, reason);
    super.visitNamedType(node);
  }

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    final reason = _reasonForElement(node.element);
    if (reason != null) _add(node.offset, reason);
    final member = _readsRowIdRule ? _rowIdServiceMember(node.element) : null;
    if (member != null) {
      _add(node.offset, '`RowId.$member`, which only a service may use');
    }
    super.visitSimpleIdentifier(node);
  }

  @override
  void visitInterpolationExpression(InterpolationExpression node) {
    if (_readsRowIdRule && _isRowId(node.expression.staticType)) {
      _add(node.offset, 'a RowId turned into a string');
    }
    super.visitInterpolationExpression(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (_readsRowIdRule &&
        node.methodName.name == 'toString' &&
        _isRowId(node.realTarget?.staticType)) {
      _add(node.offset, 'a RowId turned into a string');
    }
    super.visitMethodInvocation(node);
  }

  @override
  void visitExpression(Expression node) {
    final reason = _reasonForType(node.staticType);
    if (reason != null) _add(node.offset, reason);
    super.visitExpression(node);
  }

  @override
  void visitSimpleStringLiteral(SimpleStringLiteral node) {
    if (node.value.startsWith('Device.')) {
      _add(node.offset, 'TR-181 path literal ${node.literal.lexeme}');
    }
    super.visitSimpleStringLiteral(node);
  }

  @override
  void visitStringInterpolation(StringInterpolation node) {
    final first = node.elements.first;
    if (first is InterpolationString && first.value.startsWith('Device.')) {
      _add(node.offset, 'TR-181 path literal ${node.toSource()}');
    }
    super.visitStringInterpolation(node);
  }

  /// The by-name rules, over the token stream: declarations, references and
  /// named arguments alike, and never a comment (comments are not tokens).
  void scanTokens() {
    Token? token = unit.beginToken;
    while (token != null && token.type != TokenType.EOF) {
      if (token.type == TokenType.IDENTIFIER && _isUspName(token.lexeme)) {
        _add(token.offset, 'identifier `${token.lexeme}`');
      }
      token = token.next;
    }
  }
}

void main() {
  late _Scan scan;

  setUpAll(() async {
    scan = await _Scan.run();
  });

  test('the analysis resolves every file it scans', () {
    // A guard that cannot resolve a file cannot see what it uses, and would
    // pass there by blindness. A stale `lib/l10n/gen/` is the usual cause:
    // run `fvm flutter gen-l10n`.
    expect(scan.byFile, isNotEmpty);
    expect(scan.byFile.keys,
        contains('lib/page/firewall/views/usp_firewall_view.dart'));
    expect(scan.byFile.keys.where((p) => p.contains('/services/')), isEmpty,
        reason: 'a file inside services/ is the one place the rule allows');
    expect(
      scan.errorsByFile.entries.map((e) => '${e.key}: ${e.value.first}'),
      isEmpty,
    );
  });

  test('the guard flags each kind of USP concept, and not a near miss', () {
    // The rules this guard rests on, checked on probe files so an edit that
    // drifts either way fails here rather than silently.
    const p = 'lib/page/$_probeDir';
    expect(scan.probeFindings['$p/flag_import.dart'],
        contains(startsWith('$p/flag_import.dart:1: imports ')));
    expect(scan.probeFindings['$p/flag_inferred.dart'],
        contains(contains('`ZzUspGuardProbe` from')),
        reason: 'a USP type counts without an import');
    expect(scan.probeFindings['$p/flag_instance_path.dart'],
        contains(contains('identifier `instancePath`')));
    expect(scan.probeFindings['$p/flag_path_literal.dart'],
        contains(contains('TR-181 path literal')));
    expect(
        scan.probeFindings['$p/flag_row_id_read.dart'],
        contains(
            contains('`RowId.serviceValue`, which only a service may use')));
    expect(
        scan.probeFindings['$p/flag_row_id_create.dart'],
        contains(
            contains('`RowId.fromService`, which only a service may use')));
    expect(
        scan.probeFindings['$p/flag_row_id_string.dart']
            ?.where((f) => f.contains('a RowId turned into a string')),
        hasLength(2),
        reason: 'interpolation and toString() each count');
    expect(scan.probeFindings['$p/clean.dart'], isEmpty,
        reason: 'a comment, a doc comment, "Device name", a neutral '
            'ServiceError, and comparing or keying by a RowId are not USP '
            'concepts');
  });

  test('a scanned directory holds no USP concept outside services/', () {
    final offenders = [
      for (final entry in scan.byFile.entries)
        if (_scanned.contains(_Scan.featureOf(entry.key))) ...entry.value,
    ]..sort();

    expect(
      offenders,
      isEmpty,
      reason: 'above the service layer no file holds a USP concept '
          '(constitution 5.4.5). Have the service return plain data — a '
          'neutral model, an opaque row id, a neutral error — and keep the USP '
          'type inside `services/`.\n${offenders.join('\n')}',
    );
  });

  test('a directory with no USP concept is scanned', () {
    final counts = scan.countByFeature();
    if (Platform.environment['USP_GUARD_REPORT'] != null) {
      final rows = counts.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      // ignore: avoid_print
      print(rows.map((e) => '${e.value}\t${e.key}').join('\n'));
    }
    final cleanButUnlisted = [
      for (final entry in counts.entries)
        if (entry.value == 0 && !_scanned.contains(entry.key)) entry.key,
    ]..sort();

    expect(
      cleanButUnlisted,
      isEmpty,
      reason: 'these directories hold no USP concept: add them to `_scanned` '
          'so they stay that way. The list only grows.',
    );
  });

  test('outside lib/page/, the guard reads every file and lists by file', () {
    // What the two tests below rest on, checked on probes: the rules hold
    // outside lib/page/ too, and a file is let off only by being listed.
    const p = 'lib/core/$_probeDir';
    final flagged = scan.probeFindings['$p/flag_import.dart'];
    expect(flagged, contains(startsWith('$p/flag_import.dart:1: imports ')));
    expect(
        scan.probeFindings['$p/flag_row_id_read.dart'],
        contains(
            contains('`RowId.serviceValue`, which only a service may use')));
    expect(scan.probeFindings['$p/clean.dart'], isEmpty);

    final probe = {'$p/flag_import.dart': flagged!};
    expect(_unlisted(probe, const {}), isNotEmpty,
        reason: 'a file off the list that imports lib/core/usp/ fails');
    expect(_unlisted(probe, const {'$p/flag_import.dart': 'probe'}), isEmpty,
        reason: 'the same file on the list passes');
    expect(_stale({'$p/clean.dart': {}}, const {'$p/clean.dart': 'probe'}),
        ['$p/clean.dart'],
        reason: 'a listed file that holds no USP concept must come off');
    expect(_stale(const {}, const {'$p/gone.dart': 'probe'}), ['$p/gone.dart'],
        reason: 'so must a listed file that is gone');

    expect(scan.outside.keys, containsAll(['lib/main.dart', _rowIdFile]));
    expect(
        scan.outside.keys.where((path) => _outsideUnread.any(path.startsWith)),
        isEmpty);
    expect(scan.outside[_rowIdFile], isEmpty,
        reason: 'RowId reads its own value; rule 6 is for everyone else');
  });

  test('outside lib/page/, only a file on the surface list holds a USP concept',
      () {
    if (Platform.environment['USP_GUARD_REPORT'] != null) {
      // ignore: avoid_print
      print([
        for (final entry in scan.outside.entries)
          if (entry.value.isNotEmpty) '${entry.value.length}\t${entry.key}',
      ].join('\n'));
    }
    final offenders = _unlisted(scan.outside, _uspSurface);

    expect(
      offenders,
      isEmpty,
      reason:
          'outside lib/page/ only the files on `_uspSurface` may hold a USP '
          'concept, and that list only shrinks (constitution 5.4.5). Reach the '
          'router through a neutral facade in lib/core/data/ or a feature '
          'service instead.\n${offenders.join('\n')}',
    );
  });

  test('every file on the surface list still holds a USP concept', () {
    final stale = _stale(scan.outside, _uspSurface);

    expect(
      stale,
      isEmpty,
      reason: 'these files hold no USP concept any more, or are gone: take '
          'them off `_uspSurface`. The list only shrinks.',
    );
    expect(
      _uspSurface.entries
          .where((e) => e.value.trim().isEmpty || e.value.contains('\n'))
          .map((e) => e.key),
      isEmpty,
      reason: 'each entry says in one line why the file holds a USP concept',
    );
  });
}
