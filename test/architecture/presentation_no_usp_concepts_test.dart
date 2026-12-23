// constitution.md §5.4.5: above the service layer, no file holds a USP concept.
// Under `lib/page/`, a file outside a `services/` directory may not import,
// name, or hold a value of anything declared in `lib/core/usp/` or
// `lib/generated/`; may not carry a TR-181 path as a string; and may not branch
// on the USP-only failure types. The services keep USP; everything above them
// sees plain data.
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
// Scope grows one feature directory at a time and never shrinks. A directory
// in [_scanned] must hold no USP concept; a directory that holds none must be
// in [_scanned] — so cleaning a directory forces it onto the list, and taking a
// clean one off fails. There is no allowlist: a file is fixed, never exempted.
// A listed directory that no longer exists (the feature was deleted) is
// skipped, so a deletion on another line does not turn this red.
//
// Outside it, each a known gap rather than an oversight:
// - `lib/` outside `lib/page/` (`lib/components/`, `lib/route/`, `lib/ai/`).
// - Coupling no name or type shows: a provider that assumes write, read back,
//   then confirm, or that joins rows by the shape of a path it never sees.
// - `UspFormatters` (`lib/core/utils/`) is not a USP concept: it is the facade
//   that keeps views off the codegen `Transforms`, and only its name says USP.
//
// The two older guards stay: `generated_types_only_in_services_test.dart` and
// `presentation_no_service_import_test.dart` check every directory today,
// while this one covers only [_scanned] until the refactor finishes.
//
// `USP_GUARD_REPORT=1` prints the remaining count per directory.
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
  'ddns',
  'devices',
  'dhcp',
  'firmware_update',
  'instant_privacy',
  'instant_safety',
  'internet_settings',
  'landing',
  'local_network',
  'login',
  'mac_filter',
  'menu',
  'models',
  'remote_assistance',
  'static_routing',
  'statistics',
  'support',
  'system_log',
  'wifi_settings',
};

/// Libraries whose declarations are USP concepts.
const _uspLibraryPrefixes = [
  'package:privacy_gui/core/usp/',
  'package:privacy_gui/generated/',
];

/// The USP-only failure types, which live beside the neutral ones in the
/// shared `ServiceError` hierarchy rather than under `lib/core/usp/`.
const _serviceErrorLibrary =
    'package:privacy_gui/core/errors/service_error.dart';

/// Where `RowId` is declared. Its value is for services only.
const _rowIdLibrary = 'package:privacy_gui/core/data/row_id.dart';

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
  'lib/page/$_probeDir/flag_usp_error.dart': '''
import 'package:privacy_gui/core/errors/service_error.dart';

bool zzIsPartial(Object e) => e is UspPartialFailureError;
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

// What may be done with a RowId above the service layer.
bool zzSame(RowId a, RowId b) => a == b;
final zzByRow = <RowId, int>{};
''',
};

/// One finding: `path:line: reason`.
typedef _Finding = String;

class _Scan {
  _Scan(this.byFile, this.errorsByFile, this.probeFindings);

  /// Findings per scanned file, path relative to the package root. Every
  /// non-service file under `lib/page/` has an entry, empty when clean.
  final Map<String, Set<_Finding>> byFile;

  /// Resolution errors per file. A file the analyzer cannot resolve has
  /// elements it cannot see, so the guard would be blind there.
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
    final errorsByFile = <String, List<String>>{};
    final files = Directory('$root/lib/page')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .map((f) => f.path.substring(root.length + 1))
        .where((p) => !p.split('/').contains('services'))
        .toList()
      ..sort();
    for (final relative in files) {
      final (findings, errors) = await scanFile(relative);
      byFile[relative] = findings;
      if (errors.isNotEmpty) errorsByFile[relative] = errors;
    }

    final probeFindings = <String, Set<_Finding>>{};
    for (final relative in _probes.keys) {
      if (!relative.startsWith('lib/page/$_probeDir/')) continue;
      if (relative.split('/').contains('services')) continue;
      final (findings, errors) = await scanFile(relative);
      if (errors.isNotEmpty) fail('probe $relative does not resolve: $errors');
      probeFindings[relative] = findings;
    }

    return _Scan(byFile, errorsByFile, probeFindings);
  }
}

/// Collects the USP concepts in one resolved unit.
class _Collector extends GeneralizingAstVisitor<void> {
  _Collector(this.path, this.unit);

  final String path;
  final CompilationUnit unit;
  final findings = <_Finding>{};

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
    if (uri == _serviceErrorLibrary && top.displayName.startsWith('Usp')) {
      return '`${top.displayName}`, a USP-only failure type';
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
    final member = _rowIdServiceMember(node.element);
    if (member != null) {
      _add(node.offset, '`RowId.$member`, which only a service may use');
    }
    super.visitSimpleIdentifier(node);
  }

  @override
  void visitInterpolationExpression(InterpolationExpression node) {
    if (_isRowId(node.expression.staticType)) {
      _add(node.offset, 'a RowId turned into a string');
    }
    super.visitInterpolationExpression(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (node.methodName.name == 'toString' &&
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
        scan.probeFindings['$p/flag_usp_error.dart'],
        contains(
            contains('`UspPartialFailureError`, a USP-only failure type')));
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
}
