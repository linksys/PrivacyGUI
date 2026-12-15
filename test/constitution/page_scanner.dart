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
    final built = <CreatedClass>{};
    unit.accept(_BuilderCollector(built));
    for (final (:name, :prefix) in built) {
      for (final page in libraries.resolve(name, prefix, from: path)) {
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

/// Collects the classes that the route builders of a file return, from an
/// `=>` body or from each `return` of a block body.
class _BuilderCollector extends RecursiveAstVisitor<void> {
  _BuilderCollector(this.built);

  final Set<CreatedClass> built;

  @override
  void visitNamedExpression(NamedExpression node) {
    final function = node.expression;
    if (_builders.contains(node.name.label.name) &&
        function is FunctionExpression) {
      switch (function.body) {
        case ExpressionFunctionBody(:final expression):
          _collect(expression);
        case BlockFunctionBody(:final block):
          block.accept(_ReturnCollector(_collect));
        default:
      }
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
        if (createdClass(expression) case final created?) built.add(created);
    }
  }
}

/// Hands what each `return` of a block returns to [onReturn], and not what
/// the functions declared inside the block return.
class _ReturnCollector extends RecursiveAstVisitor<void> {
  _ReturnCollector(this.onReturn);

  final void Function(Expression) onReturn;

  @override
  void visitReturnStatement(ReturnStatement node) {
    if (node.expression case final expression?) onReturn(expression);
  }

  @override
  void visitFunctionExpression(FunctionExpression node) {}

  @override
  void visitFunctionDeclarationStatement(FunctionDeclarationStatement node) {}
}
