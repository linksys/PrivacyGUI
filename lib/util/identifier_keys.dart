import 'dart:convert';

import 'package:crypto/crypto.dart';

// The keys that tell repeated controls apart in their identifiers
// (constitution 11.3). Each is a pure function of data an E2E test knows,
// never of a position or of translated text. They are here, and not in a
// page, because the pages of more than one feature key their controls with
// them.

/// [text] as an identifier key: in lower case, with each run of anything but
/// a letter or a digit turned into one hyphen, and none at either end. A text
/// with no Latin letter or digit, such as `家裡`, gives an empty key, so the
/// key of a name that a user types comes from [nameIdentifierKey] instead.
String identifierSlug(String text) => text
    .toLowerCase()
    .replaceAll(RegExp('[^a-z0-9]+'), '-')
    .replaceAll(RegExp(r'^-|-$'), '');

/// [mac] as an identifier key: its hex digits in lower case, `a483e70b1c2d`
/// for `A4:83:E7:0B:1C:2D`, whichever separators the router wrote.
String macIdentifierKey(String mac) =>
    mac.toLowerCase().replaceAll(RegExp('[^0-9a-f]'), '');

/// The key of a name that a user gives something, such as a Wi-Fi network or
/// a static route: an ASCII [name] through [identifierSlug], `my-wi-fi-5g`
/// for `My Wi-Fi 5G`. A name with a non-ASCII character, such as `陳家_WiFi`,
/// or one that [identifierSlug] leaves nothing of, is instead the first 8 hex
/// digits of the SHA-256 of its UTF-8 bytes, `04560a8b`: [identifierSlug]
/// keeps only the Latin letters and digits, which two such names can share,
/// and the hash is 8 characters long however long the name is. An E2E test
/// works it out with Node's
/// `crypto.createHash('sha256').update(name, 'utf8').digest('hex').slice(0, 8)`.
/// An empty name, as a guest network's is when the router reports none, is
/// `none`.
String nameIdentifierKey(String name) {
  if (name.isEmpty) return 'none';
  final slug = identifierSlug(name);
  final ascii = name.codeUnits.every((unit) => unit < 0x80);
  return ascii && slug.isNotEmpty
      ? slug
      : sha256.convert(utf8.encode(name)).toString().substring(0, 8);
}

/// The key of a node: its MAC through [macIdentifierKey], or, for a node that
/// the router reports no MAC for, its ID through [identifierSlug]. No node, as
/// for the devices whose node is not known, is `unknown`.
String nodeIdentifierKey(String nodeId, String nodeMac) {
  if (nodeId.isEmpty) return 'unknown';
  final mac = macIdentifierKey(nodeMac);
  return mac.isNotEmpty ? mac : identifierSlug(nodeId);
}

/// The key of a Wi-Fi band: [label] in lower case, without spaces, and with
/// each other run of characters that are not letters or digits made a hyphen.
/// WiFi Settings' `2.4GHz` and setup's `2.4 GHz` both give `2-4ghz`, and
/// `5GHz_2` and `5 GHz-2` both give `5ghz-2`.
String bandIdentifierKey(String label) => label
    .replaceAll(RegExp(r'\s'), '')
    .toLowerCase()
    .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
    .replaceAll(RegExp(r'^-+|-+$'), '');

/// The key of a protocol: its JNAP value (`TCP`, `UDP` or `Both`) in lower
/// case, never its translated title.
String protocolIdentifierKey(String protocol) => protocol.toLowerCase();
