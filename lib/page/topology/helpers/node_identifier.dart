/// Pure helpers that build stable, data-derived E2E `identifier` values for
/// topology nodes (constitution Article XVI §16.3).
///
/// Node identifiers are consumed by the E2E suite via `byIdentifier()` against
/// the CanvasKit Semantics tree, so they MUST be stable across
/// quality% / renderer / view-mode / node order and independent of the human
/// label. Per-instance keys are derived from the node's MAC (never a row
/// index), reduced to the shortest suffix that stays unique within the graph.
library;

import 'package:privacy_gui/page/_shared/models/port_forwarding_rule_ui_model.dart'
    show ruleIdentifierKey;

/// Identifier for the master / gateway node. There is exactly one per topology,
/// so it carries no per-instance key.
const String kTopologyMasterIdentifier = 'topology-node-master';

/// Composes the slave / extender node identifier from a MAC suffix key.
String topologySlaveIdentifier(String macSuffix) =>
    'topology-node-slave-$macSuffix';

/// Composes the client node identifier from a MAC suffix key.
String topologyClientIdentifier(String macSuffix) =>
    'topology-node-client-$macSuffix';

/// The identifier of the menu button the living view draws on an item, from
/// the item's own [nodeIdentifier] (#2180).
String topologyNodeMenuIdentifier(String nodeIdentifier) =>
    '$nodeIdentifier-menu';

/// The key a node's own identifier carries — `master`, `slave-<suffix>` or
/// `client-<suffix>` — for a control elsewhere that stands for that node, such
/// as one of Live's search results (#2153): `dashboard-live-result-<key>`.
///
/// Taken from [nodeIdentifier], so it is as stable, and as unique within the
/// graph, as the node's own. A node with no identifier of this shape (the
/// external node, which no search lists) falls back to a slug of [nodeId].
String topologyNodeIdentifierKey(String? nodeIdentifier, String nodeId) {
  const prefix = 'topology-node-';
  if (nodeIdentifier != null && nodeIdentifier.startsWith(prefix)) {
    return nodeIdentifier.substring(prefix.length);
  }
  return ruleIdentifierKey(nodeId, null);
}

/// Identifier for the `Details` action inside the node-detail popup.
///
/// Carries no per-instance key: the popup renders in the graph view's
/// singleton detail panel, so only one instance is ever mounted. See the note
/// at the call site in `node_detail_popup.dart`.
const String kTopologyNodeDetailButtonIdentifier =
    'topology-node-detail-button';

/// The full-page topology's search field.
///
/// A spec types a device's name here and asserts the graph moved to it, so the
/// field needs a hook of its own (constitution Article XVI §16.2 — form inputs
/// are required). Singleton: one search field per page.
const String kTopologySearchFieldIdentifier = 'topology-search-field';

/// The button that empties [kTopologySearchFieldIdentifier].
///
/// Only mounted while the field has text, which is itself the thing a spec
/// checks — so it is located rather than derived from the field.
const String kTopologySearchClearIdentifier = 'topology-search-clear';

/// Normalizes a MAC / device id to uppercase hex with every separator removed.
///
/// `aa:bb:cc:dd:ee:ff` → `AABBCCDDEEFF`. Any non-hex character (`:`, `-`, `.`,
/// whitespace, …) is stripped, so callers may pass raw `deviceId` / `mac`
/// values without pre-cleaning them.
String normalizeMac(String raw) =>
    raw.toUpperCase().replaceAll(RegExp('[^0-9A-F]'), '');

/// Maps each input MAC / id to the shortest hex suffix that is unique within
/// the group, keeping the derived identifier short yet collision-free.
///
/// - Inputs are normalized via [normalizeMac] (separators stripped, uppercased).
/// - A single group-wide suffix length is used, starting at [minLength]
///   (default 4) and growing in steps of [step] (default 2, MAC-octet aligned)
///   until every suffix in the group is distinct. One shared length keeps the
///   result deterministic and independent of input order.
/// - Genuine duplicates (two inputs that normalize identically) cannot be
///   disambiguated; both fall back to the full normalized value.
///
/// The returned map is keyed by the ORIGINAL input string (exactly as passed),
/// so callers can look up by `slave.deviceId` / `client.mac` directly. Empty
/// and duplicate inputs are tolerated.
Map<String, String> shortestUniqueMacSuffixes(
  Iterable<String> macs, {
  int minLength = 4,
  int step = 2,
}) {
  final originals = macs.toList();
  if (originals.isEmpty) return const {};

  final normalized = {for (final m in originals) m: normalizeMac(m)};
  final maxLen =
      normalized.values.fold<int>(0, (a, s) => s.length > a ? s.length : a);

  String suffixOf(String s, int len) =>
      s.length <= len ? s : s.substring(s.length - len);

  // Grow a single group-wide length until all suffixes are distinct.
  for (var len = minLength; len < maxLen; len += step) {
    final suffixes = normalized.values.map((s) => suffixOf(s, len)).toList();
    if (suffixes.toSet().length == suffixes.length) {
      return {
        for (final entry in normalized.entries)
          entry.key: suffixOf(entry.value, len),
      };
    }
  }

  // Full normalized value: covers the capped length and genuine-duplicate case.
  return normalized;
}

/// The E2E hook of one node's row on the reset cleanup's page (#2117):
/// `node-reset-cleanup-row-` and the node's MAC, lower case, colons as
/// dashes. The whole MAC rather than a suffix: the page lists the nodes of
/// one plan, not a graph to shorten keys against.
String nodeResetCleanupRowIdentifier(String deviceId) =>
    'node-reset-cleanup-row-${deviceId.toLowerCase().replaceAll(':', '-')}';
