# Fallback font subsetting (offline CJK)

Build-time tool that generates the bundled **CJK subset fonts** used for
offline rendering. The app must work with **no network** (router firmware), so
every glyph the interface can show must ship in the product. Full Noto Sans CJK
is ~12.7 MB; subsetting to just the glyphs the interface uses brings the 5 CJK
fonts down to **~2.1 MB (84% smaller)** while keeping every language's glyph
shapes correct.

Architecture overview and rationale:
[raw/offline_font_bundle_size_options.md](../../../Documents/docs/raw/offline_font_bundle_size_options.md)
(Obsidian vault) — or ask; it documents the full A+ design.

## ⚠️ When you MUST re-run this

Re-run **`regenerate.sh`** after ANY change that can introduce a new CJK / kana /
hangul glyph into interface text:

- new or edited strings in `lib/l10n/app_{zh,zh_TW,ja,ko}.arb`
- a new language name in `lib/util/languages.dart`
- a hardcoded CJK literal in Dart source under `lib/`

**If you skip it, the subset silently misses the new glyph** → online it falls
back to the CDN (a network request), **offline it renders as tofu (□)**. This is
hard to spot because most text still looks fine.

`test/tools/cjk_subset_coverage_test.dart` catches a skipped run (#2115). The
script writes `subset_manifest.json` here — the charset it subset to and the
sha256 of each subset it deployed — and the test fails when a glyph used by
the CJK locales' ARB strings, or a CJK glyph in the Dart sources, is missing
from that charset, or when the subsets are not the files the manifest
describes. Commit the manifest with the five subsets.

> Only the **5 CJK subsets** are regenerated. The non-CJK fallbacks
> (`NotoSansThai`, `NotoSansArabic`, `NotoSans-Latin`, `Roboto` in
> `assets/fonts/fallback/`) are FULL fonts that never change — leave them.

## Usage

```bash
bash tools/font_subset/regenerate.sh
```

One idempotent command: sets up a venv with the pinned fonttools and brotli
(Python 3.9 or later), downloads the full Noto Sans CJK OTFs (first run only,
needs net), extracts the interface charset, subsets the 5 CJK fonts, deploys
them to `assets/fonts/fallback/`, and writes `subset_manifest.json`. Commit the
five subsets and the manifest together.

When two branches both regenerated the subsets, the woff2 files conflict on
merge. Take either side, re-run the script on the merged tree, and commit its
five subsets and manifest.

Then rebuild and verify no CDN requests appear for CJK text:

```bash
flutter build web --debug
# serve build/web, open a CJK locale, DevTools → Network → Font:
# should load only assets/fonts/fallback/*.woff2, zero fonts.gstatic.com
```

Optional visual check of glyph correctness:

```bash
.venv/bin/python tools/font_subset/make_test_page.py   # -> out/test_render.html
```

## Charset sources (extract_charset.py)

The interface charset is the union of:
1. every character of the translatable values in the CJK ARB files (skips `@` metadata; strips only a bare placeholder name such as `{count}`, so the text of a plural / select branch stays)
2. full CJK punctuation / fullwidth / compat blocks (U+3000–303F, U+FF00–FF60, U+FE30–FE4F)
3. language picker native names in `lib/util/languages.dart`
4. hardcoded CJK literals in Dart source under `lib/` (excludes generated l10n)

Missing any of these classes was a real cause of stray CDN requests — keep all four.

## Files

- `regenerate.sh` — the one command to run (download → extract → subset → deploy → manifest).
- `extract_charset.py` — builds `out/charset.txt` from the sources above.
- `subset_manifest.json` — written by `regenerate.sh`: the charset and the sha256 of each deployed subset. Committed with the subsets; `test/tools/cjk_subset_coverage_test.dart` reads it.
- `make_test_page.py` — renders sample strings per language to `out/test_render.html`.
- `.venv/`, `full_fonts/`, `out/` — reproducible intermediates, gitignored.

## Where the fonts are consumed

- Declared eager under `pubspec.yaml` `fonts:` as `packages/ui_kit_library/NotoSans*`
  (registered before first frame — this is what keeps CJK off the CDN).
- Locale→family mapping: `lib/localization/fallback_font_resolver.dart` (single
  source of truth), injected into ui_kit's `LocaleFallbackFont` at startup.
