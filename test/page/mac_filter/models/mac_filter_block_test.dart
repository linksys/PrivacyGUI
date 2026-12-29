import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_block.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_data.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_mode.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_rules.dart';

/// Block and Unblock on Live (#2180): one verb whatever the mode, the list the
/// mode keeps picked by the app.
void main() {
  const phone = 'AA:BB:CC:DD:EE:01';
  const tablet = 'AA:BB:CC:DD:EE:02';

  MacFilterData filter(MacFilterMode mode, [List<String> macs = const []]) =>
      MacFilterData(mode: mode, macs: macs);

  final fullDeny = filter(MacFilterMode.deny, [
    for (var i = 0; i < MacFilterRules.maxAddresses; i++)
      'AA:BB:CC:00:00:${i.toRadixString(16).padLeft(2, '0').toUpperCase()}',
  ]);

  group('isMacFilterBlocked', () {
    test('off blocks no one', () {
      expect(
          isMacFilterBlocked(filter(MacFilterMode.disabled), phone), isFalse);
    });

    test('MAC Filtering blocks what it lists', () {
      final f = filter(MacFilterMode.deny, [phone]);
      expect(isMacFilterBlocked(f, phone), isTrue);
      expect(isMacFilterBlocked(f, tablet), isFalse);
    });

    test('Instant Privacy blocks what it does not list', () {
      final f = filter(MacFilterMode.allow, [phone]);
      expect(isMacFilterBlocked(f, phone), isFalse);
      expect(isMacFilterBlocked(f, tablet), isTrue);
    });

    test('a MAC matches in any case and spelling', () {
      final f = filter(MacFilterMode.deny, ['aa-bb-cc-dd-ee-01']);
      expect(isMacFilterBlocked(f, phone), isTrue);
    });
  });

  group('macFilterBlockOptionFor', () {
    MacFilterBlockOption optionFor(MacFilterData f,
            {String mac = phone,
            bool wireless = true,
            bool supported = true}) =>
        macFilterBlockOptionFor(
            mac: mac, wireless: wireless, filter: f, supported: supported);

    test('a Wi‑Fi device not blocked can be blocked, in every mode', () {
      for (final f in [
        filter(MacFilterMode.disabled),
        filter(MacFilterMode.deny, [tablet]),
        filter(MacFilterMode.allow, [phone]),
      ]) {
        expect(optionFor(f),
            const MacFilterBlockOption.can(MacFilterBlockAction.block),
            reason: '${f.mode}');
      }
    });

    test('a blocked one can be unblocked, in either mode that blocks', () {
      for (final f in [
        filter(MacFilterMode.deny, [phone]),
        filter(MacFilterMode.allow, [tablet]),
      ]) {
        expect(optionFor(f),
            const MacFilterBlockOption.can(MacFilterBlockAction.unblock),
            reason: '${f.mode}');
      }
    });

    test('a wired device has neither: the filter never blocks a wire', () {
      expect(optionFor(filter(MacFilterMode.disabled), wireless: false),
          const MacFilterBlockOption.not(MacFilterBlockUnavailable.wired));
    });

    test('without the feature there is nothing to offer', () {
      expect(
          optionFor(filter(MacFilterMode.disabled), supported: false),
          const MacFilterBlockOption.not(
              MacFilterBlockUnavailable.unsupported));
    });

    test('a full MAC Filtering list takes no other device', () {
      expect(optionFor(fullDeny),
          const MacFilterBlockOption.not(MacFilterBlockUnavailable.listFull));
    });

    test('a full allowed list lets no other device back in', () {
      final fullAllow = filter(MacFilterMode.allow, fullDeny.macs);
      expect(optionFor(fullAllow),
          const MacFilterBlockOption.not(MacFilterBlockUnavailable.listFull));
    });

    test(
        'a full list still lets one go: unblock in MAC Filtering, block in '
        'Instant Privacy', () {
      final listed = fullDeny.macs.first;
      expect(optionFor(fullDeny, mac: listed),
          const MacFilterBlockOption.can(MacFilterBlockAction.unblock));
      expect(optionFor(filter(MacFilterMode.allow, fullDeny.macs), mac: listed),
          const MacFilterBlockOption.can(MacFilterBlockAction.block));
    });
  });

  group('macFilterAfter', () {
    test('blocking with the filter off turns MAC Filtering on, with that one',
        () {
      expect(
          macFilterAfter(filter(MacFilterMode.disabled),
              MacFilterBlockAction.block, phone),
          filter(MacFilterMode.deny, [phone]));
    });

    test('blocking in MAC Filtering adds the device', () {
      expect(
          macFilterAfter(filter(MacFilterMode.deny, [tablet]),
              MacFilterBlockAction.block, phone),
          filter(MacFilterMode.deny, [tablet, phone]));
    });

    test('unblocking in MAC Filtering removes it, whatever its spelling', () {
      expect(
          macFilterAfter(
              filter(MacFilterMode.deny, [tablet, 'aa:bb:cc:dd:ee:01']),
              MacFilterBlockAction.unblock,
              phone),
          filter(MacFilterMode.deny, [tablet]));
    });

    test('unblocking the last turns MAC Filtering off: the list is the switch',
        () {
      expect(
          macFilterAfter(filter(MacFilterMode.deny, [phone]),
              MacFilterBlockAction.unblock, phone),
          filter(MacFilterMode.disabled));
    });

    test('blocking in Instant Privacy takes the device off the allowed list',
        () {
      expect(
          macFilterAfter(filter(MacFilterMode.allow, [phone, tablet]),
              MacFilterBlockAction.block, phone),
          filter(MacFilterMode.allow, [tablet]));
    });

    test('blocking the last allowed device leaves Instant Privacy on, empty',
        () {
      expect(
          macFilterAfter(filter(MacFilterMode.allow, [phone]),
              MacFilterBlockAction.block, phone),
          filter(MacFilterMode.allow));
    });

    test('unblocking in Instant Privacy allows the device again', () {
      expect(
          macFilterAfter(filter(MacFilterMode.allow, [tablet]),
              MacFilterBlockAction.unblock, phone),
          filter(MacFilterMode.allow, [tablet, phone]));
    });

    test('an action that changes nothing leaves the filter as it is', () {
      final listed = filter(MacFilterMode.deny, [phone]);
      expect(macFilterAfter(listed, MacFilterBlockAction.block, phone), listed);
      final off = filter(MacFilterMode.disabled);
      expect(macFilterAfter(off, MacFilterBlockAction.unblock, phone), off);
    });
  });

  group('macFilterBlockCutsOffEveryone', () {
    test('blocking the last allowed device cuts every Wi‑Fi device off', () {
      expect(
          macFilterBlockCutsOffEveryone(
              filter(MacFilterMode.allow, [phone]), phone),
          isTrue);
    });

    test('blocking one of several, or in MAC Filtering, does not', () {
      expect(
          macFilterBlockCutsOffEveryone(
              filter(MacFilterMode.allow, [phone, tablet]), phone),
          isFalse);
      expect(
          macFilterBlockCutsOffEveryone(
              filter(MacFilterMode.deny, [tablet]), phone),
          isFalse);
      expect(
          macFilterBlockCutsOffEveryone(filter(MacFilterMode.disabled), phone),
          isFalse);
    });
  });

  // The protection popup's Instant Privacy switch (#2180, decision 4): on, the
  // Wi‑Fi devices online now become the allowed list, as the page prefills
  // it, and a MAC Filtering list in force is replaced; off, from Instant
  // Privacy, the filter is off. Neither touches a filter it is not about.
  group('macFilterWithInstantPrivacy', () {
    const phone = 'AA:BB:CC:DD:EE:01';
    const tablet = 'AA:BB:CC:DD:EE:02';
    const laptop = 'AA:BB:CC:DD:EE:03';

    test('on, from off, allows the Wi‑Fi devices online now', () {
      expect(
          macFilterWithInstantPrivacy(
              const MacFilterData(mode: MacFilterMode.disabled, macs: []),
              on: true,
              onlineWifiMacs: const [phone, tablet]),
          const MacFilterData(
              mode: MacFilterMode.allow, macs: [phone, tablet]));
    });

    test('on replaces a MAC Filtering list in force', () {
      expect(
          macFilterWithInstantPrivacy(
              const MacFilterData(mode: MacFilterMode.deny, macs: [laptop]),
              on: true,
              onlineWifiMacs: const [phone]),
          const MacFilterData(mode: MacFilterMode.allow, macs: [phone]));
    });

    test('on, with Instant Privacy on already, keeps its list', () {
      const allowing = MacFilterData(mode: MacFilterMode.allow, macs: [laptop]);
      expect(
          macFilterWithInstantPrivacy(allowing,
              on: true, onlineWifiMacs: const [phone]),
          same(allowing));
    });

    test('a device online under two spellings is allowed once', () {
      expect(
          macFilterWithInstantPrivacy(
              const MacFilterData(mode: MacFilterMode.disabled, macs: []),
              on: true,
              onlineWifiMacs: const [phone, 'aa-bb-cc-dd-ee-01']).macs,
          [phone]);
    });

    test('off, from Instant Privacy, turns the filter off', () {
      expect(
          macFilterWithInstantPrivacy(
              const MacFilterData(mode: MacFilterMode.allow, macs: [phone]),
              on: false,
              onlineWifiMacs: const [phone]),
          const MacFilterData(mode: MacFilterMode.disabled, macs: []));
    });

    test('off leaves MAC Filtering, or the filter off, as it is', () {
      const denying = MacFilterData(mode: MacFilterMode.deny, macs: [laptop]);
      const off = MacFilterData(mode: MacFilterMode.disabled, macs: []);
      expect(
          macFilterWithInstantPrivacy(denying,
              on: false, onlineWifiMacs: const [phone]),
          same(denying));
      expect(
          macFilterWithInstantPrivacy(off,
              on: false, onlineWifiMacs: const [phone]),
          same(off));
    });
  });
}
