import 'package:test/test.dart';

import 'page_scanner.dart';

const _router = 'lib/route/router_provider.dart';
const _routes = 'lib/route/route_foo.dart';

/// The router library, which imports the views and holds the routes as
/// parts, as `lib/route/` does.
String _routerImporting(List<String> views) => [
      for (final view in views) "import 'package:privacy_gui/$view';",
      "part 'route_foo.dart';",
      '',
    ].join('\n');

void main() {
  test('a page in a *_view.dart is not a violation', () {
    final violations = findPageNamingViolations({
      _router: _routerImporting(['page/foo/views/foo_view.dart']),
      _routes: "part of 'router_provider.dart';\n"
          'final fooRoute = LinksysRoute(\n'
          '    builder: (context, state) => FooView());\n',
      'lib/page/foo/views/foo_view.dart': 'class FooView {}\n',
    });

    expect(violations, isEmpty);
  });

  test('a page outside a *_view.dart is a violation', () {
    final violations = findPageNamingViolations({
      _router: _routerImporting(['page/foo/views/foo_page.dart']),
      _routes: "part of 'router_provider.dart';\n"
          'final fooRoute = LinksysRoute(\n'
          '    builder: (context, state) => const FooPage(args: {}));\n',
      'lib/page/foo/views/foo_page.dart': 'class FooPage {}\n',
    });

    expect(violations, {
      'lib/page/foo/views/foo_page.dart -> FooPage: a page outside a '
          '*_view.dart',
    });
  });

  test('a ShellRoute builder builds a page too', () {
    final violations = findPageNamingViolations({
      _router: _routerImporting(['page/foo/views/foo_shell.dart']),
      _routes: "part of 'router_provider.dart';\n"
          'final fooRoute = ShellRoute(\n'
          '    builder: (context, state, child) => FooShell(child: child));\n',
      'lib/page/foo/views/foo_shell.dart': 'class FooShell {}\n',
    });

    expect(violations, {
      'lib/page/foo/views/foo_shell.dart -> FooShell: a page outside a '
          '*_view.dart',
    });
  });

  test('both branches of a builder that chooses count', () {
    final violations = findPageNamingViolations({
      _router: _routerImporting([
        'page/foo/views/foo_view.dart',
        'page/foo/views/bar_page.dart',
      ]),
      _routes: "part of 'router_provider.dart';\n"
          'final fooRoute = LinksysRoute(\n'
          '    builder: (context, state) => ready ? FooView() : BarPage());\n',
      'lib/page/foo/views/foo_view.dart': 'class FooView {}\n',
      'lib/page/foo/views/bar_page.dart': 'class BarPage {}\n',
    });

    expect(violations, {
      'lib/page/foo/views/bar_page.dart -> BarPage: a page outside a '
          '*_view.dart',
    });
  });

  test('a widget that is not under lib/page/ is not a page', () {
    final violations = findPageNamingViolations({
      _router: _routerImporting(['route/route_model.dart']),
      _routes: "part of 'router_provider.dart';\n"
          'final fooRoute = LinksysRoute(\n'
          '    builder: (context, state) => RouteModel());\n',
      'lib/route/route_model.dart': 'class RouteModel {}\n',
    });

    expect(violations, isEmpty);
  });

  test(
      'what a block builder returns is a page, and what a function inside it '
      'returns is not', () {
    final violations = findPageNamingViolations({
      _router: _routerImporting([
        'page/foo/views/foo_page.dart',
        'page/foo/views/bar_page.dart',
      ]),
      _routes: "part of 'router_provider.dart';\n"
          'final fooRoute = LinksysRoute(builder: (context, state) {\n'
          '  final bar = () { return BarPage(); };\n'
          '  if (state.extra == null) return builder(context, state);\n'
          '  return FooPage();\n'
          '});\n',
      'lib/page/foo/views/foo_page.dart': 'class FooPage {}\n',
      'lib/page/foo/views/bar_page.dart': 'class BarPage {}\n',
    });

    expect(violations, {
      'lib/page/foo/views/foo_page.dart -> FooPage: a page outside a '
          '*_view.dart',
    });
  });

  for (final creation in ['views.FooPage()', 'const views.FooPage()']) {
    test('a page built through an import prefix, as $creation, counts', () {
      final violations = findPageNamingViolations({
        _router: "import 'package:privacy_gui/page/foo/views/foo_page.dart' "
            'as views;\n'
            "part 'route_foo.dart';\n",
        _routes: "part of 'router_provider.dart';\n"
            'final fooRoute = LinksysRoute(\n'
            '    builder: (context, state) => $creation);\n',
        'lib/page/foo/views/foo_page.dart': 'class FooPage {}\n',
      });

      expect(violations, {
        'lib/page/foo/views/foo_page.dart -> FooPage: a page outside a '
            '*_view.dart',
      });
    });
  }
}
