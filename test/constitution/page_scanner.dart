import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';

import 'libraries.dart';

/// Finds the pages that break `constitution.md` 5.1: a page is any widget
/// that `lib/route/` builds as a screen, a `ShellRoute` builder included, and
/// its file is `*_view.dart`.
///
/// A page is the class that a `builder:` or `pageBuilder:` function in
/// `lib/route/` returns, resolved from the route's file, when `lib/page/`
/// declares it. [sources] maps repo-relative paths (`lib/...`) to Dart
/// source. Each violation reads `<file> -> <class>: a page outside a
/// *_view.dart`.
Set<String> findPageNamingViolations(Map<String, String> sources) {
  final libraries = Libraries(sources);
  final violations = <String>{};
  libraries.units.forEach((path, unit) {
    if (!path.startsWith('lib/route/')) return;
    final built = <String>{};
    unit.accept(_BuilderCollector(built));
    for (final name in built) {
      for (final page in libraries.resolve(name, null, from: path)) {
        if (page.path.startsWith('lib/page/') &&
            !page.path.endsWith('_view.dart')) {
          violations.add('${page.path} -> $name: a page outside a *_view.dart');
        }
      }
    }
  });
  return violations;
}

const _builders = {'builder', 'pageBuilder'};

/// Collects the classes that the route builders of a file return.
class _BuilderCollector extends RecursiveAstVisitor<void> {
  _BuilderCollector(this.built);

  final Set<String> built;

  @override
  void visitNamedExpression(NamedExpression node) {
    final function = node.expression;
    if (_builders.contains(node.name.label.name) &&
        function is FunctionExpression &&
        function.body is ExpressionFunctionBody) {
      _collect((function.body as ExpressionFunctionBody).expression);
    }
    super.visitNamedExpression(node);
  }

  void _collect(Expression expression) {
    switch (expression) {
      case ConditionalExpression(:final thenExpression, :final elseExpression):
        _collect(thenExpression);
        _collect(elseExpression);
      case ParenthesizedExpression(:final expression):
        _collect(expression);
      default:
        if (createdClass(expression) case final name?) built.add(name);
    }
  }
}
