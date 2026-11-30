import 'package:privacy_gui/util/wifi_credential.dart';

/// One network the user can be handed a QR code for.
class WiFiQRBand {
  final String label;

  /// What the QR code, and the printed or downloaded copy of it, encodes.
  final WiFiCredential credential;

  const WiFiQRBand({required this.label, required this.credential});

  /// An open network has no password to show or copy.
  bool get hasPassword => credential.type != SecurityType.none;

  /// The key of this band's card in its identifiers (constitution 11.3): the
  /// label in lower case, without spaces, and with each other run of
  /// characters that are not letters or digits made a hyphen. WiFi Settings'
  /// `2.4GHz` and setup's `2.4 GHz` both give `2-4ghz`, and `5GHz_2` and
  /// `5 GHz-2` both give `5ghz-2`.
  String get identifierKey => label
      .replaceAll(RegExp(r'\s'), '')
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
}
