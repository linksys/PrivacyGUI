// Moved from test/core/usp/models/operate_result_test.dart with the models
// and their readers (#2170): the ping and traceroute results are page models
// now, read from the router's answer by services/diagnostic_tool_result_readers.

import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/usp/models/operate_result.dart';
import 'package:privacy_gui/page/unified_diagnostics/models/diagnostic_tool_results.dart';
import 'package:privacy_gui/page/unified_diagnostics/services/diagnostic_tool_result_readers.dart';

void main() {
  // ---------------------------------------------------------------------------
  // PingResult
  // ---------------------------------------------------------------------------
  group('PingResult', () {
    test('constructor stores all fields', () {
      final ping = PingResult(
        host: '8.8.8.8',
        successCount: 5,
        failureCount: 1,
        avgResponseTime: 20,
        minResponseTime: 10,
        maxResponseTime: 30,
        status: 'Complete',
        isComplete: true,
      );
      expect(ping.host, '8.8.8.8');
      expect(ping.successCount, 5);
      expect(ping.failureCount, 1);
      expect(ping.avgResponseTime, 20);
      expect(ping.minResponseTime, 10);
      expect(ping.maxResponseTime, 30);
      expect(ping.status, 'Complete');
    });

    test('isComplete when status=Complete', () {
      // Read through the reader: it decides isComplete (#2189).
      final ping = pingResultOf(
        OperateResult(
          commandName: 'IPPing()',
          commandKey: '',
          status: 'Complete',
          outputArgs: {
            'SuccessCount': '5',
            'FailureCount': '0',
            'AverageResponseTime': '20',
            'MinimumResponseTime': '10',
            'MaximumResponseTime': '30',
          },
        ),
        '8.8.8.8',
      );
      expect(ping.isComplete, isTrue);
    });

    test('totalCount = success + failure', () {
      final ping = PingResult(
        host: '8.8.8.8',
        successCount: 7,
        failureCount: 3,
        avgResponseTime: 0,
        minResponseTime: 0,
        maxResponseTime: 0,
        status: 'Complete',
        isComplete: true,
      );
      expect(ping.totalCount, 10);
    });

    test('successRate calculation', () {
      final ping = PingResult(
        host: '8.8.8.8',
        successCount: 5,
        failureCount: 5,
        avgResponseTime: 0,
        minResponseTime: 0,
        maxResponseTime: 0,
        status: 'Complete',
        isComplete: true,
      );
      expect(ping.successRate, 50.0);
    });

    test('successRate zero when totalCount=0', () {
      final ping = PingResult(
        host: '8.8.8.8',
        successCount: 0,
        failureCount: 0,
        avgResponseTime: 0,
        minResponseTime: 0,
        maxResponseTime: 0,
        status: 'Complete',
        isComplete: true,
      );
      expect(ping.successRate, 0);
    });

    test('the reader parses all fields', () {
      final result = OperateResult(
        commandName: 'IPPing()',
        commandKey: 'key-1',
        status: 'Complete',
        outputArgs: {
          'SuccessCount': '10',
          'FailureCount': '2',
          'AverageResponseTime': '25',
          'MinimumResponseTime': '5',
          'MaximumResponseTime': '50',
        },
      );
      final ping = pingResultOf(result, '8.8.8.8');
      expect(ping.successCount, 10);
      expect(ping.failureCount, 2);
      expect(ping.avgResponseTime, 25);
      expect(ping.minResponseTime, 5);
      expect(ping.maxResponseTime, 50);
    });

    test('the reader handles missing keys', () {
      final result = OperateResult(
        commandName: 'IPPing()',
        commandKey: '',
        status: 'Complete',
        outputArgs: {},
      );
      final ping = pingResultOf(result, '1.1.1.1');
      expect(ping.successCount, 0);
      expect(ping.failureCount, 0);
      expect(ping.avgResponseTime, 0);
    });

    test('the reader handles non-numeric values', () {
      final result = OperateResult(
        commandName: 'IPPing()',
        commandKey: '',
        status: 'Complete',
        outputArgs: {
          'SuccessCount': 'abc',
          'FailureCount': '',
          'AverageResponseTime': 'NaN',
        },
      );
      final ping = pingResultOf(result, '8.8.8.8');
      expect(ping.successCount, 0);
      expect(ping.failureCount, 0);
      expect(ping.avgResponseTime, 0);
    });

    test('the reader uses host parameter', () {
      final result = OperateResult(
        commandName: 'IPPing()',
        commandKey: '',
        status: 'Complete',
        outputArgs: {},
      );
      final ping = pingResultOf(result, 'google.com');
      expect(ping.host, 'google.com');
    });

    test('the reader preserves status', () {
      final result = OperateResult(
        commandName: 'IPPing()',
        commandKey: '',
        status: 'Error',
        outputArgs: {},
      );
      final ping = pingResultOf(result, '8.8.8.8');
      expect(ping.status, 'Error');
      expect(ping.isComplete, isFalse);
    });

    // #2049 item 6: with no reply, the firmware fills the times with
    // placeholders — QA saw `Min 9999ms` on a ping that never left.
    test('a ping no host answered has no measurements', () {
      final ping = pingResultOf(
        const OperateResult(
          commandName: 'IPPing()',
          commandKey: 'k',
          status: 'Error_CannotResolveHostName',
          outputArgs: {
            'Status': 'Error_CannotResolveHostName',
            'SuccessCount': '0',
            'FailureCount': '0',
            'AverageResponseTime': '0',
            'MinimumResponseTime': '9999',
            'MaximumResponseTime': '0',
          },
        ),
        'no-such-host.invalid',
      );
      expect(ping.hasMeasurements, isFalse);
    });

    test('a ping with a reply has measurements', () {
      final ping = pingResultOf(
        const OperateResult(
          commandName: 'IPPing()',
          commandKey: 'k',
          status: 'Complete',
          outputArgs: {'SuccessCount': '1', 'FailureCount': '3'},
        ),
        '8.8.8.8',
      );
      expect(ping.hasMeasurements, isTrue);
    });

    group('failureReason', () {
      // Read through the reader: it decides what the status means (#2189).
      PingResult withStatus(String status) => pingResultOf(
            OperateResult(
              commandName: 'IPPing()',
              commandKey: '',
              status: status,
              outputArgs: {},
            ),
            'h',
          );

      test('a completed ping has none, even with every packet lost', () {
        expect(withStatus('Complete').failureReason, isNull);
      });

      test('a host name the router could not resolve says so', () {
        expect(withStatus('Error_CannotResolveHostName').failureReason,
            PingFailureReason.cannotResolveHostName);
      });

      test('any other failure is reported as one, never dropped', () {
        // TR-181's other two (`Error_Internal`, `Error_Other`), and `Error`,
        // which a refused Operate reads as.
        for (final status in ['Error_Internal', 'Error_Other', 'Error']) {
          expect(withStatus(status).failureReason, PingFailureReason.other,
              reason: status);
        }
      });
    });
  });

  // ---------------------------------------------------------------------------
  // TracerouteHop
  // ---------------------------------------------------------------------------
  group('TracerouteHop', () {
    test('constructor stores fields', () {
      final hop = TracerouteHop(
        hopNumber: 3,
        host: 'router.local',
        hostAddress: '192.168.1.1',
        rtTimes: [10, 20, 30],
      );
      expect(hop.hopNumber, 3);
      expect(hop.host, 'router.local');
      expect(hop.hostAddress, '192.168.1.1');
      expect(hop.rtTimes, [10, 20, 30]);
    });

    test('avgRoundTrip calculation', () {
      final hop = TracerouteHop(
        hopNumber: 1,
        host: '',
        hostAddress: '',
        rtTimes: [10, 20, 30],
      );
      expect(hop.avgRoundTrip, 20); // (10+20+30)/3 = 20
    });

    test('avgRoundTrip empty list returns 0', () {
      final hop = TracerouteHop(
        hopNumber: 1,
        host: '',
        hostAddress: '',
        rtTimes: [],
      );
      expect(hop.avgRoundTrip, 0);
    });

    test('avgRoundTrip rounds correctly', () {
      final hop = TracerouteHop(
        hopNumber: 1,
        host: '',
        hostAddress: '',
        rtTimes: [10, 11], // avg = 10.5 → round to 11
      );
      expect(hop.avgRoundTrip, 11);
    });
  });

  // ---------------------------------------------------------------------------
  // TracerouteResult
  // ---------------------------------------------------------------------------
  group('TracerouteResult', () {
    test('constructor stores fields', () {
      final result = TracerouteResult(
        host: '8.8.8.8',
        status: 'Complete',
        hops: [
          TracerouteHop(
            hopNumber: 1,
            host: 'gw',
            hostAddress: '192.168.1.1',
            rtTimes: [5],
          ),
        ],
        isComplete: true,
      );
      expect(result.host, '8.8.8.8');
      expect(result.status, 'Complete');
      expect(result.hops.length, 1);
    });

    test('isComplete when status=Complete', () {
      // Read through the reader: it decides isComplete (#2189).
      final result = tracerouteResultOf(
        OperateResult(
          commandName: 'TraceRoute()',
          commandKey: '',
          status: 'Complete',
          outputArgs: {},
        ),
        '8.8.8.8',
      );
      expect(result.isComplete, isTrue);
    });

    test('the reader parses hops', () {
      final operateResult = OperateResult(
        commandName: 'TraceRoute()',
        commandKey: 'key-1',
        status: 'Complete',
        outputArgs: {
          'RouteHops.1.Host': 'gw.local',
          'RouteHops.1.HostAddress': '192.168.1.1',
          'RouteHops.1.RTTimes': '5,10,15',
          'RouteHops.2.Host': 'isp.node',
          'RouteHops.2.HostAddress': '10.0.0.1',
          'RouteHops.2.RTTimes': '20,25,30',
          'RouteHops.3.Host': 'target',
          'RouteHops.3.HostAddress': '8.8.8.8',
          'RouteHops.3.RTTimes': '35,40',
        },
      );
      final result = tracerouteResultOf(operateResult, '8.8.8.8');
      expect(result.hops.length, 3);
      expect(result.hops[0].hopNumber, 1);
      expect(result.hops[0].host, 'gw.local');
      expect(result.hops[0].rtTimes, [5, 10, 15]);
      expect(result.hops[1].hopNumber, 2);
      expect(result.hops[2].hopNumber, 3);
    });

    test('the reader sorts by hopNumber', () {
      final operateResult = OperateResult(
        commandName: 'TraceRoute()',
        commandKey: '',
        status: 'Complete',
        outputArgs: {
          'RouteHops.3.Host': 'c',
          'RouteHops.3.HostAddress': '3.3.3.3',
          'RouteHops.3.RTTimes': '30',
          'RouteHops.1.Host': 'a',
          'RouteHops.1.HostAddress': '1.1.1.1',
          'RouteHops.1.RTTimes': '10',
        },
      );
      final result = tracerouteResultOf(operateResult, 'target');
      expect(result.hops.first.hopNumber, 1);
      expect(result.hops.last.hopNumber, 3);
    });

    test('the reader handles empty RTTimes', () {
      final operateResult = OperateResult(
        commandName: 'TraceRoute()',
        commandKey: '',
        status: 'Complete',
        outputArgs: {
          'RouteHops.1.Host': 'gw',
          'RouteHops.1.HostAddress': '192.168.1.1',
          'RouteHops.1.RTTimes': '',
        },
      );
      final result = tracerouteResultOf(operateResult, 'host');
      expect(result.hops[0].rtTimes, isEmpty);
    });

    test('the reader handles no hops', () {
      final operateResult = OperateResult(
        commandName: 'TraceRoute()',
        commandKey: '',
        status: 'Error',
        outputArgs: {
          'Status': 'Error',
        },
      );
      final result = tracerouteResultOf(operateResult, 'host');
      expect(result.hops, isEmpty);
      expect(result.isComplete, isFalse);
    });
  });
}
