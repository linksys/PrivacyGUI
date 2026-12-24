import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/topology/helpers/topology_flow.dart';

/// How lively a link's light reads on the living map (#2145, the curve from
/// #2137): its link rate on a log scale, 10 Mbps or less the slowest and
/// 10 Gbps the fastest. Rates are in kbps, as the router reports them.
void main() {
  test('10 Mbps runs the slowest and 10 Gbps the fastest', () {
    expect(topologyFlow(kbps: 10000, wired: false), 0);
    expect(topologyFlow(kbps: 10000000, wired: false), 1);
  });

  test('between them, each tenfold step is a third of the way', () {
    expect(topologyFlow(kbps: 100000, wired: false), closeTo(1 / 3, 1e-9));
    expect(topologyFlow(kbps: 1000000, wired: true), closeTo(2 / 3, 1e-9));
  });

  test('rates outside that range are held at its ends', () {
    expect(topologyFlow(kbps: 1000, wired: false), 0);
    expect(topologyFlow(kbps: 40000000, wired: true), 1);
  });

  // A link the router reports no rate for is still a working link, so it runs
  // at what its medium usually carries rather than not at all.
  test(
      'a rate the router does not report reads as 1 Gbps wired, 100 Mbps '
      'over Wi-Fi', () {
    expect(topologyFlow(kbps: null, wired: true), closeTo(2 / 3, 1e-9));
    expect(topologyFlow(kbps: null, wired: false), closeTo(1 / 3, 1e-9));
  });

  test('a rate of 0 is no reading, not a stopped link', () {
    expect(topologyFlow(kbps: 0, wired: false), closeTo(1 / 3, 1e-9));
  });
}
