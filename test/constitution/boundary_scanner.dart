import 'package:analyzer/dart/ast/ast.dart';

import 'source_scan.dart';

/// Finds the dependencies that cross an architecture boundary set by
/// `constitution.md` Article I.
///
/// - 1.2: a presentation file imports the data layer, or reads one of its
///   providers.
/// - 1.3: a file that `lib/core/` reaches, itself or through other files
///   outside `lib/page/`, imports or exports a file under `lib/page/`. The
///   file reported is the one whose directive crosses into `lib/page/`, so a
///   dependency that many files reach is reported once.
///
/// [sources] maps repo-relative paths (`lib/...`) to Dart source. Each
/// violation reads `<from> -> <to>`.
Set<String> findBoundaryViolations(Map<String, String> sources) {
  final violations = <String>{};
  final targetsOf = <String, List<String>>{};
  sources.forEach((path, source) {
    final unit = parseDart(source);
    final targets = targetsOf[path] = [
      for (final uri in directiveUris(unit)) resolveUri(path, uri),
      for (final part in unit.directives.whereType<PartDirective>())
        if (part.uri.stringValue case final uri?) resolveUri(path, uri),
    ].whereType<String>().toList();
    final names = namesIn(unit);
    if (_isPresentation(path, unit, names)) {
      // Constitution 1.2.
      for (final target in targets) {
        if (_isDataLayer(target)) violations.add('$path -> $target');
      }
      for (final provider in _dataLayerProviders) {
        if (names.contains(provider)) violations.add('$path -> $provider');
      }
    }
  });
  // Constitution 1.3: every file lib/core/ reaches, without passing through
  // lib/page/.
  final reached = {
    for (final path in sources.keys)
      if (path.startsWith('lib/core/')) path,
  };
  final pending = [...reached];
  while (pending.isNotEmpty) {
    final path = pending.removeLast();
    for (final target in targetsOf[path] ?? const <String>[]) {
      if (target.startsWith('lib/page/')) {
        violations.add('$path -> $target');
      } else if (targetsOf.containsKey(target) && reached.add(target)) {
        pending.add(target);
      }
    }
  }
  return violations;
}

/// The data layer a presentation file stays away from (constitution 1.2).
bool _isDataLayer(String path) =>
    path == 'lib/core/jnap/router_repository.dart' ||
    path.startsWith('lib/core/jnap/command/') ||
    path.startsWith('lib/core/http/') ||
    path == 'lib/core/cloud/linksys_cloud_repository.dart' ||
    path == 'lib/core/cloud/linksys_device_cloud_service.dart';

const _dataLayerProviders = [
  'routerRepositoryProvider',
  'cloudRepositoryProvider',
  'deviceCloudServiceProvider',
];

/// Directories under `lib/page/` that hold application code (constitution 1.1).
const _applicationDirectories = {
  'providers',
  'service',
  'services',
  'data',
  'models',
  'model',
};

/// Classes a widget or its state extends.
const _uiSupertypes = {
  'StatelessWidget',
  'StatefulWidget',
  'ConsumerWidget',
  'ConsumerStatefulWidget',
  'State',
  'ConsumerState',
};

/// A presentation file is under `lib/page/` and either outside the
/// application directories or building UI wherever it sits (constitution 1.1).
bool _isPresentation(String path, CompilationUnit unit, Set<String> names) {
  if (!path.startsWith('lib/page/')) return false;
  final directories = path.split('/')..removeLast();
  return !directories.any(_applicationDirectories.contains) ||
      names.contains('WidgetRef') ||
      unit.declarations.whereType<ClassDeclaration>().any((declaration) =>
          _uiSupertypes
              .contains(declaration.extendsClause?.superclass.name2.lexeme));
}
