import 'package:equatable/equatable.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_data.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_mode.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_rules.dart';

/// Block and Unblock: one verb for a Wi‑Fi device whatever the filter's mode
/// (#2180). The mode decides which list the verb edits:
///
/// - Disabled: Block turns MAC Filtering on with that device alone.
/// - Deny (MAC Filtering): Block adds the device, Unblock removes it, and the
///   last Unblock turns MAC Filtering off. Deny with an empty list blocks
///   nothing and would only show MAC Filtering as on, so the list is the
///   switch.
/// - Allow (Instant Privacy): Block takes the device off the allowed list,
///   Unblock puts it back.
///
/// For the user the result is the same either way: the device cannot join the
/// Wi‑Fi. Which feature is in force is the filter's mode, shown elsewhere.
enum MacFilterBlockAction { block, unblock }

/// The values a menu carries for Block and Unblock, and for the item that
/// says the list is full and does nothing (#2180).
abstract final class MacFilterMenuValue {
  static const block = 'mac-filter-block';
  static const unblock = 'mac-filter-unblock';
  static const listFull = 'mac-filter-list-full';
}

/// Why a device has neither Block nor Unblock.
enum MacFilterBlockUnavailable {
  /// The firmware has no MAC filter (`DeviceCapability.wifiMacFilter`).
  unsupported,

  /// A wired device: the filter only ever keeps Wi‑Fi stations off.
  wired,

  /// The list the action would add to already holds
  /// [MacFilterRules.maxAddresses].
  listFull,
}

/// What a device can have: one action, or none and why.
class MacFilterBlockOption extends Equatable {
  const MacFilterBlockOption.can(MacFilterBlockAction this.action)
      : unavailable = null;

  const MacFilterBlockOption.not(MacFilterBlockUnavailable this.unavailable)
      : action = null;

  final MacFilterBlockAction? action;
  final MacFilterBlockUnavailable? unavailable;

  @override
  List<Object?> get props => [action, unavailable];
}

/// Whether [filter] keeps the device with [mac] off the Wi‑Fi: listed while
/// MAC Filtering is on, or not listed while Instant Privacy is.
bool isMacFilterBlocked(MacFilterData filter, String mac) =>
    switch (filter.mode) {
      MacFilterMode.disabled => false,
      MacFilterMode.deny => _lists(filter.macs, mac),
      MacFilterMode.allow => !_lists(filter.macs, mac),
    };

/// What the device with [mac] can have against [filter].
///
/// [wireless] is whether it joins by Wi‑Fi; [supported], whether the firmware
/// has the filter at all. A full list still lets a device go (Unblock in MAC
/// Filtering, Block in Instant Privacy), and takes no other one in.
MacFilterBlockOption macFilterBlockOptionFor({
  required String mac,
  required bool wireless,
  required MacFilterData filter,
  required bool supported,
}) {
  if (!supported) {
    return const MacFilterBlockOption.not(
        MacFilterBlockUnavailable.unsupported);
  }
  if (!wireless) {
    return const MacFilterBlockOption.not(MacFilterBlockUnavailable.wired);
  }
  final action = isMacFilterBlocked(filter, mac)
      ? MacFilterBlockAction.unblock
      : MacFilterBlockAction.block;
  final adds = switch (filter.mode) {
    MacFilterMode.deny => action == MacFilterBlockAction.block,
    MacFilterMode.allow => action == MacFilterBlockAction.unblock,
    MacFilterMode.disabled => false,
  };
  if (adds && filter.macs.length >= MacFilterRules.maxAddresses) {
    return const MacFilterBlockOption.not(MacFilterBlockUnavailable.listFull);
  }
  return MacFilterBlockOption.can(action);
}

/// The filter once [action] is applied to the device with [mac].
///
/// An action that changes nothing — blocking a device already blocked,
/// unblocking one the filter lets on — returns [filter] as it is.
MacFilterData macFilterAfter(
  MacFilterData filter,
  MacFilterBlockAction action,
  String mac,
) {
  if (isMacFilterBlocked(filter, mac) ==
      (action == MacFilterBlockAction.block)) {
    return filter;
  }
  final without = [
    for (final listed in filter.macs)
      if (!_same(listed, mac)) listed,
  ];
  return switch ((filter.mode, action)) {
    (MacFilterMode.disabled, _) =>
      MacFilterData(mode: MacFilterMode.deny, macs: [mac]),
    (MacFilterMode.deny, MacFilterBlockAction.block) =>
      MacFilterData(mode: MacFilterMode.deny, macs: [...filter.macs, mac]),
    (MacFilterMode.deny, MacFilterBlockAction.unblock) => without.isEmpty
        ? const MacFilterData(mode: MacFilterMode.disabled, macs: [])
        : MacFilterData(mode: MacFilterMode.deny, macs: without),
    (MacFilterMode.allow, MacFilterBlockAction.block) =>
      MacFilterData(mode: MacFilterMode.allow, macs: without),
    (MacFilterMode.allow, MacFilterBlockAction.unblock) =>
      MacFilterData(mode: MacFilterMode.allow, macs: [...filter.macs, mac]),
  };
}

/// Whether blocking the device with [mac] leaves Instant Privacy allowing no
/// device at all, which keeps every Wi‑Fi device off: the case its
/// confirmation warns of.
bool macFilterBlockCutsOffEveryone(MacFilterData filter, String mac) =>
    filter.mode == MacFilterMode.allow &&
    macFilterAfter(filter, MacFilterBlockAction.block, mac).macs.isEmpty;

/// The filter once Instant Privacy's switch is set [on], from [filter] as the
/// router holds it (#2180, decision 4).
///
/// On: the Wi‑Fi devices online now, [onlineWifiMacs], become the allowed
/// list, as Instant Privacy's page prefills it, and a MAC Filtering list in
/// force is replaced. Instant Privacy on already keeps its own list.
///
/// Off, from Instant Privacy: the filter is off, with no list. Off leaves MAC
/// Filtering, or a filter already off, as it is: the switch is about Instant
/// Privacy only.
MacFilterData macFilterWithInstantPrivacy(
  MacFilterData filter, {
  required bool on,
  required List<String> onlineWifiMacs,
}) {
  if (on == (filter.mode == MacFilterMode.allow)) return filter;
  if (!on) return const MacFilterData(mode: MacFilterMode.disabled, macs: []);
  final allowed = <String>[];
  for (final mac in onlineWifiMacs) {
    if (!_lists(allowed, mac)) allowed.add(mac);
  }
  return MacFilterData(mode: MacFilterMode.allow, macs: allowed);
}

bool _lists(List<String> macs, String mac) =>
    macs.any((listed) => _same(listed, mac));

/// One MAC in two spellings: the list holds what the firmware returned, and a
/// device's MAC is the app's own spelling.
bool _same(String a, String b) =>
    (MacFilterRules.canonicalMac(a) ?? a.toUpperCase()) ==
    (MacFilterRules.canonicalMac(b) ?? b.toUpperCase());
