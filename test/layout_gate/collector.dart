/// Collects RenderFlex overflows while a tree is pumped (#1802).
///
/// Ported from 2.x's `test/layout_gate/collector.dart`, without the
/// baseline-recording hooks.
library;

import 'package:flutter/foundation.dart';

import 'incident.dart';

Future<T> runWithOverflowCollection<T>(
  Future<T> Function(List<OverflowIncident> sink) body,
) async {
  final incidents = <OverflowIncident>[];
  final original = FlutterError.onError;
  FlutterError.onError = (FlutterErrorDetails details) {
    final report = details.exceptionAsString();
    if (isOverflowError(report)) {
      // `toString()` carries the "error-causing widget" block with its
      // creation location; `exceptionAsString()` is the one line.
      incidents
          .add(OverflowIncident.parse(report, fullLog: details.toString()));
      return;
    }
    original?.call(details);
  };
  try {
    return await body(incidents);
  } finally {
    FlutterError.onError = original;
  }
}
