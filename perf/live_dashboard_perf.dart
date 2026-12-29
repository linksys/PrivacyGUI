// Frame times of the dashboard as Live and as the grid (#2145, epic row 5).
//
// Not part of the app. Run it in a profile web build, in a real browser window
// (a headless one rasterises in software, so its numbers say nothing):
//
//   fvm flutter run --profile -d web-server --web-port 61673 \
//     -t perf/live_dashboard_perf.dart
//
// then open http://localhost:61673 in Chrome at 1280 x 860, on a 120 Hz
// display. It runs every scenario on its own, prints one `PERF_RESULT {json}`
// line per scenario to the console, and ends on a table of the results.
// `perf/chrome_run.mjs` does the sizing and collects the lines.
//
// After editing this file, stop `flutter run` before it recompiles, or let the
// recompile finish: stopped halfway, it leaves a main.dart.js with a hole of
// NUL bytes in .dart_tool/flutter_build, which the next run serves as current.
//
// The method follows linksys/privacyGUI-UI-kit#148's measurement of the living
// view on its own, so the two can be read side by side: the same item counts
// (one router, 3, 6 or 9 mesh nodes, the rest devices, every link with a rate),
// the same phases (2 s of warm-up, then 10 s measured, at rest and with an item
// locked) and the same numbers (FrameTiming build + raster, p50 and p99, and
// the frames delivered). What differs is the subject: this is the whole page,
// with the header and the card column, under the app's own theme, and the
// leaves fold as the page folds them (adaptive), where #148 kept every leaf.
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/page/_shared/models/backhaul_info.dart';
import 'package:privacy_gui/page/_shared/models/client_device.dart';
import 'package:privacy_gui/page/_shared/models/mesh_network.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/page/_shared/models/wifi_connection_info.dart';
import 'package:privacy_gui/page/dashboard/views/usp_sliver_dashboard_view.dart';
import 'package:privacy_gui/page/devices/providers/devices_data_provider.dart';
import 'package:privacy_gui/page/topology/views/components/node_detail_popup.dart';
import 'package:privacy_gui/localization/fallback_font_resolver.dart';
import 'package:privacy_gui/theme/theme_json_config.dart';
import 'package:ui_kit_library/ui_kit.dart';

import '../test/mocks/provider_overrides/mock_dashboard_page.dart';

const _warmUp = Duration(seconds: 2);
const _measured = Duration(seconds: 10);
const _itemCounts = [16, 50, 100];

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const _PerfRun());
}

/// One page to measure: the dashboard in one style, over a network of
/// [items] items.
class _Scenario {
  const _Scenario({required this.live, required this.items});

  final bool live;
  final int items;

  String get name => '${live ? 'live' : 'grid'}-$items';

  /// Overrides for a fresh container. The dashboard's own fixture, with the
  /// stored style the page reads on open, and the network replaced.
  List<Override> overrides() => [
        ...(live ? liveDashboardPageOverrides() : dashboardPageOverrides()),
        devicesDataProvider
            .overrideWith(() => _FixedDevicesData(syntheticNetwork(items))),
      ];
}

class _FixedDevicesData extends DevicesDataNotifier {
  _FixedDevicesData(this._data);

  final DevicesData _data;

  @override
  Future<DevicesData> build() async => _data;
}

