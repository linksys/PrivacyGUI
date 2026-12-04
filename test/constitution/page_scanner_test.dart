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

  test(
      'a widget that is not under lib/page/, and a block builder, are not '
      'pages', () {
    final violations = findPageNamingViolations({
      _router: _routerImporting(['route/route_model.dart']),
      _routes: "part of 'router_provider.dart';\n"
          'final fooRoute = LinksysRoute(\n'
          '    builder: (context, state) => RouteModel());\n',
      'lib/route/route_model.dart': 'class RouteModel {}\n'
          'final wrap = LinksysRoute(builder: (context, state) {\n'
          '  return FooPage();\n'
          '});\n',
    });

    expect(violations, isEmpty);
  });
}
