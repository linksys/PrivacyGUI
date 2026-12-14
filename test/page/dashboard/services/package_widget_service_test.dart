import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/models/sse_notification.dart';
import 'package:privacy_gui/core/usp/services/bridge_request_throttler.dart';
import 'package:privacy_gui/core/usp/services/sse_manager.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/page/dashboard/models/cgi_call_result.dart';
import 'package:privacy_gui/page/dashboard/models/package_widget_template.dart';
import 'package:privacy_gui/page/dashboard/services/package_widget_service.dart';

class MockUspClient extends Mock implements UspClient {}

class MockSseManager extends Mock implements SseManager {}

class MockBridgeRequestThrottler extends Mock
    implements BridgeRequestThrottler {}

/// A client that fails the test if the service sends anything through it.
final _noHttp = MockClient((request) async {
  fail('unexpected HTTP request: ${request.method} ${request.url}');
});

/// URLs that start with `/cgi-bin/` but carry a `..` segment (#1895), or a
/// segment that does not decode. The first two are sent to `/api/...` once
/// `Uri.parse` removes the segment; the next ones reach the router with the
/// `..` still encoded, for it or a CGI to decode.
const _refusedCgiUrls = [
  '/cgi-bin/../api/v1/x',
  '/cgi-bin/%2e%2e/api/x',
  '/cgi-bin/%252e%252e/api/x',
  '/cgi-bin/..%2fapi/x',
  '/cgi-bin/sub/../x.cgi',
  // `Uri.parse` reads `\` as `/`.
  r'/cgi-bin/sub\..\x.cgi',
  '/cgi-bin/sub%5c..%5cx.cgi',
  // Not UTF-8: `%c0%ae` is an overlong `.`, which a lax decoder reads as one.
  '/cgi-bin/%c0%ae%c0%ae/api/x',
  '/cgi-bin/%ff.cgi',
  // A stray `%` once `%25` is decoded.
  '/cgi-bin/%25zz.cgi',
];

/// URLs accepted before #1895 that stay accepted: a `..` in the query is not a
/// path segment.
const _cgiUrls = [
  '/cgi-bin/x.cgi',
  '/cgi-bin/sub/x.cgi',
  '/cgi-bin/x.cgi?from=../y',
];

PackageWidgetService _service({
  UspClient? usp,
  SseManager? sse,
  http.Client? httpClient,
  BridgeRequestThrottler? throttler,
  String? baseUrl = 'http://192.168.1.1',
}) {
  return PackageWidgetService(
    usp: usp,
    sse: sse,
    throttler: throttler ??
        BridgeRequestThrottler(
          staggerDelay: Duration.zero,
          defaultCacheTtl: Duration.zero,
        ),
    httpClient: httpClient ?? _noHttp,
    baseUrl: baseUrl,
  );
}

