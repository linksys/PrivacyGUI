import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

/// The bundled CJK subset fonts cover every CJK glyph the interface uses
/// (#2115).
///
/// Offline, which is how the app runs from the router, a glyph missing from
/// `assets/fonts/fallback/NotoSansCJK*.subset.woff2` renders as an empty box.
/// Online it loads from the font CDN instead, so the gap does not show on a
/// dev or QA setup — the #2022 light guide shipped 26 such glyphs that way.
///
/// The subsets are built by `tools/font_subset/regenerate.sh`, a manual step.
/// A woff2 file cannot be read here (its tables are brotli-compressed), so the
/// script writes `tools/font_subset/subset_manifest.json` with the charset it
/// subset to and the sha256 of each file it deployed. This test holds:
///  1. the fonts to the manifest — they are the ones that run wrote;
///  2. the manifest to the interface — every glyph the CJK locales' ARB
///     strings use, and every CJK glyph in the Dart sources, is in its
///     charset, collected as `extract_charset.py` collects them.
///
/// So a change that adds such a glyph without re-running the script fails
/// here.
void main() {
  final root = Directory.current.path;
  const manifestPath = 'tools/font_subset/subset_manifest.json';
  const subsets = [
    'NotoSansCJKsc.subset.woff2',
    'NotoSansCJKtc.subset.woff2',
    'NotoSansCJKhk.subset.woff2',
    'NotoSansCJKjp.subset.woff2',
    'NotoSansCJKkr.subset.woff2',
  ];
  const fix = 'run `bash tools/font_subset/regenerate.sh` and commit the five '
      'subsets with $manifestPath';

  Map<String, dynamic> manifest() =>
      jsonDecode(File('$root/$manifestPath').readAsStringSync())
          as Map<String, dynamic>;

  test('the subsets are the ones regenerate.sh wrote', () {
    final recorded = manifest()['sha256'] as Map<String, dynamic>;
    final actual = {
      for (final name in subsets)
        name: sha256
            .convert(
                File('$root/assets/fonts/fallback/$name').readAsBytesSync())
            .toString(),
    };

    expect(actual, recorded, reason: fix);
  });

  test('every glyph the interface uses is in the subsets', () {
    final charset = (manifest()['charset'] as String).runes.toSet();

    // As extract_charset.py: every character of a CJK locale's ARB values,
    // once a bare `{name}` placeholder is taken out (a plural / select
    // branch's text stays), and the kana / CJK / hangul in Dart sources
    // outside the generated l10n. Every character, not only kana / CJK /
    // hangul: half-width kana, compatibility jamo or a symbol missing from
    // the subsets draws blank offline too.
    final placeholder = RegExp(r'\{[A-Za-z_][A-Za-z0-9_]*\}');
    bool isScannedInDart(int c) =>
        (c >= 0x3040 && c <= 0x30FF) ||
        (c >= 0x4E00 && c <= 0x9FFF) ||
        (c >= 0xAC00 && c <= 0xD7AF);

    final used = <int, String>{};
    for (final locale in ['zh', 'zh_TW', 'ja', 'ko']) {
      final arb =
          jsonDecode(File('$root/lib/l10n/app_$locale.arb').readAsStringSync())
              as Map<String, dynamic>;
      arb.forEach((key, value) {
        if (key.startsWith('@') || value is! String) return;
        for (final c in value.replaceAll(placeholder, '').runes) {
          used.putIfAbsent(c, () => 'app_$locale.arb "$key"');
        }
      });
    }
    for (final file in Directory('$root/lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .where((f) => !f.path.contains('/l10n/gen/'))) {
      final text = utf8.decode(file.readAsBytesSync(), allowMalformed: true);
      for (final c in text.runes.where(isScannedInDart)) {
        used.putIfAbsent(c, () => file.path.substring(root.length + 1));
      }
    }

    final missing = {
      for (final e in used.entries)
        if (!charset.contains(e.key)) String.fromCharCode(e.key): e.value,
    };
    expect(missing, isEmpty, reason: fix);
  });
}
