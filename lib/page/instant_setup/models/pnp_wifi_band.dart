import 'package:equatable/equatable.dart';
import 'package:privacy_gui/core/data/row_id.dart';

/// One band of a split-SSID network in the PnP wizard.
///
/// Each band (2.4GHz, 5GHz, 6GHz) can have its own SSID/password. Used when
/// the router ships with split SSIDs per band (e.g. Du ISP routers).
///
/// No "original" values of its own since #1511 P4: the band sits inside a
/// step's draft, and the draft's `Preservable` holds the band as the router
/// had it — matched by [ssidRowId].
class PnpWifiBand extends Equatable {
  /// Human-readable band name (e.g. "2.4 GHz", "5 GHz", "6 GHz").
  final String bandName;

  /// Operating frequency (e.g. "2.4GHz", "5GHz", "6GHz") for display/sorting.
  final String frequency;

  /// SSID (editable).
  final String ssid;

  /// Password (editable).
  final String password;

  /// Which SSID this band is: how a step names the band, and what the save
  /// hands back to the service.
  final RowId ssidRowId;

  /// The AccessPoint serving the SSID, or null when the router has none for
  /// it — then the band's password and switch are not written to one.
  final RowId? accessPointRowId;

  const PnpWifiBand({
    required this.bandName,
    required this.frequency,
    required this.ssid,
    required this.password,
    required this.ssidRowId,
    this.accessPointRowId,
  });

  PnpWifiBand copyWith({
    String? ssid,
    String? password,
  }) {
    return PnpWifiBand(
      bandName: bandName,
      frequency: frequency,
      ssid: ssid ?? this.ssid,
      password: password ?? this.password,
      ssidRowId: ssidRowId,
      accessPointRowId: accessPointRowId,
    );
  }

  @override
  List<Object?> get props => [
        bandName,
        frequency,
        ssid,
        password,
        ssidRowId,
        accessPointRowId,
      ];
}

/// [band] as [original] holds it — the same SSID row before the edits — or
/// [band] itself when [original] has no such row.
///
/// Bands are never added or removed by an edit, so the fallback only answers
/// a caller that pairs the wrong lists, and then answers "unchanged".
PnpWifiBand bandAsRead(List<PnpWifiBand> original, PnpWifiBand band) =>
    original.firstWhere(
      (b) => b.ssidRowId == band.ssidRowId,
      orElse: () => band,
    );

/// The stable key of [band] in an E2E identifier (constitution Article XVI
/// §16.3): its frequency, slugged — `2.4GHz` → `2-4ghz` — or, with no
/// frequency, the SSID row's short key (its instance number), or `unnamed`. Derived from the
/// band's data, never from its position in the list. `all` for a unified
/// network, which has one set of fields for every band.
String pnpBandIdentifierKey(PnpWifiBand? band) {
  if (band == null) return 'all';
  final slug = band.frequency
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  if (slug.isNotEmpty) return slug;
  return band.ssidRowId.shortKey ?? 'unnamed';
}
