import 'package:test/test.dart';

import 'jnap_scanner.dart';

const _notifier = 'lib/page/foo/providers/foo_provider.dart';
const _command = 'lib/core/jnap/command/http/jnap_http_command.dart';

/// A JNAP command and a retry option, as `lib/core/jnap/command/` declares
/// them.
const _commands = 'abstract class BaseCommand {}\n'
    'class JNAPHttpCommand extends BaseCommand {}\n'
    'class JNAPRetryOptions {}\n';

void main() {
  group('the JNAP endpoint', () {
    for (final (name, code) in [
      ('a URL with JNAP/ in it', r"final url = '${localIP}JNAP/';"),
      ('the cloud endpoint', "final url = '\${base}cloud/JNAP/';"),
      ('kCloudJNAP', 'final url = cloudEnvironmentConfig[kCloudJNAP];'),
    ]) {
      test('$name is a violation outside the data layer', () {
        final violations = findJnapRequestViolations({_notifier: '$code\n'});

        expect(violations, {'$_notifier: names the JNAP endpoint'});
      });
    }

    test('is the data layer\'s to name', () {
      final violations = findJnapRequestViolations({
        'lib/core/jnap/router_repository.dart':
            r"final url = '${localIP}JNAP/';" '\n',
        'lib/constants/cloud_const.dart':
            "const kCloudJNAP = 'CLOUD_JNAP_BASE_URL';\n",
      });

      expect(violations, isEmpty);
    });

    test('an action URI, a CGI path and a comment are not the endpoint', () {
      final violations = findJnapRequestViolations({
        _notifier: "const action = 'http://linksys.com/jnap/core/GetDevice';\n"
            "final upload = Uri.parse('https://\$ip/jcgi/');\n"
            '// posts to the JNAP/ endpoint\n',
      });

      expect(violations, isEmpty);
    });
  });

  group('a JNAP command', () {
    test('built outside the data layer is a violation', () {
      final violations = findJnapRequestViolations({
        _command: _commands,
        _notifier: "import 'package:privacy_gui/core/jnap/command/http/"
            "jnap_http_command.dart';\n"
            'final command = JNAPHttpCommand();\n',
      });

      expect(
          violations, {'$_notifier -> JNAPHttpCommand: builds a JNAP command'});
    });

    for (final creation in [
      'cmd.JNAPHttpCommand()',
      'new cmd.JNAPHttpCommand()',
    ]) {
      test('built through an import prefix, as $creation, is a violation', () {
        final violations = findJnapRequestViolations({
          _command: _commands,
          _notifier: "import 'package:privacy_gui/core/jnap/command/http/"
              "jnap_http_command.dart' as cmd;\n"
              'final command = $creation;\n',
        });

        expect(violations,
            {'$_notifier -> JNAPHttpCommand: builds a JNAP command'});
      });
    }

    test('a retry option of command/ is not a command', () {
      final violations = findJnapRequestViolations({
        _command: _commands,
        _notifier: "import 'package:privacy_gui/core/jnap/command/http/"
            "jnap_http_command.dart';\n"
            'final retries = JNAPRetryOptions();\n',
      });

      expect(violations, isEmpty);
    });

    test('a class of the same name the file does not import is not one', () {
      final violations = findJnapRequestViolations({
        _command: _commands,
        'lib/page/foo/models/jnap_http_command.dart':
            'class JNAPHttpCommand {}\n',
        _notifier: "import '../models/jnap_http_command.dart';\n"
            'final command = JNAPHttpCommand();\n',
      });

      expect(violations, isEmpty);
    });
  });
}
