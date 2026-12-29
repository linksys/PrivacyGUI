import 'dart:math' as math;

/// How lively a link's light reads on the living map, from 0.0 to 1.0
/// (`GraphEdge.flow`, ui_kit 3.8.0), from the link rate the router reports.
///
/// The kit takes the number and derives nothing; this is where a rate becomes
/// one (#2145, with #2137's curve): a log scale, so each tenfold step in rate
/// is a third of the range, with 10 Mbps or less at the slowest and 10 Gbps at
/// the fastest. Link rate rather than throughput, because the router reports
/// the rate and throughput would react too late (product decision,
/// 2026-12-17).
///
/// The rate is `LastDataDownlinkRate`: the rate the last data frame went at,
/// not a negotiated rate. An idle Wi-Fi client often reads about 6 Mbps, so it
/// runs at the slowest, which is how the reference map behaves too (kept,
/// 2026-12-21).
///
/// [kbps] is the rate as TR-181 reports it. A rate the router does not give —
/// null, or 0, which `LastDataDownlinkRate` reads before any data has moved —
/// is a working link all the same, so it runs at what its medium usually
/// carries: 1 Gbps when [wired], 100 Mbps over Wi-Fi.
double topologyFlow({required int? kbps, required bool wired}) {
  final mbps = kbps == null || kbps <= 0
      ? (wired ? _unreportedWiredMbps : _unreportedWifiMbps)
      : kbps / 1000;
  return ((math.log(mbps) / math.ln10 - 1) / 3).clamp(0.0, 1.0);
}

const double _unreportedWiredMbps = 1000;
const double _unreportedWifiMbps = 100;
