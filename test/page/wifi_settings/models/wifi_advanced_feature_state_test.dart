import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/usp/models/usp_row_id.dart';
import 'package:privacy_gui/framework/preservable.dart';
import 'package:privacy_gui/page/wifi_settings/models/wifi_advanced_feature_state.dart';
import 'package:privacy_gui/page/wifi_settings/models/wifi_advanced_settings.dart';
import 'package:privacy_gui/page/wifi_settings/models/wifi_advanced_status.dart';

void main() {
  group('WifiAdvancedFeatureState', () {
    test('initial() returns loading state with empty settings', () {
      final state = WifiAdvancedFeatureState.initial();

      expect(state.status.isLoading, isTrue);
      expect(state.status.isSaving, isFalse);
      expect(state.status.error, isNull);
      expect(state.settings.current.ieee80211hByRadio, isEmpty);
      expect(state.settings.original.ieee80211hByRadio, isEmpty);
      expect(state.isDirty, isFalse);
    });

    test('isDirty true when current differs from original', () {
      final state = WifiAdvancedFeatureState(
        settings: Preservable(
          original: WifiAdvancedSettings(
            ieee80211hByRadio: {uspRowId('Device.WiFi.Radio.1.'): false},
          ),
          current: WifiAdvancedSettings(
            ieee80211hByRadio: {uspRowId('Device.WiFi.Radio.1.'): true},
          ),
        ),
        status: const WifiAdvancedStatus(),
      );

      expect(state.isDirty, isTrue);
    });

    test('isDirty false when current equals original', () {
      final state = WifiAdvancedFeatureState(
        settings: Preservable(
          original: WifiAdvancedSettings(
            ieee80211hByRadio: {uspRowId('Device.WiFi.Radio.1.'): true},
          ),
          current: WifiAdvancedSettings(
            ieee80211hByRadio: {uspRowId('Device.WiFi.Radio.1.'): true},
          ),
        ),
        status: const WifiAdvancedStatus(),
      );

      expect(state.isDirty, isFalse);
    });

    test('copyWith creates new instance with replaced fields', () {
      final state = WifiAdvancedFeatureState.initial();
      final newStatus = const WifiAdvancedStatus(isSaving: true);

      final updated = state.copyWith(status: newStatus);

      expect(updated.status.isSaving, isTrue);
      expect(updated.settings, state.settings);
    });
  });

  group('WifiAdvancedSettings', () {
    test('isDfsEnabled true when all radios enabled', () {
      final settings = WifiAdvancedSettings(
        ieee80211hByRadio: {
          uspRowId('Device.WiFi.Radio.1.'): true,
          uspRowId('Device.WiFi.Radio.2.'): true,
        },
      );

      expect(settings.isDfsEnabled, isTrue);
    });

    test('isDfsEnabled false when any radio disabled', () {
      final settings = WifiAdvancedSettings(
        ieee80211hByRadio: {
          uspRowId('Device.WiFi.Radio.1.'): true,
          uspRowId('Device.WiFi.Radio.2.'): false,
        },
      );

      expect(settings.isDfsEnabled, isFalse);
    });

    test('isDfsEnabled false when empty', () {
      const settings = WifiAdvancedSettings.empty();
      expect(settings.isDfsEnabled, isFalse);
    });

    test('copyWith replaces ieee80211hByRadio', () {
      final settings = WifiAdvancedSettings(
        ieee80211hByRadio: {uspRowId('Device.WiFi.Radio.1.'): false},
      );
      final updated = settings.copyWith(
        ieee80211hByRadio: {uspRowId('Device.WiFi.Radio.1.'): true},
      );

      expect(
          updated.ieee80211hByRadio[uspRowId('Device.WiFi.Radio.1.')], isTrue);
    });

    test('Equatable: same values are equal', () {
      final a = WifiAdvancedSettings(
        ieee80211hByRadio: {uspRowId('Device.WiFi.Radio.1.'): true},
      );
      final b = WifiAdvancedSettings(
        ieee80211hByRadio: {uspRowId('Device.WiFi.Radio.1.'): true},
      );

      expect(a, equals(b));
    });

    test('Equatable: different values are not equal', () {
      final a = WifiAdvancedSettings(
        ieee80211hByRadio: {uspRowId('Device.WiFi.Radio.1.'): true},
      );
      final b = WifiAdvancedSettings(
        ieee80211hByRadio: {uspRowId('Device.WiFi.Radio.1.'): false},
      );

      expect(a, isNot(equals(b)));
    });

    test('steering defaults to off and is part of equality (#1661)', () {
      const off = WifiAdvancedSettings(ieee80211hByRadio: {});
      expect(off.clientSteering, isFalse);
      expect(off.nodeSteering, isFalse);

      // A steering change alone has to make the tab dirty, so the two switches
      // are compared like the DFS map is.
      expect(off.copyWith(clientSteering: true), isNot(equals(off)));
      expect(off.copyWith(nodeSteering: true), isNot(equals(off)));
      expect(
        off.copyWith(clientSteering: true).copyWith(clientSteering: false),
        equals(off),
      );
    });
    test('MLO is absent unless read, and part of equality (#1692)', () {
      const none = WifiAdvancedSettings(ieee80211hByRadio: {});
      expect(none.mloEnabled, isNull,
          reason: 'a router without MLO has no MLO value, not an OFF one');
      expect(none.copyWith(mloEnabled: false), isNot(equals(none)));
      expect(
        none.copyWith(mloEnabled: true),
        isNot(equals(none.copyWith(mloEnabled: false))),
      );
    });
  });

  group('WifiAdvancedFeatureState.restartsWifi (#1692)', () {
    WifiAdvancedFeatureState edited(
        WifiAdvancedSettings Function(WifiAdvancedSettings) edit) {
      final saved = WifiAdvancedSettings(
        ieee80211hByRadio: {uspRowId('Device.WiFi.Radio.2.'): false},
        mloEnabled: false,
      );
      return WifiAdvancedFeatureState(
        settings: Preservable(original: saved, current: edit(saved)),
        status: const WifiAdvancedStatus(),
      );
    }

    test('an MLO change restarts Wi-Fi', () {
      expect(edited((s) => s.copyWith(mloEnabled: true)).restartsWifi, isTrue);
    });

    test('a DFS change restarts Wi-Fi', () {
      expect(
        edited((s) => s.copyWith(
                ieee80211hByRadio: {uspRowId('Device.WiFi.Radio.2.'): true}))
            .restartsWifi,
        isTrue,
      );
    });

    test('a steering change alone does not', () {
      expect(
        edited((s) => s.copyWith(clientSteering: true, nodeSteering: true))
            .restartsWifi,
        isFalse,
      );
    });
  });
}
