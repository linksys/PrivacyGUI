import 'package:flutter_test/flutter_test.dart';

Map<String, int> identifierCounts(List<String> ids) => {
      for (final id in ids) id: find.bySemanticsIdentifier(id).evaluate().length
    };
