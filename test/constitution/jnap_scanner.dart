import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';

import 'libraries.dart';

/// Finds what breaks `constitution.md` 2.1: only `RouterRepository` sends a
/// JNAP request, a request to the router's JNAP endpoint.
///
/// Outside the data layer (1.1), the specs the commands build their requests
/// from (`lib/core/jnap/spec/`) and the constants that define the endpoint
/// (`lib/constants/cloud_const.dart`), a file must not:
/// - name the JNAP endpoint: a string with `JNAP/` in it, or `kCloudJNAP`;
/// - construct a JNAP command or spec: a class of `lib/core/jnap/command/`
///   or `lib/core/jnap/spec/` that is, or extends, `BaseCommand` or
///   `CommandSpec`.
///
/// A CGI call, such as the firmware upload to `/jcgi/`, is not JNAP (2.1).
///
/// [sources] maps repo-relative paths (`lib/...`) to Dart source. Each
/// violation reads `<file>: names the JNAP endpoint` or
/// `<file> -> <class>: builds a JNAP command`.
Set<String> findJnapRequestViolations(Map<String, String> sources) {
  final libraries = Libraries(sources);
  final violations = <String>{};
  libraries.units.forEach((path, unit) {
    if (_buildsJnap(path)) return;
    unit.accept(_JnapVisitor(path, libraries, violations));
  });
  return violations;
}

/// The files that may build a JNAP request.
bool _buildsJnap(String path) =>
    path == 'lib/core/jnap/router_repository.dart' ||
    path.startsWith('lib/core/jnap/command/') ||
    path.startsWith('lib/core/jnap/spec/') ||
    path.startsWith('lib/core/http/') ||
    path == 'lib/core/cloud/linksys_cloud_repository.dart' ||
    path == 'lib/core/cloud/linksys_device_cloud_service.dart' ||
    path == 'lib/constants/cloud_const.dart';

bool _isCommandFile(String path) =>
    path.startsWith('lib/core/jnap/command/') ||
    path.startsWith('lib/core/jnap/spec/');

const _commandBases = {'BaseCommand', 'CommandSpec'};

class _JnapVisitor extends RecursiveAstVisitor<void> {
  _JnapVisitor(this.path, this.libraries, this.violations);

  final String path;
  final Libraries libraries;
  final Set<String> violations;

  void _endpoint(String text) {
    if (text.contains('JNAP/')) {
      violations.add('$path: names the JNAP endpoint');
    }
  }

  @override
  void visitSimpleStringLiteral(SimpleStringLiteral node) =>
      _endpoint(node.value);

  @override
  void visitInterpolationString(InterpolationString node) =>
      _endpoint(node.value);

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    if (node.name == 'kCloudJNAP') {
      violations.add('$path: names the JNAP endpoint');
    }
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    _construction(node);
    super.visitInstanceCreationExpression(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    _construction(node);
    super.visitMethodInvocation(node);
  }

  void _construction(Expression node) {
    if (createdClass(node) case (:final name, :final prefix)) {
      _built(name, prefix);
    }
  }

  void _built(String name, String? prefix) {
    for (final declared in libraries.resolve(name, prefix, from: path)) {
      if (_isCommandFile(declared.path) &&
          (_commandBases.contains(name) ||
              extendsAnyOf(declared, _commandBases, libraries, {}))) {
        violations.add('$path -> $name: builds a JNAP command');
      }
    }
  }
}