/// A network of [items] items in #148's shape: one router, 3, 6 or 9 mesh
/// nodes on Wi-Fi backhaul, and the rest devices, dealt round the router and
/// the nodes. One device in five is wired; the others have Wi-Fi link rates
/// from 6 Mbps to 2.4 Gbps, so the light runs at every speed.
DevicesData syntheticNetwork(int items) {
  final nodeCount = items <= 16 ? 3 : (items <= 50 ? 6 : 9);
  final deviceCount = items - 1 - nodeCount;
  const routerId = '02:00:00:00:00:00';
  String nodeId(int i) => '02:00:00:00:01:${_hex(i)}';
  const rates = [6000, 54000, 144000, 433000, 866000, 1200000, 2400000];

  final clientsOf = <String, List<ClientDevice>>{
    routerId: [],
    for (var i = 0; i < nodeCount; i++) nodeId(i): [],
  };
  final parents = clientsOf.keys.toList();
  for (var i = 0; i < deviceCount; i++) {
    final parent = parents[i % parents.length];
    final wired = i % 5 == 4;
    clientsOf[parent]!.add(ClientDevice(
      mac: '02:00:00:01:${_hex(i ~/ 256)}:${_hex(i % 256)}',
      ip: '192.168.1.${10 + i}',
      hostName: 'Device ${i + 1}',
      isActive: true,
      connectionType: wired ? ConnectionType.wired : ConnectionType.wifi,
      wifi: wired
          ? null
          : WifiConnectionInfo(
              signalStrength: -40 - (i * 7) % 40,
              band: i.isEven ? '5GHz' : '2.4GHz',
              downlinkRate: rates[i % rates.length],
            ),
      parentNodeId: parent,
    ));
  }

  return DevicesData(
    meshNetwork: MeshNetwork(
      master: MasterNode(
        deviceId: routerId,
        model: 'MR7500',
        manufacturer: 'Linksys',
        serialNumber: 'PERF0000',
        softwareVersion: '2.0.0',
        connectedClients: clientsOf[routerId]!,
      ),
      slaves: [
        for (var i = 0; i < nodeCount; i++)
          SlaveNode(
            deviceId: nodeId(i),
            dataElementsId: '02:00:00:00:02:${_hex(i)}',
            model: 'MX2000',
            manufacturer: 'Linksys',
            serialNumber: 'PERF${1000 + i}',
            softwareVersion: '2.0.0',
            connectedClients: clientsOf[nodeId(i)]!,
            backhaul: BackhaulInfo(
              linkType: 'Wi-Fi',
              signalStrength: -50 - i,
              downlinkRate: rates[(i + 3) % rates.length],
              parentNodeId: routerId,
            ),
          ),
      ],
    ),
  );
}

String _hex(int v) => v.toRadixString(16).padLeft(2, '0');

/// What one phase measured.
class _Phase {
  _Phase(this.frames, this.over);

  final List<FrameTiming> frames;
  final Duration over;

  double get fps => frames.length / (over.inMicroseconds / 1e6);

  List<double> get _work => [
        for (final f in frames)
          (f.buildDuration + f.rasterDuration).inMicroseconds / 1000,
      ]..sort();

  double percentile(double p) {
    final work = _work;
    if (work.isEmpty) return 0;
    final index = ((work.length - 1) * p).round();
    return work[index];
  }

  Map<String, Object> toJson() => {
        'frames': frames.length,
        'fps': _round(fps),
        'workP50Ms': _round(percentile(0.5)),
        'workP99Ms': _round(percentile(0.99)),
      };
}

double _round(double v) => (v * 10).round() / 10;

class _PerfRun extends StatefulWidget {
  const _PerfRun();

  @override
  State<_PerfRun> createState() => _PerfRunState();
}

class _PerfRunState extends State<_PerfRun> {
  final _scenarios = [
    for (final live in [true, false])
      for (final items in _itemCounts) _Scenario(live: live, items: items),
  ];
  final _results = <Map<String, Object?>>[];
  final _timings = <FrameTiming>[];

