import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

/// Why the 1.x web engine would not write [identifier] to the DOM as
/// `flt-semantics-identifier` for what [tester] has pumped, or null when it
/// would (constitution 11.4). Semantics must be on.
String? identifierProblem(WidgetTester tester, String identifier) {
  final finder = find.bySemanticsIdentifier(identifier);
  final count = finder.evaluate().length;
  if (count == 0) return 'no node has it';
  if (count > 1) return '$count nodes have it';
  final data = tester.getSemantics(finder).getSemanticsData();
  if (data.identifier != identifier) {
    return 'it merges into a node whose identifier is ${data.identifier}';
  }
  if (_isTextField(data)) {
    return 'it is on a text field node, which the 3.27.2 web engine drops';
  }
  return null;
}

bool _isTextField(SemanticsData data) =>
    data.platformViewId == null &&
    data.headingLevel == 0 &&
    data.hasFlag(SemanticsFlag.isTextField);
