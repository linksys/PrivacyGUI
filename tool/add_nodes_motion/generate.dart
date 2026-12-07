/// Writes the add-nodes motion's Lottie files from the motion spec.
///
/// ```
/// fvm dart run tool/add_nodes_motion/generate.dart
/// ```
///
/// Run it after changing `add_nodes_motion_spec.dart`, and commit the files it
/// writes: `add_nodes_motion_assets_test.dart` fails while they differ from
/// what the spec builds.
library;

import 'dart:convert';
import 'dart:io';

import 'lottie_compositions.dart';

void main() {
  // The repository root, wherever the script is run from.
  final root = Platform.script.resolve('../../');
  const encoder = JsonEncoder.withIndent('  ');
  for (final MapEntry(key: path, value: composition)
      in buildAddNodesCompositions().entries) {
    final file = File.fromUri(root.resolve(path));
    file.parent.createSync(recursive: true);
    file.writeAsStringSync('${encoder.convert(composition)}\n');
    stdout.writeln('wrote $path');
  }
}
