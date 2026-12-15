/// One RenderFlex overflow, read from Flutter's report (#1802).
///
/// Ported from 2.x's `test/layout_gate/incident.dart`, trimmed to what 1.x's
/// measurement and gate read. Left out: the golden-report dump transforms, the
/// pub-cache path collapsing and the Windows path handling.
library;

import 'dart:io';

const double kOverflowTolerancePx = 2.0;

/// One RenderFlex overflow captured during a pump.
class OverflowIncident {
  /// How many logical pixels the child exceeded its parent by.
  final double pixels;

  /// The side it overflowed on: `right`, `bottom`, `left` or `top`, or
  /// `unknown` when the report could not be read.
  final String side;

  /// The widget Flutter blamed, e.g. `Row`, or null when the dump named none.
  final String? widget;

  /// Where that widget was created, as `file:line` relative to the repository,
  /// or null when the location did not resolve to a file in the repository.
  final String? site;

  const OverflowIncident({
    required this.pixels,
    required this.side,
    this.widget,
    this.site,
  });

  static final _clause = RegExp(r'([\d.]+(?:e-?\d+)?) pixels on the (\w+)');

  factory OverflowIncident.parse(
    String report, {
    String fullLog = '',
    String? runDirectory,
  }) {
    var pixels = -1.0;
    var side = 'unknown';
    for (final match in _clause.allMatches(report)) {
      final amount = double.tryParse(match.group(1)!);
      if (amount != null && amount > pixels) {
        pixels = amount;
        side = match.group(2)!;
      }
    }
    final location = _location(
      fullLog.isEmpty ? report : fullLog,
      runDirectory ?? Directory.current.path,
    );
    return OverflowIncident(
      pixels: pixels < 0 ? unparseablePixels : pixels,
      side: side,
      widget: location?.widget,
      site: location?.site,
    );
  }

  /// The amount of a report this parser could not read.
  static const double unparseablePixels = double.infinity;
}

/// Whether [exceptionAsString] is Flutter's own overflow report,
/// "A <RenderObject> overflowed by <n> pixels on the <side>.", the one error
/// the collector may take instead of letting it fail the test.
bool isOverflowError(String exceptionAsString) =>
    exceptionAsString.contains('overflowed by') &&
    exceptionAsString.contains('pixels on the');

/// A creation location as Flutter prints it after a widget's name, e.g.
/// `Row:file:///abs/lib/page/foo/bar.dart:47:12`.
final RegExp _creationLocation =
    RegExp(r'([A-Za-z_]\w*):file://(/[^\s:]+):(\d+):(\d+)');

const String _widgetBlock = 'The relevant error-causing widget was';

({String widget, String? site})? _location(String dump, String runDirectory) {
  final start = dump.indexOf(_widgetBlock);
  if (start == -1) return null;
  final match = _creationLocation.firstMatch(dump.substring(start));
  if (match == null) return null;

  final path = _decoded(match.group(2)!);
  final root = runDirectory.endsWith('/') ? runDirectory : '$runDirectory/';
  // A path outside the repository embeds someone's home directory or a
  // runner's workspace, so it is no key: the widget is kept, the site is not.
  final site = path.startsWith(root)
      ? '${path.substring(root.length)}:${match.group(3)}'
      : null;
  return (widget: match.group(1)!, site: site);
}

String _decoded(String path) {
  if (!path.contains('%')) return path;
  try {
    return Uri.decodeFull(path);
  } on ArgumentError {
    return path;
  } on FormatException {
    return path;
  }
}