  int _index = -1;
  ProviderContainer? _container;
  String _status = 'starting';

  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addTimingsCallback(_timings.addAll);
    WidgetsBinding.instance.addPostFrameCallback((_) => _runAll());
  }

  Future<void> _runAll() async {
    for (var i = 0; i < _scenarios.length; i++) {
      _results.add(await _run(i));
    }
    _container?.dispose();
    setState(() {
      _index = _scenarios.length;
      _container = null;
      _status = 'done';
    });
    // ignore: avoid_print
    print('PERF_DONE ${jsonEncode(_results)}');
  }

  Future<Map<String, Object?>> _run(int i) async {
    final scenario = _scenarios[i];
    final previous = _container;
    final container = ProviderContainer(overrides: scenario.overrides());
    setState(() {
      _index = i;
      _container = container;
      _status = '${scenario.name}: mounting';
    });
    previous?.dispose();

    // Mount: the longest frame in the first second after the page appears,
    // which is the frame the map settles and first draws in.
    _timings.clear();
    await Future<void>.delayed(const Duration(seconds: 1));
    final mount = _timings.isEmpty
        ? 0.0
        : _timings
            .map((f) => (f.buildDuration + f.rasterDuration).inMicroseconds)
            .reduce(math.max)
            .toDouble();

    final rest = await _phase('${scenario.name}: at rest');

    // Leaves fold under `adaptive`, so the number of items drawn is part of
    // what was measured: a disc is built only while it is shown.
    final drawn = _count((w) =>
        w is Semantics &&
        (w.properties.identifier?.startsWith('topology-node-') ?? false));

    _Phase? locked;
    bool? lockShown;
    if (scenario.live) {
      // A device, as a user would pick one: the column shows its details.
      final topology = _find<AppTopology>();
      final controller = topology?.controller;
      final device = (topology?.topology?.nodes ?? const <GraphNode>[])
          .where(
              (n) => n.identifier?.startsWith('topology-node-client-') ?? false)
          .firstOrNull;
      if (controller != null && device != null) {
        controller.select(device.id);
        locked = await _phase('${scenario.name}: locked');
        lockShown = _count((w) => w is NodeDetailPopup) > 0;
        controller.clearSelection();
      }
    }

    final result = <String, Object?>{
      'scenario': scenario.name,
      'items': scenario.items,
      'style': scenario.live ? 'live' : 'grid',
      'mountMs': _round(mount / 1000),
      'drawnItems': drawn,
      'rest': rest.toJson(),
      'locked': locked?.toJson(),
      'lockShowsDetails': lockShown,
    };
    // ignore: avoid_print
    print('PERF_RESULT ${jsonEncode(result)}');
    return result;
  }

  Future<_Phase> _phase(String label) async {
    setState(() => _status = '$label: warming up');
    await Future<void>.delayed(_warmUp);
    _timings.clear();
    setState(() => _status = '$label: measuring');
    // The status line itself is a frame; let it pass before counting.
    await Future<void>.delayed(const Duration(milliseconds: 50));
    _timings.clear();
    final watch = Stopwatch()..start();
    await Future<void>.delayed(_measured);
    watch.stop();
    // Timings arrive in batches, a frame or so late.
    await Future<void>.delayed(const Duration(milliseconds: 200));
    return _Phase(List.of(_timings), watch.elapsed);
  }

  /// How many widgets in the tree [test] accepts. On the grid this counts the
  /// topology card's items too, which is the same graph.
  int _count(bool Function(Widget) test) {
    var n = 0;
    void visit(Element element) {
      if (test(element.widget)) n++;
      element.visitChildren(visit);
    }

    WidgetsBinding.instance.rootElement?.visitChildren(visit);
    return n;
  }

  /// The first widget of type [T] in the tree.
  T? _find<T extends Widget>() {
    T? found;
    void visit(Element element) {
      if (found != null) return;
      if (element.widget is T) {
        found = element.widget as T;
        return;
      }
      element.visitChildren(visit);
    }

    WidgetsBinding.instance.rootElement?.visitChildren(visit);
    return found;
  }

  /// Built once: a new [ThemeData] on every status change would animate the
  /// theme, and that is not what is being measured.
  final _theme = FallbackFontResolver.withFallbackFont(
    ThemeJsonConfig.defaultConfig().createLightTheme(),
    const Locale('en'),
  );

  @override
  Widget build(BuildContext context) {
    final container = _container;
    final Widget body = container == null
        ? _ResultsTable(results: _results, status: _status)
        : UncontrolledProviderScope(
            key: ValueKey(_index),
            container: container,
            child: const UspSliverDashboardView(),
          );
    return MaterialApp(
      theme: _theme,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: body),
    );
  }
}

class _ResultsTable extends StatelessWidget {
  const _ResultsTable({required this.results, required this.status});

  final List<Map<String, Object?>> results;
  final String status;

  @override
  Widget build(BuildContext context) {
    String phase(Object? json) {
      if (json is! Map) return '—';
      return '${json['fps']} fps · ${json['workP50Ms']} / ${json['workP99Ms']} ms';
    }

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text('Live dashboard frame times — $status'),
        const SizedBox(height: 16),
        for (final r in results)
          Text('${r['scenario']}: mount ${r['mountMs']} ms · rest '
              '${phase(r['rest'])} · locked ${phase(r['locked'])}'),
      ],
    );
  }
}
