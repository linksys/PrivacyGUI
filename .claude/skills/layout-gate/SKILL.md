---
name: layout-gate
description: Operate and maintain the `layout-gate`-tagged PR gate — 50 suites, five of which are overflow sweeps (dashboard cards, popup form, forced form, page chrome, whole pages) declaring 18,123 cells. Run a sweep, read its failure, photograph the broken cell with `shoot`, edit the known_overflows.json allowlist under the ratchet rules, onboard newly added/removed dashboard cards, and add a new probe for a surface no suite renders yet. Use when a layout-gate test fails, when adding/removing a card, a page or a locale, when reading/generating an overflow report, or when a newly found overflow needs a probe of its own. Trigger keywords (English) - overflow test, overflow gate, layout gate, RenderFlex, dashboard card test, page surface overflow, known_overflows, allowlist, whitelist, overflow report, overflow baseline, shoot, new dashboard card, data profile, dead exemption, new overflow probe, page chrome overflow, top bar overflow, header overflow. Trigger keywords (Chinese) - 跑版測試, 溢出測試, overflow 測試, dashboard card 測試, 頁面溢出, 白名單, 新增語系, 新增卡片, 刪除卡片, 溢出報告, 生成報告, 看圖, 掃描 dashboard, 資料情境, 新增探測, 頁面外框溢出.
---

# Layout Gate — Operate & Maintain

> **Renamed from `dashboard-overflow-gate`, 2026-08-25.** The gate has covered
> page chrome since #1314/#1328 and whole pages since #1349, so a `dashboard-`
> prefix named three of the five sweeps and none of the other 41 suites. The name
> now matches the two things that already exist in the code: the tag that makes a
> suite PR-blocking, and the engine directory
> [test/layout_gate/](../../../test/layout_gate/). Closes architecture doc §10
> open question 3.

## Where this fits

Four documents, four jobs. Land in the wrong one and you read 2,000 lines to find
a command.

| If you want to | Read |
|---|---|
| **just run the gate**, read a failure, see a picture of what broke | [doc/testing/overflow_gate_usage.md](../../../doc/testing/overflow_gate_usage.md) — the operator's guide, and the shortest path if this is your first failure |
| **operate and extend** it — triage, allowlist, new card, new page, new probe | **this file** |
| know **why** it is shaped this way — the golden-CI gap, guard vs scout, the cost model | [doc/testing/overflow_gate_architecture.md](../../../doc/testing/overflow_gate_architecture.md) |
| know what the **coverage register** is for and why no test reads it | [doc/testing/overflow_baselines.md](../../../doc/testing/overflow_baselines.md) |

## Purpose

The gate is a PR-blocking set of widget tests that catches layout overflows the
golden pipeline structurally misses (default-tab-only, fixed width,
not-every-card — the path the #1145 Network Health legend overflow slipped
through).

**The gate is not one test.** It is a family of independent suites that share
two things and nothing else: the tag `layout-gate` (which is what makes them
PR-blocking) and the measurement spine in
[test/layout_gate/](../../../test/layout_gate/), still imported through
[test/util/overflow_probe.dart](../../../test/util/overflow_probe.dart), which is
a re-export of it since #1340. **50 suites carry `layout-gate` today** (49 counted 2026-08-27, plus #1488's `stats_legend_rows_test.dart` — #1380 added twenty-one pages and no suite, because a page is a data entry; the forty-ninth arrived the same day with the `dev-2.7.0` merge, #1367's `usp_stats_panel_test.dart`, written against the retired `dashboard-card` tag and enrolled by renaming it — the fourth file to arrive that way), and most
of them are not overflow sweeps at all — they are density, readability, form and
gesture, layout-block, probe self-test, ratchet-oracle, render-parity, and the two
registers that measure no cell at all (the #1382 page roster and the #1371
page-sweep register). `layout-gate` (#1336) is the name of what
`dart_test.yaml` had been documenting all along: a PR-blocking defensive layout
gate.

**Five of the 49 additionally carry `overflow`**, the pre-commit selector — **six since #1433** added the unsaved-changes prompt's sweep and **seven since #2022** added the add-nodes light guide's (the last two rows of the table below); the rest of this section is about the five, and its counts are theirs.
`flutter test --tags overflow` runs these and nothing else — five files, five
sweeps, because **#1371 kept every page cell in one file** (architecture doc
§11.10; the four-shard arm was built, measured and rolled back). **At 43 pages that
measurement reversed on the laptop and #1380 briefly decided four — then measured the
gate on the 4-vCPU PR runner, where it reverses back** (§11.12): two test lanes there
instead of five, both ~90% busy, so a split buys ~50s and costs ~87s. The page file is
95% of the gate's wall clock on ten cores; on the runner it spans 411s of a 508s step
and is the *only* suite still running for just the last 53s, which is the whole of the
idleness a split could reclaim — and the runner is the machine that pays. (455s and
53s are read off a step where both lanes were busy, so the 53s is a ceiling on the
gain, not a prediction.) So it is five files, and `kPageSweepSuiteCount`
reads 1 because 1 is the answer:

