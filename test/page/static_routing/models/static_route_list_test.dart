import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/static_routing/models/static_route_list.dart';

import '../../../mocks/test_data/scenes/static_routing_scene_data.dart';

void main() {
  group('StaticRouteList', () {
    // The page's dirty check compares two of these, so the NAT / Dynamic
    // routing choice has to take part in it (#1100).
    test('differs when only the NAT / Dynamic routing choice differs', () {
      final nat = StaticRouteList(routes: [route1], ripEnabled: false);
      final rip = StaticRouteList(routes: [route1], ripEnabled: true);

      expect(nat == rip, isFalse);
      expect(nat, StaticRouteList(routes: [route1], ripEnabled: false));
    });

    test('a router without the switch differs from one set to NAT', () {
      expect(
        StaticRouteList(routes: [route1]) ==
            StaticRouteList(routes: [route1], ripEnabled: false),
        isFalse,
      );
    });

    test('copyWith keeps what it is not given', () {
      final list = StaticRouteList(routes: [route1], ripEnabled: true);

      expect(list.copyWith(routes: [route2]),
          StaticRouteList(routes: [route2], ripEnabled: true));
      expect(list.copyWith(ripEnabled: false),
          StaticRouteList(routes: [route1], ripEnabled: false));
    });
  });
}