void main() {
  setUpAll(() {
    registerFallbackValue(<String>[]);
    registerFallbackValue(RequestPriority.normal);
    Future<http.Response> fallbackAction() async => http.Response('', 200);
    registerFallbackValue(fallbackAction);
  });

  group('fetchUspPaths', () {
    test('returns what the router answers for the widget paths', () async {
      final usp = MockUspClient();
      when(() => usp.get(['Device.DeviceInfo.ModelName']))
          .thenAnswer((_) async => {'Device.DeviceInfo.ModelName': 'M60TB'});

      final data = await _service(usp: usp)
          .fetchUspPaths(['Device.DeviceInfo.ModelName']);

      expect(data, {'Device.DeviceInfo.ModelName': 'M60TB'});
    });

    test('returns null when there is no USP client', () async {
      expect(await _service(usp: null).fetchUspPaths(['Device.X.']), isNull);
    });

    test('a failed GET reaches the caller as a ServiceError', () async {
      final usp = MockUspClient();
      // The WASM client throws plain strings (constitution 13.3).
      when(() => usp.get(any())).thenAnswer((_) async => throw 'timeout');

      await expectLater(
        _service(usp: usp).fetchUspPaths(['Device.X.']),
        throwsA(isA<ServiceError>()),
      );
    });
  });

  group('subscribeValueChanges', () {
    late MockSseManager sse;
    late SseNotificationHandler handler;
    var cleanedUp = false;

    setUp(() {
      sse = MockSseManager();
      cleanedUp = false;
      when(() => sse.subscribe(
            subscriptionId: any(named: 'subscriptionId'),
            notifType: any(named: 'notifType'),
            referenceList: any(named: 'referenceList'),
            onNotification: any(named: 'onNotification'),
          )).thenAnswer((invocation) async {
        handler = invocation.namedArguments[#onNotification]
            as SseNotificationHandler;
        return () async => cleanedUp = true;
      });
    });

    SseNotification valueChange(String path, Object? value) => SseNotification(
          subscriptionId: 'cpe-5',
          type: 'ValueChange',
          payload: {
            'value_change': {'param_path': path, 'param_value': value},
          },
        );

    test('a ValueChange reaches the handler as a path and a value', () async {
      final changes = <(String, Object?)>[];

      await _service(sse: sse).subscribeValueChanges(
        widgetId: 'w1',
        subscription: const WidgetSubscriptionConfig(
          paths: ['Device.WiFi.Radio.1.', 'Device.WiFi.Radio.2.'],
          notifType: 'ValueChange',
        ),
        onValueChange: (path, value) => changes.add((path, value)),
      );
      handler(valueChange('Device.WiFi.Radio.1.Channel', '36'));

      verify(() => sse.subscribe(
            subscriptionId: 'pkg-w1-valuechange',
            notifType: 'ValueChange',
            referenceList: 'Device.WiFi.Radio.1.',
            onNotification: any(named: 'onNotification'),
          )).called(1);
      expect(changes, [('Device.WiFi.Radio.1.Channel', '36')]);
    });

    test('returns the manager\'s cleanup, which removes the subscription',
        () async {
      final cleanup = await _service(sse: sse).subscribeValueChanges(
        widgetId: 'w1',
        subscription: const WidgetSubscriptionConfig(
          paths: ['Device.X.'],
          notifType: 'ValueChange',
        ),
        onValueChange: (_, __) {},
      );
      await cleanup!();

      expect(cleanedUp, isTrue);
    });

    test('ignores what is not a ValueChange with a path', () async {
      final changes = <(String, Object?)>[];
      await _service(sse: sse).subscribeValueChanges(
        widgetId: 'w1',
        subscription: const WidgetSubscriptionConfig(
          paths: ['Device.X.'],
          notifType: 'ValueChange',
        ),
        onValueChange: (path, value) => changes.add((path, value)),
      );

      handler(const SseNotification(
        subscriptionId: 'cpe-5',
        type: 'ObjectCreation',
        payload: {
          'value_change': {'param_path': 'Device.X.Y', 'param_value': 1},
        },
      ));
      handler(const SseNotification(
        subscriptionId: 'cpe-5',
        type: 'ValueChange',
        payload: {},
      ));
      handler(const SseNotification(
        subscriptionId: 'cpe-5',
        type: 'ValueChange',
        payload: {
          'value_change': {'param_value': 1},
        },
      ));

      expect(changes, isEmpty);
    });

    test('returns null when there is no SSE manager', () async {
      final cleanup = await _service(sse: null).subscribeValueChanges(
        widgetId: 'w1',
        subscription: const WidgetSubscriptionConfig(
          paths: ['Device.X.'],
          notifType: 'ValueChange',
        ),
        onValueChange: (_, __) {},
      );

      expect(cleanup, isNull);
    });

    test('a failed subscribe reaches the caller as a ServiceError', () async {
      when(() => sse.subscribe(
            subscriptionId: any(named: 'subscriptionId'),
            notifType: any(named: 'notifType'),
            referenceList: any(named: 'referenceList'),
            onNotification: any(named: 'onNotification'),
          )).thenAnswer((_) async => throw 'subscription failed');

      await expectLater(
        _service(sse: sse).subscribeValueChanges(
          widgetId: 'w1',
          subscription: const WidgetSubscriptionConfig(
            paths: ['Device.X.'],
            notifType: 'ValueChange',
          ),
          onValueChange: (_, __) {},
        ),
        throwsA(isA<ServiceError>()),
      );
    });
  });

  group('fetchHttpData', () {
    test('GETs the URL on the router with the session token, then maps it',
        () async {
      final requests = <http.Request>[];
      final client = MockClient((request) async {
        requests.add(request);
        return http.Response(
            '{"data": {"query": "1.2.3.4", "city": "Taipei"}}', 200);
      });
      final usp = MockUspClient();
      when(() => usp.sessionToken).thenReturn('session-token');

      final data = await _service(usp: usp, httpClient: client).fetchHttpData(
        const HttpDataSourceConfig(
          url: '/cgi-bin/ip-info.cgi',
          method: 'GET',
          mapping: {'ip': 'data.query', 'city': 'data.city'},
        ),
      );

      expect(requests, hasLength(1));
      expect(requests.single.method, 'GET');
      expect(requests.single.url.toString(),
          'http://192.168.1.1/cgi-bin/ip-info.cgi');
      expect(requests.single.headers['Authorization'], 'Bearer session-token');
      expect(requests.single.headers['Content-Type'],
          startsWith('application/json'));
      expect(data, {'ip': '1.2.3.4', 'city': 'Taipei'});
    });

    test('POSTs a data source whose method is not GET, with its body',
        () async {
      final requests = <http.Request>[];
      final client = MockClient((request) async {
        requests.add(request);
        return http.Response('{"rx": 7}', 200);
      });

      final data = await _service(httpClient: client).fetchHttpData(
        const HttpDataSourceConfig(
          url: '/cgi-bin/stats.cgi',
          body: {'iface': 'wan'},
          mapping: {'rx': 'rx'},
        ),
      );

      expect(requests.single.method, 'POST');
      expect(jsonDecode(requests.single.body), {'iface': 'wan'});
      expect(requests.single.headers.containsKey('Authorization'), isFalse,
          reason: 'no session token, no Authorization header');
      expect(data, {'rx': 7});
    });

    // #1895: the throttler key was http:POST:<url>, so within its 5 s cache
    // the second source got the first one's answer.
    test('POST sources on one URL with different bodies get their own answers',
        () async {
      final client = MockClient((request) async {
        final iface =
            (jsonDecode(request.body) as Map<String, dynamic>)['iface'];
        return http.Response(jsonEncode({'rx': iface == 'wan' ? 1 : 2}), 200);
      });
      final service =
          _service(httpClient: client, throttler: _productionThrottler());

      final wan = await service.fetchHttpData(const HttpDataSourceConfig(
        url: '/cgi-bin/stats.cgi',
        body: {'iface': 'wan'},
        mapping: {'rx': 'rx'},
      ));
      final lan = await service.fetchHttpData(const HttpDataSourceConfig(
        url: '/cgi-bin/stats.cgi',
        body: {'iface': 'lan'},
        mapping: {'rx': 'rx'},
      ));

      expect(wan, {'rx': 1});
      expect(lan, {'rx': 2});
    });

    test('refuses a URL that is not a local CGI path, without a request',
        () async {
      for (final url in ['https://evil.com/api', '/api/v1/data']) {
        final data = await _service(httpClient: _noHttp).fetchHttpData(
          HttpDataSourceConfig(url: url, mapping: const {'k': 'v'}),
        );
        expect(data, isNull, reason: url);
      }
    });

    test('refuses a .. segment in any encoding, or one that does not decode',
        () async {
      for (final url in _refusedCgiUrls) {
        for (final method in ['GET', 'POST']) {
          final data = await _service(httpClient: _noHttp).fetchHttpData(
            HttpDataSourceConfig(
                url: url, method: method, mapping: const {'k': 'v'}),
          );
          expect(data, isNull, reason: '$method $url');
        }
      }
    });

    test('returns null for a response that is not 200', () async {
      final client =
          MockClient((_) async => http.Response('Server Error', 500));

      final data = await _service(httpClient: client).fetchHttpData(
        const HttpDataSourceConfig(url: '/cgi-bin/x.cgi', mapping: {'k': 'v'}),
      );

      expect(data, isNull);
    });

    test(
        'a failed request or unreadable answer reaches the caller as a '
        'ServiceError', () async {
      const source =
          HttpDataSourceConfig(url: '/cgi-bin/x.cgi', mapping: {'k': 'v'});
      final dropped = MockClient((_) async => throw Exception('unreachable'));
      final notJson = MockClient((_) async => http.Response('<html>', 200));

      await expectLater(
        _service(httpClient: dropped).fetchHttpData(source),
        throwsA(isA<ServiceError>()),
      );
      await expectLater(
        _service(httpClient: notJson).fetchHttpData(source),
        throwsA(isA<ServiceError>()),
      );
      // Where the page has no origin (`Uri.base` is `file://` under test),
      // reading it throws — that too is a failed request, not a crash.
      await expectLater(
        _service(httpClient: notJson, baseUrl: null).fetchHttpData(source),
        throwsA(isA<ServiceError>()),
      );
    });

    test('goes through the throttler at low priority under http:<method>:<url>',
        () async {
      final throttler = _passThroughThrottler();
      final client = MockClient((_) async => http.Response('{}', 200));

      await _service(httpClient: client, throttler: throttler).fetchHttpData(
        const HttpDataSourceConfig(url: '/cgi-bin/x.cgi', mapping: {}),
      );

      verify(() => throttler.enqueue<http.Response>(
            cacheKey: 'http:POST:/cgi-bin/x.cgi',
            priority: RequestPriority.low,
            action: any(named: 'action'),
          )).called(1);
    });
  });

  _postCgiTests();
  _loaderFetchTests();
}

void _loaderFetchTests() {
  group('fetchWidgetEntries', () {
    test('reads widget id → template URL from apps and userApps in apps.json',
        () async {
      final requests = <http.Request>[];
      final client = MockClient((request) async {
        requests.add(request);
        return http.Response(
          jsonEncode({
            'apps': [
              {
                'name': 'adguard',
                'widget': {
                  'id': 'pkg_adguard',
                  'templateUrl': '/apps/adguard/widget.json'
                },
              },
              {'name': 'no-widget'},
              {
                'name': 'no-url',
                'widget': {'id': 'pkg_broken'},
              },
            ],
            'userApps': [
              {
                'name': 'speed',
                'widget': {
                  'id': 'pkg_speed',
                  'templateUrl': 'http://192.168.1.1/apps/speed/widget.json'
                },
              },
            ],
          }),
          200,
        );
      });

      final entries = await _service(httpClient: client).fetchWidgetEntries();

      expect(requests.single.method, 'GET');
      expect(
          requests.single.url.toString(), 'http://192.168.1.1/api/apps.json');
      expect(requests.single.headers.containsKey('Authorization'), isFalse);
      expect(entries, {
        'pkg_adguard': '/apps/adguard/widget.json',
        'pkg_speed': 'http://192.168.1.1/apps/speed/widget.json',
      });
    });

    test('returns null when apps.json is not 200', () async {
      final client = MockClient((_) async => http.Response('', 404));

      expect(await _service(httpClient: client).fetchWidgetEntries(), isNull);
    });

    test('a failed fetch or unreadable apps.json is a ServiceError', () async {
      final dropped = MockClient((_) async => throw Exception('unreachable'));
      final notJson = MockClient((_) async => http.Response('<html>', 200));

      await expectLater(_service(httpClient: dropped).fetchWidgetEntries(),
          throwsA(isA<ServiceError>()));
      await expectLater(_service(httpClient: notJson).fetchWidgetEntries(),
          throwsA(isA<ServiceError>()));
    });
  });

  group('fetchTemplate', () {
    const templateJson =
        '{"widgetId": "pkg_adguard", "displayName": "AdGuard"}';

    test('fetches a relative template URL from the router and parses it',
        () async {
      final requests = <http.Request>[];
      final client = MockClient((request) async {
        requests.add(request);
        return http.Response(templateJson, 200);
      });

      final template = await _service(httpClient: client)
          .fetchTemplate('/apps/adguard/widget.json');

      expect(requests.single.url.toString(),
          'http://192.168.1.1/apps/adguard/widget.json');
      expect(template?.widgetId, 'pkg_adguard');
      expect(template?.displayName, 'AdGuard');
    });

    test('fetches an absolute template URL on the router\'s own origin',
        () async {
      final requests = <http.Request>[];
      final client = MockClient((request) async {
        requests.add(request);
        return http.Response(templateJson, 200);
      });

      final template = await _service(httpClient: client)
          .fetchTemplate('http://192.168.1.1/apps/adguard/widget.json');

      expect(requests.single.url.toString(),
          'http://192.168.1.1/apps/adguard/widget.json');
      expect(template?.widgetId, 'pkg_adguard');
    });

    // #1895: a template decides which CGI paths the app POSTs to with the
    // JWT, so one from elsewhere is not fetched.
    test('skips a template on any other origin, without a request', () async {
      for (final url in [
        'http://10.0.0.1/apps/adguard/widget.json',
        'https://192.168.1.1/apps/adguard/widget.json',
        // Same host and port as the router; only the scheme differs.
        'https://192.168.1.1:80/apps/adguard/widget.json',
        'http://192.168.1.1:8080/apps/adguard/widget.json',
        // Relative as written, but `http://192.168.1.1@evil.com/...` once
        // the origin is put in front: evil.com is the host.
        '@evil.com/apps/adguard/widget.json',
      ]) {
        expect(await _service(httpClient: _noHttp).fetchTemplate(url), isNull,
            reason: url);
      }
    });

    test('returns null when the template is not 200', () async {
      final client = MockClient((_) async => http.Response('', 404));

      expect(
          await _service(httpClient: client).fetchTemplate('/w.json'), isNull);
    });

    test('a failed fetch or unreadable template is a ServiceError', () async {
      final dropped = MockClient((_) async => throw Exception('unreachable'));
      final notJson = MockClient((_) async => http.Response('<html>', 200));

      await expectLater(_service(httpClient: dropped).fetchTemplate('/w.json'),
          throwsA(isA<ServiceError>()));
      await expectLater(_service(httpClient: notJson).fetchTemplate('/w.json'),
          throwsA(isA<ServiceError>()));
    });
  });
}

void _postCgiTests() {
  group('postCgi', () {
    test('POSTs the body to the CGI URL with the session token; 200 succeeds',
        () async {
      final requests = <http.Request>[];
      final client = MockClient((request) async {
        requests.add(request);
        return http.Response('{}', 200);
      });
      final usp = MockUspClient();
      when(() => usp.sessionToken).thenReturn('session-token');

      final result = await _service(usp: usp, httpClient: client).postCgi(
        url: '/cgi-bin/adguard.cgi',
        body: {'enabled': true},
      );

      expect(result, isA<CgiCallSuccess>());
      expect(requests.single.method, 'POST');
      expect(requests.single.url.toString(),
          'http://192.168.1.1/cgi-bin/adguard.cgi');
      expect(jsonDecode(requests.single.body), {'enabled': true});
      expect(requests.single.headers['Authorization'], 'Bearer session-token');
    });

    test('another status is a failure that carries it', () async {
      final client = MockClient((_) async => http.Response('busy', 503));

      final result =
          await _service(httpClient: client).postCgi(url: '/cgi-bin/x.cgi');

      expect(result, isA<CgiCallFailure>());
      expect((result as CgiCallFailure).statusCode, 503);
    });

    test('refuses a URL that is not a local CGI path, without a request',
        () async {
      for (final url in ['https://evil.com/steal', '/api/v1/hack']) {
        expect(await _service(httpClient: _noHttp).postCgi(url: url),
            isA<CgiCallSkipped>(),
            reason: url);
      }
    });

    test('refuses a .. segment in any encoding, or one that does not decode',
        () async {
      for (final url in _refusedCgiUrls) {
        expect(await _service(httpClient: _noHttp).postCgi(url: url),
            isA<CgiCallSkipped>(),
            reason: url);
      }
    });

    test('sends a CGI path under /cgi-bin/, with or without a query', () async {
      final sent = <String>[];
      final client = MockClient((request) async {
        sent.add(request.url.toString());
        return http.Response('{}', 200);
      });

      for (final url in _cgiUrls) {
        expect(await _service(httpClient: client).postCgi(url: url),
            isA<CgiCallSuccess>(),
            reason: url);
      }

      expect(sent, [
        'http://192.168.1.1/cgi-bin/x.cgi',
        'http://192.168.1.1/cgi-bin/sub/x.cgi',
        'http://192.168.1.1/cgi-bin/x.cgi?from=../y',
      ]);
    });

    test('a failed request reaches the caller as a ServiceError', () async {
      final dropped = MockClient((_) async => throw Exception('unreachable'));

      await expectLater(
        _service(httpClient: dropped).postCgi(url: '/cgi-bin/x.cgi'),
        throwsA(isA<ServiceError>()),
      );
    });

    // #1895: under the throttler's 5 s cache a repeat returned the first
    // answer and sent nothing, while the card still said "Action completed".
    test('every call is sent, even right after one to the same URL', () async {
      final bodies = <Object?>[];
      final client = MockClient((request) async {
        bodies.add(jsonDecode(request.body));
        return http.Response('{}', 200);
      });
      final service =
          _service(httpClient: client, throttler: _productionThrottler());

      for (final body in [
        {'n': 1},
        {'n': 1},
        {'n': 2},
      ]) {
        expect(await service.postCgi(url: '/cgi-bin/x.cgi', body: body),
            isA<CgiCallSuccess>());
      }

      expect(bodies, [
        {'n': 1},
        {'n': 1},
        {'n': 2},
      ]);
    });

    test('calls made at once are each sent and each get their own answer',
        () async {
      final client = MockClient((request) async {
        final n = (jsonDecode(request.body) as Map<String, dynamic>)['n'];
        return http.Response('{}', n == 1 ? 200 : 503);
      });
      final service =
          _service(httpClient: client, throttler: _productionThrottler());

      final results = await Future.wait([
        service.postCgi(url: '/cgi-bin/x.cgi', body: {'n': 1}),
        service.postCgi(url: '/cgi-bin/x.cgi', body: {'n': 2}),
      ]);

      expect(results[0], isA<CgiCallSuccess>());
      expect(results[1], isA<CgiCallFailure>());
      expect((results[1] as CgiCallFailure).statusCode, 503);
    });

    test(
        'goes through the throttler at low priority, under a cgi:<url> key of '
        'its own and with no cache', () async {
      final throttler = _passThroughThrottler();
      final client = MockClient((_) async => http.Response('{}', 200));
      final service = _service(httpClient: client, throttler: throttler);

      await service.postCgi(url: '/cgi-bin/x.cgi');
      await service.postCgi(url: '/cgi-bin/x.cgi');

      final keys = verify(() => throttler.enqueue<http.Response>(
            cacheKey: captureAny(named: 'cacheKey'),
            cacheTtl: Duration.zero,
            priority: RequestPriority.low,
            action: any(named: 'action'),
          )).captured;
      expect(keys, hasLength(2));
      expect(keys, everyElement(startsWith('cgi:/cgi-bin/x.cgi')));
      expect(keys.toSet(), hasLength(2), reason: 'one key per call');
    });
  });
}

/// The throttler as the app builds it, with its 5 s cache, so a test sees
/// what a repeat within those 5 s gets. Only the stagger is removed.
BridgeRequestThrottler _productionThrottler() =>
    BridgeRequestThrottler(staggerDelay: Duration.zero);

/// A throttler that runs every request at once, so a test can read the cache
/// key and priority a request was queued under.
MockBridgeRequestThrottler _passThroughThrottler() {
  final throttler = MockBridgeRequestThrottler();
  when(() => throttler.enqueue<http.Response>(
            cacheKey: any(named: 'cacheKey'),
            cacheTtl: any(named: 'cacheTtl'),
            priority: any(named: 'priority'),
            action: any(named: 'action'),
          ))
      .thenAnswer((invocation) => (invocation.namedArguments[#action]
          as Future<http.Response> Function())());
  return throttler;
}