| Sweep | What it pumps |
|---|---|
| `test/page/dashboard/cards/dashboard_card_overflow_test.dart` | every card × narrowest grid width per span × tab × 26 locales (#1183), declared through `runOverflowSweep` since #1343 |
| `test/page/dashboard/cards/dashboard_card_popup_overflow_test.dart` | the same cards pinned into the popup form (#1239), declared through `runOverflowSweep` since #1345 |
| `test/page/dashboard/cards/dashboard_card_forced_form_overflow_test.dart` | the boxes a #1299 user pick produces, which no drag could, declared through `runOverflowSweep` since #1344 |
| `test/page/shell/page_chrome_overflow_test.dart` | the top bar and dashboard header at screen width × locale (#1314/#1328), declared through `runOverflowSweep` since #1342 |
| `test/page/_shared/page_surface_overflow_test.dart` | **forty-four whole pages, declared as sixty-two cases** — every page view under `lib/page/` except the two that are unreachable, so this axis is **done**: `dhcp` and `wifi_settings` (#1349's pilot), `device_list`, `device_detail`, `topology`, `node_detail`, `port_forwarding` (#1377's wave 1), the nine reachable `instant_setup` pages `pnp_entry`, `pnp_no_internet`, `pnp_isp_settings`, `pnp_pppoe`, `pnp_static_ip`, `pnp_unplug_modem`, `pnp_modem_lights_off`, `pnp_waiting_modem`, `pnp_setup` (#1378's wave 2), the six entry surfaces `home`, `login_local`, `local_router_recovery`, `local_reset_router_password`, `menu`, `auto_parent_first_login` (#1379's wave 3; `auto_parent_first_login` deleted by #1511 P0), and #1380's wave 4, the remaining twenty-one — `admin`, `advanced_settings`, `apps`, `dmz`, `firewall`, `firmware_update`, `instant_privacy`, `instant_safety`, `internet_settings`, `ipv6_port_service`, `local_network`, `remote_assistance`, `router_assistant`, `sliver_dashboard`, `usp_dashboard`, `static_routing`, `statistics`, `support`, `system_log`, `test_console` (deleted with the console in #1836), `unified_diagnostics` — at **9** screen widths × 26 locales each, **14,274** cells (11,934 until #1602 added the two `WizardWifiReady` branches of `pnp_setup` and eight screens of `unified_diagnostics`, 11,232 until #1549 split the firmware page and #1554 added fixture-state cases for `pnp_setup` and `firmware_update`; 8 widths and 3,120 until #1372 added 1080; architecture doc §11.9 for why that width and why nothing was cut). **#1489 is why cells and pages are now two counts**: three pages are swept once per tab — `statistics` as three cases, `port_forwarding` as three and `wifi_settings` as two, eight cases over three page view files. Each sibling case constructs its tab by passing `initialTab:` to the same view, never by tapping. The case docs had claimed a tap per cell was unavoidable on `wifi_settings` and `port_forwarding`, and that was wrong in a way worth remembering: the blocker was that neither view took a tab argument, four lines each, not that the gate could not reach a tab. Both now take one, wired from `?tab=N`, so it is a deep-link capability and not a test hook. The statistics tabs laid out eight of that page's twenty sections for the first time and revealed 35 red cells in four of them, fixed in `lib/` under #1488 first (architecture doc §11.13); the other three tabs swept 702 cells at zero incidents, so this half is a coverage claim and not a fix. What every sibling case needs is a `requires` entry that only *its* tab renders, because `TabBarView` builds only the selected page — so a case that silently fell back to tab 0 must be unable to find its premise. `initialTab` is an `int` behind a `clamp`, which makes every wrong value a legal one; the premise is the only thing that notices. Do not "simplify" the per-tab cases onto one shared `requires`; `page_surface_family_test.dart` pins that each of them requires at least one type no sibling requires, and will fail. They entered in waves and one at a time inside a wave, because a page cell costs **55.0ms** in the finished file against a card's 8.8ms — it read 21.9ms while the file was half this size, which is #1380's cost finding (architecture doc §11, §11.7, §11.12). `pnp_setup` is the one that shows what "one at a time" buys: it failed 208 of 208 cells on an `AppStepper` defect that was ui_kit's, so it waited a day for v2.40.2 (`linksys/privacyGUI-UI-kit#70`) instead of entering on an allowlist. Wave 3 shows what a *premise* buys: five of its six pages have no reachable loading state at all, so the blanket `forbids: [AppLoader]` is inert on them and `requires` carries the whole guard (architecture doc §11.11) — and the sixth, `auto_parent_first_login`, was the family's one loader-is-content exemption, declared as the pinned set `kPagesWhoseLoaderIsContent` — which gained a second entry in #1554 §4, `pnp_setup_firmware`, on the same argument rather than a new one: both screens are a router being flashed with the user told not to unplug it, so the progress bar is the subject and not a stand-in. #1511 P0 then deleted `auto_parent_first_login` as dead code, so the set's members are now `pnp_setup_firmware` and #1602's `unified_diagnostics_manual_tools`. Wave 4 shows what the *ordering* costs: a remainder cannot pick the clean pages, so it needed **fourteen** overflow coordinates fixed — sixteen edits in 13 files — where the three chosen waves needed one between them (§11.12). `test/fixtures/page_roster.tsv` is the register, and it now reads **46 of 46 accounted for** — 44 swept plus `pnp_complete_view` and `speed_test_view`, both unreachable. It keys on the page view *file*, so it stays at 46 rows — 44 swept plus those two — however many cases a page has; the per-tab ms/cell figures live in its `# tabs` block and the one non-tab second case's in `# second-state` |
| `test/components/shortcuts/unsaved_before_opening_alert_overflow_test.dart` | the prompt one editable page raises before it opens another (#1433) — Go back / Discard changes / Save in an `AppDialog` `OverflowBar` — at 320 and 1280px × 26 locales, **52** cells, with `isTextClipped` + `hasSplitToken` on the title, message and all three labels in every cell. The sixth sweep and the first that is neither a card, page chrome nor a page; its family is `test/layout_gate/families/unsaved_prompt_family.dart`. Not in `tool/overflow_baseline.sh`'s five, so `capture`/`check` do not cover it |
| `test/page/add_nodes/views/components/add_nodes_light_guide_dialog_overflow_test.dart` | the add-nodes light guide (#2022) — the real add-nodes intro with its "My light is a different color" link, then the guide opened by tapping it — at 320 and 1280px × 26 locales, **52** cells, with `isTextClipped` + `hasSplitToken` (`expectTextsReadable`, shared with the row above) on the link, the title, every light's label and description, the two reset steps and Close. The seventh sweep; its family is `test/layout_gate/families/add_nodes_light_guide_family.dart`. It found the link's `AppButton.text` label cut off at 320px in six locales, which is why the link is an `AppStyledText` link. Not in `tool/overflow_baseline.sh`'s five |

It is complete, not quick — and since #1380 "not quick" means **ten minutes, not three**.
`@Tags` is read by loading a suite, so the tag compiles every test file in the repo
(330 today; 328 at #1371) to skip all but five: measured 2026-08-27,
those same **774** tests take **9m23s under the tag and 8m17s when the five files are
named** (`flutter test`'s own clock; the shell sees 9m40s and 8m22s, the difference
being package resolution and build). Identical selection either way, so name the files for a tight inner loop
and use the tag when a sixth sweep must not be silently missed — the fifth arrived on
the day this line last said "fifth". **774 — 724 before #1489, 725 before the `dev-2.7.0` merge, 499 before #1380, 439 before #1379, 429 before `pnp_setup`, 414 before #1372, 342 after #1377, 296 before it, 277 before
#1349, 590 after #1343, 2,412 before that**: all five sweeps aggregate their locales inside one
test per coordinate, so 806 of those tests declare 16,017 cells (card 102, popup 80,
chrome 57, forced-form 37, page 610) and the other **23** are readability guards — #1349's
one group, #1377's one, and wave 4's eleven — which pump **845** trees between them and
name no cell. **18 was three short**, found by #1602: the page file measures **551** tests
against 530 cell tests, and this line had been carrying the arithmetic rather than a count. The cells are what the gate
measures; the test count is only how they are named. That merge is the only step in the
ladder above that **subtracted**: #1367 gave the KPI stats panel a per-card resolution and
the `skeleton|variant=stats` forced-form coordinate stopped existing, so 78 cells became 77
and 38 tests became 37. The clocks are the pre-merge ones and are kept — one cell of 13,677
is three orders of magnitude below the ±7% these runs drift by. **#1489 then added the only
cells this ladder has ever gained without gaining a page**: five sibling-tab cases over three
pages already swept, +50 tests and +1,170 cells. Two more single-case additions followed, and the ladder only adds up with both: #1549 split one firmware page in two (+10 tests, +234 cells — the one addition here that *did* add a page) and #1554 added two *fixture states* of pages already swept (+20, +468). **#1602 added ten** (+100, +2,340) — two fixture states of `pnp_setup` and eight screens of `unified_diagnostics`, the first additions found by joining the gate's case list against a golden suite's `states:` keys rather than by a nightly failure. **#1636 added one more tab case** (+10, +234) — MAC Filtering, the Wi-Fi page's third tab. So `page` reads 620 tests over 14,508 cells
and the page sweep's group count (48) stops equalling its page count (43). Same reason the
clocks are kept here too — 6.9% on a clock that drifts by 90%.

**Where the ten minutes goes, because it changes what you should run.** The page sweep
alone is **9m13s / 9m18s** of it; hold that one file aside and `--tags layout-gate` drops
to **2m17s** and `./run_tests.sh` to **3m09s**. So the four card/chrome sweeps and the
other 5,615 tests in the PR gate are effectively free — they finish while the page file is
still running. Never run any of these four arms to check one page: run the one file, or
one page inside it with `--plain-name` (§3 of the usage doc). A page is ~1/43rd of that
9m13s, and the file's own three consecutive readings were 8m54s / 9m18s / 10m15s, ±7%.

**±7% is the drift on one box in one state, and the merge-day run is the counter-example.**
Confirming the post-merge counts (`--tags layout-gate` **2,061** green, `./run_tests.sh`
**6,063** green) took 18m01s and 16m02s — about double every figure in this section, on
672s and 702s of user CPU against 553s and 580s, with ~520s of *system* time in each. Half a
run inside the kernel is a box under memory and IO pressure, not a slower gate, and it flips
the wall-clock ordering so the gate reads longer than the suite containing it. If a reading
here disagrees with yours by 2×, check user CPU before you look for a regression.

`overflow` means "pumps cells and asserts zero overflow" — not "everything a
verdict depends on", which would slide the tag back over the whole family. So
the probe self-tests
([overflow_probe_test.dart](../../../test/util/overflow_probe_test.dart),
[overflow_baseline_test.dart](../../../test/util/overflow_baseline_test.dart))
and the six framework oracles
([ratchet_test.dart](../../../test/layout_gate/ratchet_test.dart), #1341;
[sweep_test.dart](../../../test/layout_gate/sweep_test.dart), #1342;
[families/dashboard_card_gate_test.dart](../../../test/layout_gate/families/dashboard_card_gate_test.dart), #1343;
[families/page_surface_family_test.dart](../../../test/layout_gate/families/page_surface_family_test.dart), #1349;
[page_roster_test.dart](../../../test/layout_gate/page_roster_test.dart), #1382;
[page_sweep_suites_test.dart](../../../test/layout_gate/page_sweep_suites_test.dart), #1371)
carry `layout-gate` only, deliberately, even though every sweep's verdict rests
on them. The split is checkable by arithmetic: `--tags overflow` measures exactly
what naming the five sweep files measures (**774** both ways, confirmed
2026-08-27), so nothing has quietly joined the pre-commit selector.

**What that costs, said once:** the two registers are the guards against a page
that stops being swept, and they are outside the pre-commit selector. So deleting
a `runOverflowSweep(family: PageSurfaceFamily(...))` call makes
`--tags overflow` **greener** — fewer cells, still zero overflows — and only
`--tags overflow` is what a pre-commit hook runs. The red arrives on the PR gate,
from `page_sweep_suites_test.dart`. Do not "fix" that by tagging the registers
`overflow`: they pump no cell, and the tag means "pumps cells and asserts zero
overflow" (architecture doc §11.10).

Two members are worth naming:

- **The #1183 card sweep** — `dashboard_card_overflow_test.dart`. Sweeps **every
  card × its narrowest grid width × every tab × all 26 shipped locales** and
  fails if any RenderFlex overflows beyond a baseline **allowlist** ("ratchet").
  **Data** is a fourth dimension, but an opt-in one: cards listed in
  `kCardDataProfileSweeps` are additionally swept against a second router shape —
  every other card's "clean" verdict is a verdict about the one default fixture.
  Everything below headed *card* describes this member only.
- **The #1314/#1328 page-chrome sweep** — `page_chrome_overflow_test.dart`.
  Sweeps **screen width × 26 locales** over the top bar and the dashboard header
  (× 3 action modes for the header). It exists because the card sweep is blind to
  page chrome *by construction*: it pumps one card at a computed card width and
  never renders a page at a screen width, so no page-level `Row` is in its view.
  **Since #1342 it is declared, not written**: two `runOverflowSweep(...)` calls
  against `ChromeTopBarFamily` / `ChromeHeaderFamily`
  ([test/layout_gate/families/page_chrome_family.dart](../../../test/layout_gate/families/page_chrome_family.dart)),
  so it now shares the whole measurement spine rather than just the probe — while
  still sharing no geometry, no report and no allowlist. What is left in the suite
  file is the seven readability tests, whose oracle is not "did a `RenderFlex`
  overflow".

This skill is for **operating and maintaining** that family: running a sweep,
reading its report, editing the allowlist correctly, keeping the card sweep
exhaustive when cards change — and adding a new probe for a surface that is not
a card (see [Adding a New Probe](#adding-a-new-probe-a-surface-that-is-not-a-card)).
What it is *not* for is rewriting the shared probe or the frozen grid formulas.

## When to Use

- A `layout-gate`-tagged test fails (locally or in CI / PR gate) and you must
  decide: real regression, new card, or a known overflow in a new locale.
- Adding or removing a card from the dashboard (`UspWidgetSpecs.all`).
- Adding/removing a tab on a tabbed card.
- Adding a new probe because an overflow was found on a surface no existing
  suite renders (page chrome, a dialog, a bottom sheet).
- Editing [test/fixtures/known_overflows.json](../../../test/fixtures/known_overflows.json)
  (allowlist / tracking notes).
- Generating or interpreting the HTML/Markdown overflow report.
- Shrinking the allowlist as part of #1183 follow-up (fixing the overflowing
  cards).

## When NOT to Use

- Writing golden/screenshot tests → use `golden-test-review`.
- Generic pre-PR checks → use `review-pr-readiness`.
- Rewriting the probe's grid-geometry **formulas** (column count, margin, slot
  width, card width) — those are intentionally frozen to mirror production;
  changing them silently changes what the gate measures. The *width-selection*
  step (`narrowestRealizationOf`) is separate and is not frozen, but it is
  covered by tests — see the enumeration invariant below.

## Step 0: Read the Implementation (BLOCKING PREREQUISITE)

Before editing anything, read these — they are the source of truth, and detail
below may drift:

1. Gate test — [test/page/dashboard/cards/dashboard_card_overflow_test.dart](../../../test/page/dashboard/cards/dashboard_card_overflow_test.dart).
   **Since #1343 it is a declaration, not a sweep**: three `runOverflowSweep`
   calls, the hand-written guards, and the two hooks. What each sweep *is* stays
   documented there; *which cells* and *what a verdict means* moved to
   [test/layout_gate/families/dashboard_card_family.dart](../../../test/layout_gate/families/dashboard_card_family.dart)
   (enumeration: `CardWidthFamily` 1,638 · `CardNormalBandFamily` 234 ·
   `CardProfileFamily` 52 — the band was 208 until #1364 moved the density premise
   from an `onCardSettled` body to a declared `expectedDensity`, same coverage,
   more cells) and
   [test/layout_gate/families/dashboard_card_gate.dart](../../../test/layout_gate/families/dashboard_card_gate.dart)
   (the ratchet consult, the failure prose, the report row, the PNG pair, the
   coverage counters — read this one before editing a failure message). Its oracle
   is [test/layout_gate/families/dashboard_card_gate_test.dart](../../../test/layout_gate/families/dashboard_card_gate_test.dart),
   which is where a fixture edit's *effect* is cheapest to see — the sweep is green
   on real data, so none of the interesting branches run there.
2. Allowlist fixture — [test/fixtures/known_overflows.json](../../../test/fixtures/known_overflows.json)
   and the module that reads it —
   [test/layout_gate/ratchet.dart](../../../test/layout_gate/ratchet.dart)
   (`OverflowRatchet`: key shape, dead-entry rules, why a null site is never
   exempt). Its oracle is
   [test/layout_gate/ratchet_test.dart](../../../test/layout_gate/ratchet_test.dart)
   — the fastest way to see what a fixture edit does is to add a case there.
3. Runner — [tool/run_overflow_test.sh](../../../tool/run_overflow_test.sh)
4. Probe + grid math + tab registry — [test/util/dashboard/dashboard_card_probe.dart](../../../test/util/dashboard/dashboard_card_probe.dart)
5. Data profiles + per-card sweep list — [test/util/dashboard/card_data_profiles.dart](../../../test/util/dashboard/card_data_profiles.dart)
6. Report generator (Status SSoT) — [test/util/dashboard/dashboard_overflow_report_generator.dart](../../../test/util/dashboard/dashboard_overflow_report_generator.dart)
7. Width-selection tests — [test/util/dashboard/dashboard_card_probe_test.dart](../../../test/util/dashboard/dashboard_card_probe_test.dart)

## Architecture — Data Flow (the card sweep)

Everything in this diagram except the `test/layout_gate/` boxes belongs to the
card sweep alone. Another member of the gate reuses the box in the middle and
nothing above or below it.

```
UspWidgetSpecs.all ──┐  (card registry: id + min/pref/max column span)
UspWidgetFactory   ──┤→ dashboard_card_probe.dart
cardTabIndexProvider ┘     • widthCasesFor(spec): narrowest real grid px per span
                           •   (enumerated over 320px..2560px, not sampled)
                           • buildDashboardCardApp(): pumps ONE card at real
                             screen/card width, pinned tab, locale, real fonts
                           • kTabbedCardTabCounts: tabs to sweep per card
                                    │
card_data_profiles.dart ────────────┤  (#1267: the router shape the card is fed)
  • the default profile is kitchenSinkOverrides() — one fixed router
  • kCardDataProfileSweeps: per-card OPT-IN list of extra (card, tabs, profile)
    triples, each pumped through the same width × locale sweep
                                    │
                                    ▼
                    layout_gate/collector.dart  (runWithOverflowCollection,
                                                 via overflow_probe.dart)
                    hooks FlutterError.onError → collects "overflowed by Npx"
                    as OverflowIncident, forwards real errors so they still fail
                    · layout_gate/surface.dart sets the viewport and restores it
                                    │
                                    ▼
    layout_gate/sweep.dart  runOverflowSweep(CardWidthFamily(gate)) × 3
      • since #1343: ONE testWidgets per card×width×tab, looping all 26 locales
        inside it, plus one `cell count` test per family pinning 1638/234/52
      • families/dashboard_card_family.dart enumerates the cells
      • families/dashboard_card_gate.dart judges them — everything below is its
        judgeCell/close, shared by all three card families
          overflow > 2px tolerance?  →  layout_gate/ratchet.dart consultCell()
            ├─ EVERY incident's file:line allowlisted for this locale
            │    → print "KNOWN OVERFLOW (allowlisted)" + its tracking note, PASS
            └─ any incident not allowlisted → FAIL, naming that file:line as the
                                              key to add
                                    │
                      tearDownAll → CardSweepGate.close()
                                     → ratchet.deadEntryFailure()
            └─ an entry, or one of its locale tags, that nothing overflowed at all
               run  → FAIL "dead exemption" / "over-broad exemption". Taken ONCE
               for the whole run, and skipped entirely when the run was filtered
               (-c / -L / -m), because a subset cannot tell "fixed" from
               "not measured"
                                    │
                    (only when DUMP > 0) tearDownAll →
                                    ▼
        dashboard_overflow_report_generator.dart → build/overflow_testing/
          overflow_report.md, overflow_report.html, png/…, png/adjust/…
```

Key invariants (do not "fix" these):

- **One fresh tree per measurement.** Flutter reports each RenderFlex's overflow
  only once per render-object lifetime; multi-pump sweeps silently drop all but the
  first. Until #1343 that was enforced by giving every `(card, width, tab, locale)`
  its own `testWidgets`. It is now enforced by `runOverflowSweep`, which wraps each
  cell host in `KeyedSubtree(key: ValueKey(cellId))` — a new subtree, so new render
  objects, so a fresh report — which is what lets one test loop 26 locales. The
  invariant did not relax; only the mechanism changed. **A tree pumped outside the
  runner still needs its own test or its own key.**
- **Narrowest realization = worst case.** Overflow is monotonic in width and
  height is measured, so testing each span's narrowest grid width is exhaustive
  (~5× fewer tests, identical coverage). Grid geometry is mirrored from
  `UspSliverDashboardView` + ui_kit `AppLayoutConfig`.
- **Narrowest is enumerated, not sampled** (#1225). `narrowestRealizationOf()`
  walks every screen width from `kMinSupportedScreenWidth` (320px — a *product*
  commitment, see density design §2.3) to `kMaxScannedScreenWidth`, so the
  worst-case claim above holds by construction. Do not reintroduce a scan list:
  the retired 19-width sample was lossy under `MIN_SCREEN` (a floor of 602px
  reported a 3-column card 6.5px wider than reality). Lowering the 320px floor
  **moves the baseline** and requires a deliberate re-baseline.
  Covered by [dashboard_card_probe_test.dart](../../../test/util/dashboard/dashboard_card_probe_test.dart).
- **Tag must stay `layout-gate` (plus `overflow` on this file).** `run_tests.sh`
  excludes `golden||loc||ui`; neither of those two is excluded, so both run in
  the PR gate. Retagging golden/loc/ui silently drops the suite from the gate,
  and dropping `overflow` silently removes it from the pre-commit selector.
- **`2.0px` tolerance** absorbs mac↔CI sub-pixel shaping; real clipping is many px.

## Quick Execution — `tool/run_overflow_test.sh`

Always run via `fvm flutter` (the script does). Output dir: `build/overflow_testing/`.

| Flag | Meaning | Default |
|------|---------|---------|
| `-l`, `--list` | List every registered card ID + column spans + tab count (from `UspWidgetSpecs.all`); runs nothing else | off |
| `-d`, `--dump MODE` | `0`=no output (clean PR-gate mode) · `1`=Markdown · `2`=HTML + PNG · `3`=MD+HTML+PNG | `2` |
| `-m`, `--min-screen PX` | Raise the enumerated range's floor to PX, so each span's narrowest width is the narrowest at or above PX (narrower screens are skipped, not the widths themselves) | `0` = no filter (the 320px product floor still applies) |
| `-c`, `--card CARD_ID` | Target one card (passed as `--name`, matches the card's test group) | all |
| `-L`, `--locale LOCALES` | Comma-separated locale tags, e.g. `ru` or `ru,zh_TW` | all 26 |
| `-o`, `--open` | Open the HTML report in the browser when done | off |
| `-h`, `--help` | Usage | — |

```bash
# See what cards exist (and their tab counts)
./tool/run_overflow_test.sh -l

# Fast, targeted debug: one card, one locale, auto-open the visual report
./tool/run_overflow_test.sh -c network_health -L ru -o

# Full sweep with HTML report + before/after PNGs
./tool/run_overflow_test.sh

# What the PR gate actually runs (no dump, just pass/fail):
fvm flutter test test/page/dashboard/cards/dashboard_card_overflow_test.dart
# all five sweeps, the pre-commit run:  fvm flutter test --tags overflow
# or the whole gate set:  ./run_tests.sh   (layout-gate is NOT excluded)
```

Raw `flutter test` knobs (the script wraps these as `--dart-define`):
`DUMP=<0..3>`, `MIN_SCREEN=<px>`, `LOCALE=<tags>`, `LIST_CARDS=true`.

### Before and after a refactor — `tool/overflow_baseline.sh`

`run_overflow_test.sh` answers "is the gate green". It cannot answer "does the
gate still measure the same 18,123 coordinates", and a refactor that stops
enumerating a coordinate is green for exactly that reason. So when you are about
to restructure a sweep rather than fix a card:

```bash
./tool/overflow_baseline.sh capture          # freeze today's coverage, all five sweeps
# … refactor …
./tool/overflow_baseline.sh check chrome     # exit 0 = identical, 1 = read the diff
```

The dataset records a **clean cell as a row**, so a dropped coordinate appears as
`no longer measured` instead of as a card that got fixed — and a cell whose pump
died reads as `error`, not as one that fits. Read the diff before re-capturing — a
re-capture is how lost coverage becomes permanent. Full mechanism, and the five
committed baselines, in
[doc/testing/overflow_baselines.md](../../../doc/testing/overflow_baselines.md).

A third mode reads a committed baseline as a report — no flutter, no test run, and
the only report that works for all five sweeps (`run_overflow_test.sh`'s `DUMP=2`
report is card-shaped by construction):

```bash
./tool/overflow_baseline.sh render page   # → build/overflow_baseline/report/page.baseline.{md,html}
```

Coverage per group, coverage per axis with its denominator, and any findings keyed
the way `known_overflows.json` is keyed. It describes the commit in that file's
header, **not** your tree — so `capture` before quoting one as today's state. Its
counts are recounted from the rows and cross-checked against the header, so a
hand-edited baseline reports the disagreement and exits 1 rather than rendering a
plausible lie.

### Photographing cells — `shoot`

**A sweep just went red.** Shoot the failures — no ids to copy, no pattern to guess:

```bash
./tool/overflow_baseline.sh shoot page failed   # opens report/page.shoot.html itself
```

`failed` is the sweep's own bar (an overflow past the 2.0px tolerance, or a pump that
threw — a sub-tolerance `noise` row is a cell that *passed*), and on a green sweep it
writes nothing at all. The report comes out of the same run that took the pictures,
so the red rows and the images cannot disagree.

**Open the `.shoot` report, not the `.baseline` one.** The two suffixes name whose
rows the report holds, and a `.baseline` report is green whenever the committed rows
are — which is always, today. `render` also links whatever is in the shots folder, and
the orphan warning only catches an image whose cell id the dataset *lacks*, so a
`clean` row with a broken picture beside it used to pass in silence. Two things stop
that now: `shoot` opens its own report (`NO_OPEN=1` for just the path), and both
halves are stamped with the tree they were taken on — a `render` whose images come
from elsewhere says so above the gallery and exits 1. If you see that paragraph, the
pictures are of another tree; `shoot` is the command that gives you both halves from
one run.

**A sweep is green and you want to see it anyway.** `clean` means one thing: no
`RenderFlex` overflowed. It does not mean legible, and the card sweep's own PNGs
cannot show you the difference — they are written only for a cell with a significant
incident, so a green tree produces **zero** images. Nine of them, on the other hand,
are what #1240 AC1 is about:

```bash
./tool/overflow_baseline.sh shoot card 'px=191|tab=0|locale=en'   # the four unreadable cards
./tool/overflow_baseline.sh shoot page locale=ar                  # 16 Arabic page cells
./tool/overflow_baseline.sh shoot page 'page.dhcp|screen_px=601|locale=ru'
```

One sweep, one pattern, both required (`all` is a valid pattern and 1,943 images on
`card`). A pattern is a plain substring of a cell id; `failed` and `all` are the two
reserved words. Images go to `build/overflow_baseline/shots/<sweep>/` named after the
coordinate, the report is `build/overflow_baseline/report/<sweep>.shoot.{md,html}`,
and its gallery says which of the two shoots produced it — recounted from the rows,
not taken from the pattern.

It asserts nothing and changes nothing: nothing it writes goes near
`test/fixtures/`, `check` after a `shoot` is byte-identical (a `failed` shoot of all
five sweeps reproduced all 4,032 committed rows), the capture sits between the
measurement and `judgeCell` (so a popup cell photographs the dialog, not the tile,
and an allowlisted overflow is still shot), and it swallows its own errors — a dump
that threw would be attributed to the *cell* by invariant 3, turning one mistyped
directory into thousands of cells that "threw".

A plain `render <sweep>` still picks up the same shots folder with no flag, and
*there* the pictures are of your working tree while the rows are of the header's
commit — so an image whose coordinate that dataset does not hold is **listed as a
warning rather than linked**.

## Fixture Format — `known_overflows.json`

**Keys are the overflowing widget's source location, `file:line` — not a
coordinate.** #1341 re-keyed it: a `card|width|tab` key invalidated wholesale the
moment a layout was rearranged, while a source location survives the
rearrangement and is the join column between this gate's verdicts and golden CI's
advisory findings (architecture doc §3.5, §8).

```jsonc
{
  "tracking": {
    // same file:line keys as below — one note per SITE, not per card
    "lib/page/dashboard/views/components/usp_network_health_card.dart:424":
        "legend fix #1145/#1174",
  },
  "allowlist": {
    // key = "<repo-relative file>:<line>"  →  set of overflowing locale tags
    "lib/page/dashboard/views/components/usp_network_health_card.dart:424":
        ["de", "fi", "pl"],                        // text-length dependent
    "ui_kit_library/lib/src/widgets/app_chip.dart:63": ["*"]
                                                   // "*" = structural: overflows
                                                   //   in EVERY locale (text-length
                                                   //   independent)
  }
}
```

Key grammar — `<file>:<line>`:

- The exact string the failure message already prints. Every incident renders as
  `+41.0px right at lib/page/…/x.dart:424` (`OverflowIncident.toString`), so the
  key is the part after `at` — copy it, do not reconstruct it.
- `file` is repo-relative and forward-slashed. A widget built inside a git
  dependency collapses to `<package>/<path>` (e.g.
  `ui_kit_library/lib/src/…`), so pub-cache paths and commit SHAs never reach the
  fixture. `line` is 1-based and must be > 0.
- **A pre-#1341 coordinate key is rejected, loudly.** `OverflowRatchet` throws on
  any key containing `|` or `@` (and on a bare card id in `tracking`), because a
  key that matches no site would otherwise read as "not allowlisted" everywhere
  and the stale entry would be invisible in both directions. Re-derive keys from a
  full sweep's failure messages; there is no mechanical translation from the old
  shape, since one coordinate can hold several sites and one site appears at many
  coordinates.
- **The key has no width, tab or profile axis.** An exemption therefore covers
  that source location *wherever* it overflows — every width, every tab, the
  data-profile sweeps and the normal-band sweep included. That is coarser than the
  old key on purpose; if a profile-only exemption is ever needed, narrow the key
  shape in `ratchet.dart` rather than adding a second fixture.
- **An incident whose location did not resolve can never be exempted** — a null
  site is not a key, and `"*"` on every entry still will not cover it. Deliberate,
  and the safe direction.
- Value — a JSON array of **locale tags** (`_localeTag` format: `en`, `de`,
  `es_AR`, `fr_CA`, `pt_PT`, `zh_TW`, …), OR `["*"]` meaning "overflows in all
  locales regardless of text". A hit is tolerated if the set contains the locale
  **or** contains `"*"`. An empty array, a non-string tag, `"*"` mixed with
  explicit tags, and an unknown top-level key are all parse errors — the loader
  fails the run once as `(setUpAll)` instead of printing a warning nobody reads
  inside a 1,900-test run (102 tests since #1343, measured 2026-08-25, and the
  argument is unchanged: a warning is not a verdict).

## The Ratchet — How the Gate Reacts to Edits

The allowlist only *tolerates* the exact baseline. Every direction fails:

- **New overflow** — a `file:line` not listed, or a listed site seen in a **new
  locale** → the test FAILS. This is the point: regressions block the PR. A cell is
  tolerated only when **every** incident in it is exempt; one known site plus one
  new site still fails, and the message quotes the new one.
- **Premature removal** — deleting a locale that still overflows fails exactly
  that test (proven both ways in #1183). You cannot shrink the list by editing
  JSON alone; you must fix the layout first.
- **Dead exemption** — an entry (or one of its locale tags) that nothing overflowed
  at during the run FAILS, with "remove it". Before this, a fixed overflow kept its
  exemption silently, and a stale entry was indistinguishable from tracked debt —
  which is how 46 of them came to be retired by hand. Fixing a card therefore
  includes editing the fixture in the same change.
- **Over-broad `"*"`** — a `"*"` entry seen in fewer locales than the run covered
  FAILS too: `"*"` claims the overflow is structural, so a locale it never appeared
  in disproves it. Replace it with the explicit tags the message lists.

Two things about that closing direction, both consequences of the key:

- **It is judged once, in `tearDownAll`, over the whole run** — not per cell. One
  source location can be rendered by many cards, so a single clean cell proves
  nothing about the site. The cost: the failure names the site and the locales, and
  no longer names the exact coordinate that came clean. Get that from
  `./tool/run_overflow_test.sh -c <card> -d 2`.
- **A filtered run does not judge it at all.** `-c` / `-L` / `-m` (and
  `--dart-define=LOCALE` / `MIN_SCREEN`) each mean the run measured a subset, and a
  subset cannot distinguish "fixed" from "not measured". The suite prints
  `⚠️ … dead-entry detection skipped` and leaves the verdict to the full gate. So
  **a green `-c <card>` run is not evidence that an entry is still needed.**

The gate's own failure message tells the operator exactly what to do:

> Fix the layout (Flexible/Expanded/maxLines/ellipsis), or if this is knowingly
> deferred, add "`<locale>`" to the `'lib/page/…/x.dart:424'` entry of the
> "allowlist" map in `test/fixtures/known_overflows.json`, along with a "tracking"
> note under the same key.

## Playbooks

### A. A `layout-gate` test failed — triage

1. Read the failure: it names `card`, `width` (`min`/`preferred`/`max`), `tab`,
   `locale`, the overflow (`+Npx right/bottom`) **and the source location the
   overflow happened at** (`at lib/page/…/x.dart:424`). That last part is the
   allowlist key and usually the fastest route to the culprit widget — go read that
   line before anything else.
   **Since #1343 the locale is inside the message, not in the test name.** The test
   reads `card.width card=<id> width=<label> px=<n> tab=<n> lays out cleanly in
   every locale`, and its failure opens with
   `card.width overflowed at <coordinate> in 3 locale(s):` followed by one
   `<tag>: …` line each.
   Read that count first — one locale is a translation-length problem, twenty is
   structural, and the old shape (one red test per locale) made the difference
   something you had to assemble by hand from the report.
2. Reproduce + visualize:
   `./tool/run_overflow_test.sh -c <card> -L <locale> -o`
3. Decide, in this order:
   - **Real regression** (a fix or new feature made an existing-clean case
     overflow) → **fix the layout**, don't allowlist. Re-run until green.
   - **Genuinely new card** → see Playbook C.
   - **Known overflow surfacing in a new locale** (an entry exists for that
     `file:line` but not this locale) → if the deferral is legitimate and
     tracked, add the locale tag to that entry's array. Prefer fixing.
   - **"Dead exemption" / "Over-broad exemption"** → the opposite failure, and it
     arrives from `(tearDownAll)` rather than from a named test: nothing in the run
     overflowed at a site the fixture still exempts. Do what the message says —
     drop that locale tag (and the entry plus its `tracking` note once the list
     empties), or narrow a `"*"` to the tags it lists. Nothing to fix in the
     layout; this is the ratchet closing. Only a **full** sweep raises it (see
     above), so do not go looking for it in a `-c` run.
   - **A `[<profile>]` in the failure name** → the case comes from
     `kCardDataProfileSweeps`, so the *data*, not the width, is what breaks it.
     The message says so explicitly. Note that allowlisting it exempts that same
     `file:line` on the default data too — the key carries no profile.
4. Never retag the test or delete it to make CI pass.

### B. Edit the allowlist (defer a known overflow)

1. Confirm it's genuinely deferred (has, or needs, a tracking issue), not a
   regression you should fix now.
2. Copy the `file:line` out of the failure message (the part after `at`) and add
   the locale tag to that key's array in `known_overflows.json` (create the entry
   if absent). Use `"*"` only when it overflows in **every** locale (structural) —
   a full run fails a `"*"` that appeared in fewer locales than it covered, so
   guessing costs a red run.
3. Add/update a `tracking` note **under the same `file:line` key** so the
   allowlisted hit prints a pointer. A note keyed on a card id is a parse error.
4. Re-run the affected slice to confirm green:
   `./tool/run_overflow_test.sh -c <card>`. That proves the exemption works; it
   does **not** exercise dead-entry detection, which only a full sweep does.

### C. Onboard a NEW dashboard card

New cards in `UspWidgetSpecs.all` are picked up automatically — but:

1. Every `UspWidgetSpecs.all` id must map to a widget in `UspWidgetFactory`
   (the probe throws `StateError` otherwise).
2. If the card is **tabbed**, add it to `kTabbedCardTabCounts` in
   [dashboard_card_probe.dart](../../../test/util/dashboard/dashboard_card_probe.dart)
   with its tab count. The `tab registry` meta-test enforces this from both
   sides — `<card> still has N tabs` for a registered card, and `<card> is
   single-view, so tab 0 is full coverage` for an unregistered one — so a tabbed
   card left out of the registry fails rather than being swept at tab 0 only.
3. Decide whether the card's tree depends on the **router shape** (radio count,
   band count, port count, client count). If it does, the default profile is one
   router and the sweep says nothing about the others: add a
   `CardDataProfileSweep` to `kCardDataProfileSweeps` in
   [card_data_profiles.dart](../../../test/util/dashboard/card_data_profiles.dart),
   naming only the tabs that actually render the varying data. That file's doc
   states the opt-in cost plainly — a card is uncovered on the second profile
   until someone adds it — so record the decision either way.
4. **Update the pinned cell counts** — `expectedCellCount:` on each affected
   `runOverflowSweep` call. Since #1344/#1345 that is **three files, not one**, and
   a new card can touch all eight sweeps:
   - [dashboard_card_overflow_test.dart](../../../test/page/dashboard/cards/dashboard_card_overflow_test.dart)
     — `spans × tabs × 26` to `CardWidthFamily`, another `tabs × 26` to
     `CardNormalBandFamily` if it declares a `normalAbove`, and `tabs × widths × 26`
     to `CardProfileFamily` if you added it to `kCardDataProfileSweeps` in step 3.
   - [dashboard_card_popup_overflow_test.dart](../../../test/page/dashboard/cards/dashboard_card_popup_overflow_test.dart)
     — `+26` to `popup.form` and `+3` to `popup.dialog` if the grid can put the card
     under `kPopupBelow` (a `minColumns` of 3), and `+3` to `popup.picked_dialog`
     unless the card is in `cardsWithoutPopupForm`. That file's
     `what this file sweeps` group pins both inventories, so it fails first and
     names which of the two the card joined.
   - [dashboard_card_forced_form_overflow_test.dart](../../../test/page/dashboard/cards/dashboard_card_forced_form_overflow_test.dart)
     — `+3` to `forced_form.popup_tile` and `+3` to `forced_form.compact_floor`, per
     form the card offers in `selectableForms`. `forced_form.skeleton` is fixed at 6:
     it sweeps skeleton *variants*, not cards.

   This is not optional bookkeeping and it is not derived on purpose: since #1343
   the count is the *only* thing standing between "regrouped 1,898 cells into 73
   tests" and "quietly stopped enumerating 800 of them", so a computed pin would be
   the enumeration restating itself. The failure names both numbers, so the run
   tells you what to write.
5. Run the card's full sweep: `./tool/run_overflow_test.sh -c <new_card> -o`.
   **Then run the file unfiltered once** — `-c` narrows the run, so the count tests
   skip rather than pass (they say so, with both numbers), and a wrong pin from step
   4 stays invisible until CI.
6. Fix any overflow you reasonably can; allowlist the rest per Playbook B with a
   tracking note. Goal is 0 new allowlist entries.

### D. Removing a card / tab

- Removing a card from `UspWidgetSpecs.all` → delete any `known_overflows.json`
  entry whose `file:line` lives in **that card's own files**, plus its `tracking`
  note, and any `kCardDataProfileSweeps` entry naming it. Keys no longer carry the
  card id, so this is a judgement call, not a grep for the name: a site in
  `ui_kit_library` or in a shared row widget may still be reached by another card.
  Delete the card, run the **full** sweep, and let the dead-entry check name what
  actually died.
- Changing a card's tab count → update `kTabbedCardTabCounts`; the meta-test
  enforces it. Run the full sweep afterwards: a tab that stopped being swept can
  leave an entry dead, and only that run will say so.
- **Either change moves the pinned `expectedCellCount`s** (Playbook C step 4), in
  the other direction. Removing a card or a tab shrinks the enumeration, and the
  count test fails with both numbers in it — that failure is the feature, not an
  obstacle: it is what makes lost coverage impossible to confuse with an intended
  deletion.

### E. Shrink the allowlist (#1183 follow-up)

For each entry: fix the layout at that `file:line` so it no longer overflows, then
**remove** the locales it was listed for (or the whole entry, plus its `tracking`
note). The ratchet confirms the removal is real from both sides: a premature
removal fails the exact test that still overflows — `-c <card>` shows that — and a
fix you forget to record fails as a dead exemption, which needs the **full** sweep
(`fvm flutter test test/page/dashboard/cards/dashboard_card_overflow_test.dart`).
Run both before claiming an entry is retired. This is the intended long-term
direction; the baseline is debt, not a target to grow.

## Adding a New Probe (a surface that is not a card)

You need a new probe when an overflow is found on a surface **no existing suite
renders**. That was the case for #1314/#1328: the card sweep pumps a card at a
card width, so page chrome could overflow at 601–767px in 26 locales with the
whole gate green. Adding a probe means a **new suite**, not a new dimension on an
existing one.

Reference implementation:
[test/page/shell/page_chrome_overflow_test.dart](../../../test/page/shell/page_chrome_overflow_test.dart).

**If the surface is a whole page, read #1349 first.** The newer reference is
[test/page/_shared/page_surface_overflow_test.dart](../../../test/page/_shared/page_surface_overflow_test.dart)
plus [test/layout_gate/families/page_surface_family.dart](../../../test/layout_gate/families/page_surface_family.dart),
where the family is *parameterised* by a `PageSurfaceCase` — so a page is a data
entry, not a new class — and `pageSurfaceHost` is the one place the
`GoRouter`/`LinksysRoute`/theme scaffolding a real view needs is built. Two
constraints come with it, both from the architecture doc §11/§8:

- **A page cell costs 37.7ms**, ~4× a card cell, so pages do **not** join as a
  class. (Re-measured in a second session it reads 33.2ms; the doc plans against the
  top of the 33–38ms band, so every projection there is an upper bound. #1382's
  roster now measures it **per page** instead of as one band: **all 43** rows now
  spread **11.0–104.7 ms/cell**, median **21.5**, so "a page cell" is a fiction and
  the roster's `ms_per_cell` column is what a projection must weight by. #1380's
  re-measure also deleted the band's top: `sliver_dashboard`'s 315.4 was a
  fixture-less figure, i.e. the cost of 234 `AsyncError`s, and reads **58.6** with a
  fixture. A queued figure is an **upper bound**, not a prediction. And in the finished
  43-page file a page cell measures **55.0ms** — the file's own clock ÷ its 10,062
  cells — 2.6× the roster's median, which is the whole of #1380's cost finding in one
  ratio.) The budget
  is a **rate — 7.8s of pump CPU per page** — to be re-read at
  each graduation, not a headroom total: the 42 remaining page-view files (35 of
  them routed) are 5m29s of pump CPU, more than the whole gate's current wall
  clock, and land somewhere between 1.6× and 2.8× on it depending on how much
  else `flutter test` has to overlap with. By the criterion "the page sweep costs
  more than every other sweep combined", the edge is **four** pages, not eight.
  **#1371 replaced that criterion with a measured one** (§11.10): the page file may
  cost up to the clock the gate has *without* any page cells — 134.8s against 149.8s
  at twenty-two pages, 15.0s of headroom — because below that ceiling `flutter test` overlaps it with the
  other suites and the whole PR gate does not move (196.82s with the page work,
  196.89s without). Splitting the file *before* the ceiling costs, it does not save:
  four shards read +14.7s on the tag and +60.8s on the suite, at ×2.36 user CPU.
  **#1380 crossed the ceiling, took the decision, and then unwound it** (§11.12). At 43
  pages the file measures **558s against a re-measured 145.2s floor** — ×4.01 on
  `--tags layout-gate`, and 95% of the whole PR gate's wall clock — so the trade that
  cost 14.7s at fifteen pages looked like ~400s of wall clock back for the same ~+120s
  of CPU on 8.5 idle cores of ten, and `558.2 / 145.2 = 3.84` said four. **Then the same
  gate was measured on the machine that blocks the PR**, and every one of those figures
  turns out to be about a 10-core laptop. `flutter test` takes its lane count from
  `max(1, numberOfProcessors ~/ 2)`: five there, **two** on a 4-vCPU hosted runner. On
  the runner the gate is **508s**, the page suite spans 411s of it, and the last test of
  every *other* suite lands at 455s — so this file is alone on the box for **53s**, which
  is the only idleness in the log. Two lanes at ~90%, ~50s recoverable by any rebalance,
  and four shards cost ~+87s of the same fixed cost (+119s user / +54s sys, per shard).
  **The condition for splitting is a lane count, not a page count**, and adding pages
  does not create a lane — a matrix job with one runner per shard does.
  `kPageSweepSuiteCount` reads 1 and stays 1; do not edit it — it would turn assertion 1
  red and relocate no cell.
  The *modelled* crossover read ≈27 pages at #1379 and reads **30** now, and both are
  wrong in the same direction: **a projection summed from this column is a floor, not
  an estimate.** It modelled 336.1s where the file measures 558s, because a page in
  company costs between 0.45× and 4.47× what it costs alone — 30 of 43 are *cheaper*
  (median 0.70), nine are 1.8–4.5× dearer, it does not track position in the run, and
  #1380 did not explain it. Read check 5's print, and do not balance shards on this
  column. **The ceiling is reported, not
  enforced** (Austin's call, 2026-08-26, amending §11.10; #1380 kept it): `page_sweep_suites_test.dart`
  prints each suite's projection and headroom on every run and fails on neither, so
  crossing it does not block a PR. The reason changed rather than lapsed — the red
  would now be *correct*, and there is still nothing the author of an unrelated PR
  could do about it. What that oracle still *asserts* is membership, which is
  the next bullet but one.
- **A page earns a probe only once it is already at zero** — fix it, then pin it.
  A new sweep must not arrive with an allowlist entry, which is what would turn the
  ratchet back into a to-do list.
- **Declaring the case is half the job; the sweep call is the other half** (#1371).
  A `PageSurfaceCase` in
  [families/page_surface_cases.dart](../../../test/layout_gate/families/page_surface_cases.dart)
  with no matching `runOverflowSweep(family: PageSurfaceFamily(kYourPageCase), …)`
  measures nothing and fails nowhere — every sweep is still green, the cell count
  simply never grew.
  [page_sweep_suites_test.dart](../../../test/layout_gate/page_sweep_suites_test.dart)
  is what makes that red: it reads the case file and every `test/page/**` suite off
  disk and asserts the two sets match, so an unswept page, a page swept twice, and a
  sweep of a page nobody declared are each a named failure. Run it, not just the
  sweep, after onboarding.

### The seven rules

1. **The shared assets are the `overflow_probe.dart` import path and
   `test/layout_gate/`.** `collectOverflow` / `OverflowIncident` /
   `kOverflowTolerancePx` were extracted in #1270 for exactly this. Since #1338 the
   parser half — `OverflowIncident`, `kOverflowTolerancePx`, `isOverflowError` —
   lives in
   [test/layout_gate/incident.dart](../../../test/layout_gate/incident.dart), and
   since #1340 the collector half (`runWithOverflowCollection`, `collectOverflow`,
   `settleIgnoringAnimations`) lives in
   [test/layout_gate/collector.dart](../../../test/layout_gate/collector.dart)
   beside the new surface primitive `setLayoutSurface`
   ([surface.dart](../../../test/layout_gate/surface.dart)), which is now the only
   place any suite in the family may set the test viewport — it registers the
   restore itself, so hand-writing `setSurfaceSize` + `physicalSize` +
   `devicePixelRatio` in a new sweep is a review comment. `overflow_probe.dart`
   re-exports all three files, so importing the probe path is still correct and
   no importer changed. Since #1341 the allowlist is a module too —
   [test/layout_gate/ratchet.dart](../../../test/layout_gate/ratchet.dart) — keyed
   on `file:line` and therefore usable by any suite, card-shaped or not: a new
   probe that ever needs grandfathering constructs an `OverflowRatchet` instead of
   copying ~80 lines of allowlist logic (see rule 3 — it should not need one).
   And since #1342 the sweep itself is shared —
   [sweep.dart](../../../test/layout_gate/sweep.dart) declares the tests and
   [families/](../../../test/layout_gate/families/) is where a new surface's axes
   and hosts go, next to the existing ones (see rule 5).
   Everything else in the card sweep has **one** user: the grid geometry in
   `dashboard_card_probe.dart` and the report generator each serve that one suite.
   Do not stretch the card-shaped model over a non-card surface —
   `OverflowReportItem` *requires* `cardId`/`columnSpan`/`rowSpan`/`recCols`/
   `recRows`, and its whole `OverflowStatus` vocabulary asks "can this card get a
   wider span?". Page chrome has no span, so the answer is not "false", it is "the
   question does not apply".
2. **Each suite chooses its own assertion axes.** The card sweep's axis is span
   (× tab × locale × data profile); page chrome's is screen width × locale; a
   dialog's would likely be content length × locale. Pick the axes the bug
   actually lives on. #1328's failure band was 601–767px — sweeping `en` alone
   would have reported a 167px-wide defect as a 39px corner case, because `pl`
   needs 128px more than `en` does. **Locale is a first-class axis, not a
   variation.**
3. **Fix first, then gate. Do not open a second ratchet.** Every satellite suite
   added since #1183 starts from zero tolerance; `known_overflows.json` is #1183's
   historical debt, not a pattern to copy. Land the layout fix and the suite in
   one PR so the suite is green the moment it arrives — the intermediate state of
   a fix-then-gate split is a deliberately red test.
4. **Every overflow assertion needs a readability assertion beside it, and there
   are two verdicts, not one.** A suite that only checks overflow can be fully
   green while the text is unreadable (project memory *"Overflow Gate: Green but
   Unreadable"*: 4 cards pass at 191px rendering nonsense). Both of these live in
   [test/util/dashboard/text_readability_probe.dart](../../../test/util/dashboard/text_readability_probe.dart):
   - `isTextClipped` — did the paragraph exceed `maxLines` (i.e. ellipsize)?
   - `hasSplitToken` — is the widest single word wider than the box?

   **Neither subsumes the other.** `isTextClipped` is blind to a mid-word break,
   because when Flutter breaks an unbreakable word across a line nothing is
   dropped and `didExceedMaxLines` stays `false`. `hasSplitToken` is blind to an
   ellipsis, because the tokens that survive all fit. #1314 proved it twice on the
   same string: `sv` "Instrumentpanel" overran its 188px box by 3.6px, rendered as
   "Instrumentpane / l", and the suite went **31/31 green** — `hasSplitToken` is
   what turned it red again. Assert both, in that order.
5. **Declare the sweep through the runner; do not hand-write the loop.** Since
   #1342, `runOverflowSweep(family: …, expectedCellCount: …)`
   ([test/layout_gate/sweep.dart](../../../test/layout_gate/sweep.dart)) owns the
   surface, the fresh subtree, the settle, the tolerance filter, the per-cell
   exception isolation and the aggregated failure. A new probe writes an
   `OverflowSurfaceFamily` — which coordinates exist, and how one becomes a host
   widget — and nothing else.

   The rule this replaces was **"one pump per cell: give each pump a unique
   `ValueKey`"**, and the reason it existed still holds: Flutter reports each
   `RenderFlex`'s overflow once per render-object lifetime, so a loop that
   re-pumps inside one `testWidgets` silently drops every incident after the
   first. The runner now keys every cell host on the cell's own id, so that trap
   is disarmed for you — but a suite that pumps trees *outside* the runner (a
   readability test of its own, like the chrome suite's seven) still has to key
   them by hand.

   One place in the gate pumps unkeyed on purpose: `captureAdjustedCardScreenshot`,
   called from the card gate's judge, re-pumps the same card at its recommended size
   to photograph it. It is safe because it is measuring a *different* tree — a
   different root widget, so different render objects — and it only ever runs on a
   `DUMP=2` run for a cell that already overflowed. If you copy it, keep both of
   those properties or key it.

   Two consequences of the runner worth knowing before you write a family:
   `expectedCellCount` is **required** — pin it as a literal from the ticket, not
   as `widths.length * locales.length`, which is the enumeration restating itself
   — and locale is a **field on the cell, not an axis**, because the runner groups
   by every axis except locale and loops locale inside one test. Declaring
   `locale` in `axisNames` is reported as a malformed family.

   **Two hooks are defaulted, and a new probe should leave both alone until it
   can't** (#1343 added them, and only because the card sweep needed them):

   - `judgeCell(tester, cell, verdict)` — the verdict for one measured cell, called
     for **every** cell including clean ones. The default is zero tolerance: any
     incident above the filter is that cell's failure. Override it only if your
     surface has something the runner cannot know about — the card gate's override
     is the allowlist, the report row and the PNG pair, all in
     `families/dashboard_card_gate.dart`. **One hook, not three**, on purpose: the
     consult, the report row and the dump all happen at one moment over the same
     inputs, so splitting them would be three hooks that must agree.
   - `enumerationGaps()` — why this run enumerated fewer cells than the sweep pins,
     empty by default. Non-empty makes the count test *skip with the reason in it*
     rather than fail — **unless the narrowing enumerated nothing at all**, which
     fails: a gap explains measuring less than the pin, never measuring nothing, and
     `LOCALE=zz` would otherwise leave every pin skipped and the sweep green over
     zero cells. You need this only if your family reads a `--dart-define` that
     narrows the enumeration; a family whose cells are fixed does not.

   The three card families share a private `_CardFamily` base
   ([families/dashboard_card_family.dart](../../../test/layout_gate/families/dashboard_card_family.dart))
   that holds the gate, the cached enumeration and that `enumerationGaps` delegate,
   and narrows both hooks to `CardSweepCell` so the cast is paid once. Copy that
   shape if you write a second family for one surface; it is what stops a later
   family from forgetting the delegate and pinning a subset as the whole sweep.
6. **`@Tags(['layout-gate'])` — never `loc` / `ui` / `golden`.** `run_tests.sh`
   only does `--exclude-tags="golden||loc||ui"`; nothing in `.github/` names
   `layout-gate`. So "is it in the PR gate?" means "is it un-excluded?", and the
   honest-looking retag to `loc` is how a suite leaves the gate in silence. Add
   `overflow` as a second tag — `@Tags(['layout-gate', 'overflow'])` — only if
   the new suite pumps cells and asserts zero overflow, since that tag is the
   pre-commit selector and has to stay fast; a readability or density probe takes
   `layout-gate` alone.
7. **`loadAppFonts()` in `setUpAll`, from
   [test/util/app_test_fonts.dart](../../../test/util/app_test_fonts.dart)** (not
   from `golden_toolkit`). Under Ahem every glyph is an identical box and every
   width you measure is fiction.

### Report the numbers, not the verdict

A failure message that says "title clipped" sends the reader back to the
debugger. One that says

> `sv [viewing, local]: title broken mid-word — granted 188.0px, widest token 191.6px, whole string 191.6px — "Instrumentpanel"`

is already the decision: 3.6px, so it is a type-size or a wording call. Print the
box width, the widest token and the whole-string intrinsic width.

### Host scaffolding traps (all three cost real debugging time)

- **A `ModalBarrier` in your host erases your semantics.** `MaterialPageRoute`
  ships one, and a modal barrier is a `BlockSemantics` — it drops the semantics of
  everything painted before it in the same parent. In the #1328 host that was the
  entire top bar, so every `nav-*` identifier read as absent at *every* width.
  `find.bySemanticsIdentifier` resolves through `renderObject.debugSemantics`, so
  a blocked node is indistinguishable from a missing widget: zero matches, no
  explanation. Wrap a placeholder `Navigator` in `ExcludeSemantics`. Confirm the
  production tree does not have the same blocker before "fixing" anything in
  `lib/`.
- **`ProviderScope`'s override list length must not change between pumps**
  (`_debugOverridesLength == overrides.length`). Never build overrides with
  `if (loggedIn) …`; always emit the override and swap the *value*. Violating it
  made a logged-in assertion read `false` at 1024px and invalidated a whole batch.
- **Some widgets need a real `GoRouter` ancestor**, not just `MaterialApp` —
  `MenuHolder.didChangeDependencies` calls `GoRouter.of(context)`.

## Report Interpretation (`-d 2`/`3`)

`build/overflow_testing/overflow_report.html` groups rows by card and, per row,
shows current size, locale, overflow px, and a **Status** with before/after PNGs
(`png/<card>/…` original vs `png/adjust/<card>/…` re-pumped at the recommended
grid size). Status is the SSoT `OverflowStatus` enum:

| Status | Meaning | Implication |
|--------|---------|-------------|
| 🟢 **Grid Expand** | Clean once the card spans more columns/rows | Layout is fine; the card just needs a bigger grid footprint |
| ⚠️ **Screen Limit** | Already at the max columns the screen allows; can't widen | Needs an internal layout refactor (wrap/ellipsis/Flexible), not more grid |
| ⚠️ **Internal Overflow** | Still overflows even at the recommended larger size | Real internal layout bug — fix content, not the container |
| **Grid Size OK** | No meaningful overflow after adjustment | Informational |

Markdown report (`-d 1`) is the same data as a flat bulleted list —
`card (screen px | card px | span | tab | locale): +Npx side ⇒ <Status>`.

## Common Mistakes

| Mistake | Correct approach |
|---------|------------------|
| Allowlisting a real regression to get CI green | Fix the layout; the allowlist is for tracked, deferred debt only |
| Using `"*"` after seeing overflow in a few locales | `"*"` means *every* locale — verify with a full-locale sweep first; a full run fails a `"*"` that showed up in fewer locales than it covered, and lists the ones it saw |
| Fixing a card's layout and leaving its allowlist entry behind | The next **full** sweep fails in `(tearDownAll)` as a "dead exemption" — remove the tag in the same change. A green `-c <card>` run will not tell you |
| Writing an allowlist key as `card\|width\|tab` (the pre-#1341 shape) | Keys are the overflow's `file:line`. The loader rejects anything that is not `<path>.dart:<line>`, so the run fails at `(setUpAll)` — copy the location out of the failure message instead. A `\|` in the key also gets named as the old coordinate shape; `@` does not, since it is legal in a path |
| Expecting an exemption to apply to one width, tab or data profile only | A `file:line` key has none of those axes: it exempts that source location everywhere it overflows. Fix the layout if the exemption would be too broad |
| Assuming a clean sweep covers every router | Data is a swept dimension only for cards opted into `kCardDataProfileSweeps`; otherwise "clean" means clean *on the default fixture* |
| Wrong locale tag (`zh-TW`, `es-AR`) | Use `_localeTag` form with underscore: `zh_TW`, `es_AR`, `fr_CA`, `pt_PT` |
| New tabbed card, but only tab 0 gets tested | Add it to `kTabbedCardTabCounts`; the `tab registry` meta-test enforces both directions, so an unregistered tabbed card fails instead of quietly under-sweeping |
| Retagging the test golden/loc/ui to "organize" it | It would drop out of the PR gate — keep it `layout-gate` |
| Multi-pumping to sweep widths/tabs in one test | Either declare it through `runOverflowSweep` (which keys each cell host for you) or give each pump its own `testWidgets` — only the first overflow is reported per render object |
| Editing the grid constants to change results | They mirror production geometry on purpose; changing them changes what "overflow" means |
| Removing an allowlist locale without fixing layout | The ratchet fails that exact test — fix the card first, then remove |
| Replacing the width enumeration with a "faster" sampled list | Sampling makes the worst-case invariant an assertion again, and is lossy under `MIN_SCREEN`; enumeration is pure arithmetic and costs nothing next to the pumps |
| Lowering `kMinSupportedScreenWidth` to "test more" | It is a product commitment (§2.3), and lowering it adds overflow coordinates — re-baseline deliberately, with the shift explained |
| Taking a green sweep as proof a refactor preserved coverage | Green also means "measured less". `./tool/overflow_baseline.sh check` compares the coordinates themselves |
| Capturing a baseline with `--file-reporter json:<file>` | Its sink interleaves writes and leaves 16KB NUL holes; the run still reports success while cells silently vanish. Use `--reporter json > file` — `tool/overflow_baseline.sh` does |
```
