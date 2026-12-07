import 'package:test/test.dart';

import 'boundary_scanner.dart';

void main() {
  group('presentation files', () {
    test('a view that imports router_repository.dart is a violation', () {
      final violations = findBoundaryViolations({
        'lib/page/foo/views/foo_view.dart':
            "import 'package:privacy_gui/core/jnap/router_repository.dart';\n",
      });

      expect(violations, {
        'lib/page/foo/views/foo_view.dart -> lib/core/jnap/router_repository.dart',
      });
    });

    test('a relative import is resolved against the importing file', () {
      final violations = findBoundaryViolations({
        'lib/page/health_check/views/speed_test_view.dart':
            "import '../../../core/jnap/router_repository.dart';\n",
      });

      expect(violations, {
        'lib/page/health_check/views/speed_test_view.dart -> lib/core/jnap/router_repository.dart',
      });
    });

    test('a second directive on the same line is checked', () {
      final violations = findBoundaryViolations({
        'lib/page/foo/views/foo_view.dart':
            "import 'package:flutter/material.dart'; "
                "import 'package:privacy_gui/core/jnap/router_repository.dart';\n",
      });

      expect(violations, {
        'lib/page/foo/views/foo_view.dart -> lib/core/jnap/router_repository.dart',
      });
    });

    test('an import with a show clause is checked', () {
      final violations = findBoundaryViolations({
        'lib/page/foo/views/foo_view.dart':
            "import 'package:privacy_gui/core/jnap/router_repository.dart' "
                'show RouterRepository;\n',
      });

      expect(violations, {
        'lib/page/foo/views/foo_view.dart -> lib/core/jnap/router_repository.dart',
      });
    });

    test('a conditional import is checked on every URI it names', () {
      final violations = findBoundaryViolations({
        'lib/page/foo/views/foo_view.dart':
            "import 'package:privacy_gui/core/utils/stub.dart'\n"
                "    if (dart.library.html) 'package:privacy_gui/core/jnap/router_repository.dart';\n",
      });

      expect(violations, {
        'lib/page/foo/views/foo_view.dart -> lib/core/jnap/router_repository.dart',
      });
    });

    test('an import after an annotation on the same line is checked', () {
      final violations = findBoundaryViolations({
        'lib/page/foo/views/foo_view.dart': "@Deprecated('x') "
            "import 'package:privacy_gui/core/jnap/router_repository.dart';\n",
      });

      expect(violations, {
        'lib/page/foo/views/foo_view.dart -> lib/core/jnap/router_repository.dart',
      });
    });

    test('a package URI with .. is resolved', () {
      final violations = findBoundaryViolations({
        'lib/page/foo/views/foo_view.dart':
            "import 'package:privacy_gui/core/utils/../jnap/router_repository.dart';\n",
      });

      expect(violations, {
        'lib/page/foo/views/foo_view.dart -> lib/core/jnap/router_repository.dart',
      });
    });

    test('a /* line inside a string does not hide a read after it', () {
      final violations = findBoundaryViolations({
        'lib/page/foo/views/foo_view.dart': "final help = '''\n"
            '/* not a comment\n'
            "''';\n"
            'final repository = ref.read(routerRepositoryProvider);\n'
            '// */\n',
      });

      expect(violations, {
        'lib/page/foo/views/foo_view.dart -> routerRepositoryProvider',
      });
    });

    test('names in strings and comments are not violations', () {
      final violations = findBoundaryViolations({
        'lib/page/foo/views/foo_view.dart':
            "final label = 'routerRepositoryProvider';\n"
                'final count = 1; // routerRepositoryProvider\n'
                "final note = 'a; import "
                '"package:privacy_gui/core/jnap/router_repository.dart";\';\n'
                '/* a /* b */ '
                "import 'package:privacy_gui/core/jnap/router_repository.dart'; */\n"
                '/// Reads [cloudRepositoryProvider] through FooNotifier.\n'
                'class Foo {}\n',
      });

      expect(violations, isEmpty);
    });

    test('commented-out code is not a violation', () {
      final violations = findBoundaryViolations({
        'lib/page/foo/views/foo_view.dart': '/*\n'
            "import 'package:privacy_gui/core/jnap/router_repository.dart';\n"
            '*/\n'
            '  // final repository = ref.read(routerRepositoryProvider);\n'
            '/// Reads [cloudRepositoryProvider] through FooNotifier.\n',
      });

      expect(violations, isEmpty);
    });

    for (final target in [
      'lib/core/jnap/command/base_command.dart',
      'lib/core/jnap/command/http/any_command.dart',
      'lib/core/http/linksys_http_client.dart',
      'lib/core/http/client/any_client.dart',
      'lib/core/cloud/linksys_cloud_repository.dart',
      'lib/core/cloud/linksys_device_cloud_service.dart',
    ]) {
      test('a view that imports $target is a violation', () {
        final violations = findBoundaryViolations({
          'lib/page/foo/views/foo_view.dart':
              "import 'package:privacy_gui/${target.substring(4)}';\n",
        });

        expect(violations, {'lib/page/foo/views/foo_view.dart -> $target'});
      });
    }

    test('a view that imports the rest of lib/core/ is not a violation', () {
      final violations = findBoundaryViolations({
        'lib/page/foo/views/foo_view.dart':
            "import 'package:privacy_gui/core/jnap/actions/better_action.dart';\n"
                "import 'package:privacy_gui/core/cloud/model/cloud_session_model.dart';\n"
                "import 'package:privacy_gui/core/utils/logger.dart';\n",
      });

      expect(violations, isEmpty);
    });

    for (final provider in [
      'routerRepositoryProvider',
      'cloudRepositoryProvider',
      'deviceCloudServiceProvider',
    ]) {
      test('a view that reads $provider is a violation', () {
        final violations = findBoundaryViolations({
          'lib/page/foo/views/foo_view.dart':
              "import 'package:privacy_gui/page/foo/_foo.dart';\n"
                  '\n'
                  'final repository = ref.read($provider);\n',
        });

        expect(violations, {'lib/page/foo/views/foo_view.dart -> $provider'});
      });
    }
  });

  group('application files', () {
    for (final directory in [
      'providers',
      'service',
      'services',
      'data',
      'models',
      'model',
    ]) {
      test('a file under $directory/ may import router_repository.dart', () {
        final violations = findBoundaryViolations({
          'lib/page/foo/$directory/foo.dart':
              "import 'package:privacy_gui/core/jnap/router_repository.dart';\n",
        });

        expect(violations, isEmpty);
      });
    }

    test('a widget under model/ is a presentation file', () {
      final violations = findBoundaryViolations({
        'lib/page/foo/model/impl/foo_step.dart':
            "import 'package:privacy_gui/core/jnap/router_repository.dart';\n"
                '\n'
                'class FooStep extends StatelessWidget {}\n',
      });

      expect(violations, {
        'lib/page/foo/model/impl/foo_step.dart -> lib/core/jnap/router_repository.dart',
      });
    });

    test(
        'a file under providers/ that takes a WidgetRef is a presentation '
        'file', () {
      final violations = findBoundaryViolations({
        'lib/page/foo/providers/foo_display.dart':
            'Widget fooDisplay(WidgetRef ref) =>\n'
                '    Text(ref.read(routerRepositoryProvider).getLocalIP());\n',
      });

      expect(violations, {
        'lib/page/foo/providers/foo_display.dart -> routerRepositoryProvider',
      });
    });
  });

  group('core files', () {
    test('a core file that imports a page file is a violation', () {
      final violations = findBoundaryViolations({
        'lib/core/jnap/providers/foo_provider.dart':
            "import 'package:privacy_gui/core/jnap/router_repository.dart';\n"
                "import 'package:privacy_gui/page/vpn/providers/vpn_provider.dart';\n",
      });

      expect(violations, {
        'lib/core/jnap/providers/foo_provider.dart -> lib/page/vpn/providers/vpn_provider.dart',
      });
    });

    test('a core file that exports a page file is a violation', () {
      final violations = findBoundaryViolations({
        'lib/core/jnap/models/foo.dart':
            "export '../../../page/nodes/_nodes.dart';\n",
      });

      expect(violations, {
        'lib/core/jnap/models/foo.dart -> lib/page/nodes/_nodes.dart',
      });
    });
  });

  group('paths out of lib/core/ (1.3)', () {
    const core = 'lib/core/utils/logger.dart';
    const provider = 'lib/providers/foo/foo_provider.dart';
    const page = 'lib/page/vpn/providers/vpn_provider.dart';

    test(
        'a file outside lib/page/ that lib/core/ does not reach is not checked',
        () {
      final violations = findBoundaryViolations({
        provider: "import 'package:privacy_gui/core/jnap/router_repository.dart';\n"
            "import 'package:privacy_gui/page/vpn/providers/vpn_provider.dart';\n",
      });

      expect(violations, isEmpty);
    });

    test('a file lib/core/ imports, that imports lib/page/, is a violation',
        () {
      final violations = findBoundaryViolations({
        core: "import 'package:privacy_gui/providers/foo/foo_provider.dart';\n",
        provider:
            "import 'package:privacy_gui/page/vpn/providers/vpn_provider.dart';\n",
      });

      expect(violations, {'$provider -> $page'});
    });

    test('every file on the way counts, relative imports and exports included',
        () {
      final violations = findBoundaryViolations({
        core: "import '../../utils.dart';\n",
        'lib/utils.dart': "export 'util/foo.dart';\n",
        'lib/util/foo.dart':
            "import '../page/components/shortcuts/snack_bar.dart';\n",
      });

      expect(violations, {
        'lib/util/foo.dart -> lib/page/components/shortcuts/snack_bar.dart',
      });
    });

    test(
        'a relative URI with more .. than the file has directories stays in '
        'lib/, as Dart resolves it', () {
      // lib/utils.dart's own form: Dart resolves the URI against
      // package:privacy_gui/utils.dart, and .. does not leave the package.
      final violations = findBoundaryViolations({
        core: "import 'package:privacy_gui/utils.dart';\n",
        'lib/utils.dart': "import '../../../util/log/log_base.dart'\n"
            "    if (dart.library.html) '../../../util/log/log_web.dart';\n",
        'lib/util/log/log_web.dart':
            "import 'package:privacy_gui/page/components/shortcuts/snack_bar.dart';\n",
      });

      expect(violations, {
        'lib/util/log/log_web.dart -> lib/page/components/shortcuts/snack_bar.dart',
      });
    });

    test('a file that many core files reach is reported once', () {
      final violations = findBoundaryViolations({
        core: "import 'package:privacy_gui/utils.dart';\n",
        'lib/core/jnap/router_repository.dart':
            "import 'package:privacy_gui/utils.dart';\n",
        'lib/utils.dart':
            "import 'package:privacy_gui/page/foo/foo_view.dart';\n",
      });

      expect(violations, {'lib/utils.dart -> lib/page/foo/foo_view.dart'});
    });

    test('a path that goes through lib/page/ is reported where it enters', () {
      final violations = findBoundaryViolations({
        core: "import 'package:privacy_gui/page/foo/foo_view.dart';\n",
        'lib/page/foo/foo_view.dart':
            "import 'package:privacy_gui/providers/foo/foo_provider.dart';\n",
        provider:
            "import 'package:privacy_gui/page/vpn/providers/vpn_provider.dart';\n",
      });

      expect(violations, {'$core -> lib/page/foo/foo_view.dart'});
    });

    test('a cycle outside lib/page/ ends', () {
      final violations = findBoundaryViolations({
        core: "import 'package:privacy_gui/providers/foo/foo_provider.dart';\n",
        provider: "import 'package:privacy_gui/core/utils/logger.dart';\n",
      });

      expect(violations, isEmpty);
    });
  });
}
