# Overflow Gate — Framework Architecture

> **This document is for maintaining the framework.** To just run the gate, read
> a failure and see a picture of what broke, read
> [overflow_gate_usage.md](overflow_gate_usage.md) instead.

**Last Updated: 2026-09-09** · Refactor proposal for the #1183 gate family · Status: **agreed and ticketed as epic #1335 (13 tickets: #1336–#1345, #1351, #1348, #1349 — #1346 left the epic on 2026-08-22, §9.4, and #1361 was opened outside it). §6's cell↔test mapping decided 2026-08-20; §10 Q2 and Q4 closed 2026-08-21; R4's direction corrected against the code (§1.3, §9.2); R5 added and §1.2's cost table re-measured 2026-08-21 (§9.3); the local-versus-CI scout matrix recorded 2026-08-21 and its consequence narrowed to the scout alone on 2026-08-22 (§8, §9.2, §9.4). Implementation started 2026-08-21: #1337 (baselines), #1336 (R1, tags), #1338 (R2's parser), **#1351 (the gate's last call into the golden parser), #1340 (surface + collector) and #1341 (the ratchet re-key)** have all landed on `fix/1314-1328-chrome-overflow`. **R2 is therefore complete on the gate side**, and #1339's golden half was split out of R2 on 2026-08-21 (§3.5) — on a "cannot be verified on a developer machine" claim §3.5 has since corrected; the split still stands, for sequencing. **#1356 (this branch's review) then landed seven fixes across the landed work** — the sixteenth family difference (§2), the site key's portability, the ratchet entry's shape and integrity rules (§3, §5 contract 4), the `-dirty` stamp's scope, and one product defect in the collapsed header — and every count in §1.2 and §6 is re-measured against it. **#1342 then landed the runner itself** (`test/layout_gate/sweep.dart` + `families/page_chrome_family.dart`), with the chrome suite as its first consumer: 1,248 cells proved identical against the committed baseline, the #1328 fix reverted locally to prove the sweep still fails, and §1.2 re-measured again. **#1343 then ported the largest surface** — the three card sweeps, 1,898 of the gate's 3,587 baseline cells, onto that runner via `families/dashboard_card_family.dart` + `families/dashboard_card_gate.dart`, with `check card` reporting 1,917 cells identical and the suite falling 1,921 → 99 tests; §1.2 and §6 are re-measured against it (2026-08-22) and §6's table now carries a landed column. Stacked on `fix/1314-1328-chrome-overflow`, carrying one accepted conflict with PR #1325 (§9.1). **#1344 and #1345 then closed R3** — the forced-form and popup sweeps, in one pass over one shared `CardSweepCell`, with `check popup` byte-identical at 347 cells and `check forced_form` 75 cells carrying the six `|locale=en` renames §2's rule forces; all four sweeps are now declared through the runner and every count in §1.2 is re-measured. **R4 then left this epic on 2026-08-22 — see §9.4.** The gate is the guard and golden is the scout (§8), and a scout-side deliverable sitting inside a guard-side epic had put a three-hour CI round-trip in front of the epic's own acceptance: #1346 is now a standalone golden-facing ticket, #1339 stays as a gate-side finishing ticket with an offline verification, and one coupling this document had recorded as harmless — the gate's fixtures living under `test/golden_test/` — is ticketed on its own as #1361.** **`dev-2.7.0` was merged into `fix/1314-1328-chrome-overflow` on 2026-08-24, and the gate grew by 29 cells without anyone editing a sweep**: #1325 gave `dhcp_reservations` a `normalAbove: 369`, which both `CardNormalBandFamily` (one coordinate per threshold per tab × 26 locales, +26) and `ForcedCompactFloorFamily` (`selectableForms` reads that field, +3) enumerate from. Both `expectedCellCount` pins fired, which is what they are required rather than defaulted for (§4 of `sweep.dart`); the four baselines are re-captured at **card 1,943 · popup 347 · forced_form 78 · chrome 1,248 = 3,616 rows**, a purely additive diff of 29 new rows with none removed and none changed, verified `check`-identical on two runs minutes apart to prove #1321's now-relative lease fixture is byte-stable. The card suite's mutation table was re-executed against the merged code and its scope fixed (§9.3), §1.2 and §6 are re-measured against the merged tree (**5,310 in the whole gate, and all 87 above R3's 5,223 accounted for**), the density suite's own ledger is re-measured (row A 66 → 18, all of it R3's regrouping), and **F9 — #1348's one unrunnable mutation — was finally run**: reverting #1321's fixture fix is caught by 2 tests out of 1,362 and by no swept cell at all (§9.5). **#1364 then closed R5's one surviving mutation, and #1366 closed the two further shapes of it that closing turned up** (both 2026-08-24): a premise a family holds in `onCardSettled` is deletable in silence, so all three shapes are now values on `CardSweepCell` — `expectedDensity`, `widgetPremises` and `openWith` — checked by `CardOverflowFamily.onCellSettled` and pinned family-by-family in `families/dashboard_card_gate_test.dart`, whose oracle went 11 cases → 28. F11 is the one worth reading: an emptied hook left the popup sweep 80 of 80 green *and* `check popup` reporting 347 cells identical while 78 of them measured a tree another family already covers, which is the first coverage loss in this epic that the coverage baseline is structurally blind to. All four baselines stay byte-identical at 3,616 across both tickets — they change what the gate asserts, not what it measures (§9.5). **#1361 then removed the last coupling this document had recorded as harmless** (2026-08-24): the shared card fixtures and provider-override builders now live in `test/mocks/`, so no test outside `test/golden_test/` imports anything inside it — 19 real importers rather than the ticket's 15 and 12 files rather than 8, because `dev-2.7.0` added four more importers in the two days the ticket sat open. Suite and gate totals unchanged, all four baselines `check`-identical (§9.4). **#1349 then
took the framework's first surface outside the dashboard** (2026-08-24): two whole pages —
`dhcp` and `wifi_settings` — swept at 8 screen widths × 26 locales through one
parameterised family, 416 cells, a fifth baseline, and **the runner needed no change at
all** (§11.4). What the pilot was for was the number, and the number is **37.7ms per
cell** — neither of §10 Q5's two candidate profiles, ~6× a chrome cell and ~4.5× cheaper
than a golden full-page pump; **#1370 then measured 26 more pages and found 7.6–315.4ms,
median 27.4, so read 37.7 as those two pages' mean and not as a rate** (§11.6) — so
**these two pages graduate into the PR gate and pages do
not graduate as a class** (§11.3): the 43 remaining page-view files are 5m37s of pump CPU
— more than twice the whole gate's current wall clock — landing between 1.7× and 3.1× on it. The pilot also
found a real defect on its way in, at 320px and 601px in `ar`/`ru`, which golden CI
structurally cannot see because it sweeps 480 and 1280 where the card is clean (§8).
**#1377 then ran the first wave of the follow-up epic** (2026-08-26, §11.7): the five
page views whose fixture #1370 found already written enter the sweep, so the gate holds
**seven** pages and 1,456 page cells — and the wave found a second real defect on its
way in, `usp_single_port_tab.dart:30` over by up to 70px in 9 of 208 cells, fixed in the
widget before the case was declared, so `known_overflows.json` is still empty.

**#1378 then ran the second wave** (2026-08-26, §11.8): the nine reachable `instant_setup`
page views, **all nine of them now declared** — so the gate holds **sixteen** pages and
3,744 page cells, and the committed dataset is 7,360 rows. All nine arrived at zero. Two
defects came with them and only one is ours:
`pnp_setup_view.dart`'s four `late final` controllers threw `LateInitializationError` on
teardown from every phase but `WizardConfiguring` **in production** (fixed in the widget,
with an untagged regression test so `run_tests.sh` cannot skip it), while the ninth page was
blocked for a day by **ui_kit v2.40.1's `AppStepper`**, whose bar variant overflowed by
`stepCount × 4` at every width in every locale — 208 of the 208 cells that existed then, at
+12.0px. That one was a PR against `ui_kit_library` plus a bump here, so §8's graduation
rule kept the page out and a tripwire test held the arithmetic until it landed:
`linksys/privacyGUI-UI-kit#70` was fixed by `936c1da6` and released as **v2.40.2**, the
tripwire went red with an *empty incident list* — which is the signal it was written to
give — and `pnp_setup` was declared, swept and captured in the same commit that deleted it.
`known_overflows.json` is still empty.

**#1372 then closed the width list** (2026-08-26, §11.9): **1080 joins `kPageSweepWidths`
and nothing is cut**, so a page is 9 × 26 = **234** cells and the fifteen pages swept at
the time were **3,510** (**3,744** once `pnp_setup` joined them). The decision does not rest on #1368's 53 `screen1080` flags — the two sites in
this repo's own committed capture of such a run are a *loading* skeleton and an *edit-mode*
drop target, neither of which any of the five baselines has ever rendered at any width. It
rests on the geometry: before 1080, the widest content box the sweep ever laid a page out
in was 1681's **977px**, while the app grants 1192px below the pinch and 1856px at 2560px,
so every width in the list had been chosen for a narrow-side reason and a defect needing a
wide box was outside the sweep by construction. All 390 new cells are `clean`, and the
1,560-cell probe behind the decision (15 pages × 1080/1240/1920/2560 × 26 locales) found
nothing either — 1080 enters on coverage, with no find claimed for it.

**#1379 then ran the third wave** (2026-08-26, §11.11): the six entry surfaces a user meets
before there is a session — `home`, the three local-login pages, `menu` and
`auto_parent_first_login` — so the gate holds **twenty-two** pages and **5,148** page cells,
and the committed dataset is **8,764** rows. **No widget was touched**: all six arrived at
zero, which falsifies the ticket's own filed prediction that narrow-column login forms in 26
locales would overflow. Two findings came out of it instead of a fix. Five of the six pages
have **no reachable loading state**, so the blanket `forbids: [AppLoader]` is inert on them
and `requires` carries the whole premise — and two of those premises are conditional rows
with no widget type of their own, so they are pinned against the *scene* in
`page_surface_family_test.dart` rather than the case. And `usp_menu_view` came in **42.6%
cheaper** than #1370 measured it (40.1 → 23.0 ms/cell) because #1370 measured it with no
overrides, where two providers land in `AsyncError` and each cell pays for two throws: a
queued figure taken without a fixture reads *high*, so #1380 must treat that column as an
upper bound for the 13 rows whose fixture does not exist yet. `auto_parent_first_login_view`
is the roster's 45th file and its `AppLoader` **is** the content, which makes it the family's
one exemption from the loader rule — declared as the pinned set
`kPagesWhoseLoaderIsContent`, not as an omission, because an omission is
indistinguishable from the silent narrowing #1364/#1366 found three times.
`known_overflows.json` is still empty.

**#1380 then ran the fourth wave and closed the axis** (2026-08-27, §11.12): the
remaining **twenty-one** pages, so the gate held **43** pages and **10,062** page cells
(both moved at #1489, below), the committed dataset was **13,677** rows, and with the two
unreachable exclusions that is
**45 of 45 page views under `lib/page/` accounted for**. This wave is where the epic's
ordering shows up in its numbers. Waves 1–3 were *chosen* — the fixture already existed,
or a flow, or the entry surfaces — and needed **one** widget fix between the twenty pages
they added; wave 4 is the **remainder**, and needed **fourteen** — fourteen reported
coordinates, sixteen edits, 13 files, eleven of its twenty-one pages. So the per-page fix
rate of a wave is an artefact of when it ran,
and the last wave pays what the earlier ones deferred. Six kinds of defect came out of it
and **only two are locale defects**: at least seven of the fourteen break in `en`,
including the epic's largest single find (`usp_test_console_view.dart:1147`, 52 cells,
+109px, a hard-coded English dropdown), and two are the undeclared `AppResponsiveLayout` tablet arm
giving a 601px screen **narrower** columns than a 320px phone — the class §11.9's 1080
width was added for, found at the other end of the list. The 13 rows carrying a
fixture-less figure confirmed #1379's rule: **not one came in above its queued figure**,
and the mechanism is that an error path is work (`usp_menu_view` −42.6%) while a fixture is
content (`pnp_static_ip` +63%, the one exception and the rule's boundary). All four
inherited exclusion candidates **stay in**, each with a written verdict in
`page_roster.tsv`; `usp_sliver_dashboard_view`'s 315.4ms/cell was a cross-basis artefact
and reads **58.6**, so nothing had to absorb 66s of pump CPU. §11.12 carries the final
43-page distribution and supersedes every projection in §11.2, §11.3 and §11.6.
**#1371's deferred split decision was also taken — twice, and the second answer is one
suite.** On the 10-core laptop the page sweep measures **558s against a 145.2s floor**,
×4.01 on `--tags layout-gate`, so the file that hid *inside* the gate at fifteen pages now
**is** the gate there — 95% of its wall clock, on 1.07 of ten cores — and that reads as
four shards. Measured the same day on the **4-vCPU runner that actually blocks the PR**,
the same gate is **508s** with the page sweep alone for only its **last 53s**: two test
lanes instead of five (`numberOfProcessors ~/ 2`), both ~90% busy, so the ratio is **1.12**
and a perfect rebalance could recover ~50s against four shards' ~+87s. **The condition for
splitting is a lane count, not a page count**, so `kPageSweepSuiteCount` stays **1** and
the four shards wait for a matrix job that gives each one its own runner. §11.12 carries
the five-arm A/B, the runner's numbers and the three reasons. The same
measurement retired the epic's cost model as an *estimate*: a projection summed from
per-page figures is a **floor** — 336.1s modelled against 558s measured — because a page
in company costs between **0.45× and 4.47×** what it costs alone, bimodally, for reasons
#1380 measured and did not explain. `known_overflows.json` is **still** empty — four waves
and a pilot in, across every one of the 14,508 cells the sweep now holds, it has never held
an entry.

**#1489 then added 1,170 cells of coverage without adding a page** (2026-09-09), which
is why the two counts above stop being one number. `kStatisticsPageCase` swept tab 0 of a
three-tab page and its doc gave a reason for stopping there — the other tabs are behind a
`TabController` and would need a tap per cell — copied from `kWifiSettingsPageCase`, where
the same sentence sat. It is **false of the statistics page**: `UspStatisticsView` takes an
`initialTab` the app itself passes from `?tab=N`, so a cell can construct the page on tab 1
or tab 2 with no interaction at all. Eight of that page's twenty sections had therefore
never been laid out at any width in any locale, and four legend `Row`s inside them overflowed a
288px section in up to 26 locales — **35 red cells that appeared the instant two more cases
existed** (fixed in `lib/` under #1488, which is why this could land green).

**And then it was false where it was written, too.** The follow-up went back to
`kWifiSettingsPageCase` and `kPortForwardingPageCase` — the two remaining tabbed pages, and
the source of the pasted claim — expecting to confirm the limit there. Neither view took a
tab argument; that was the whole blocker, four lines each, not a second test axis. Both now
take an `initialTab` wired from `?tab=N` exactly as statistics does, which makes it a
deep-link capability rather than a test hook, and three more cases entered: the Advanced tab
of `wifi_settings` and the Range and Triggering tabs of `port_forwarding`. **702 cells, zero
incidents** — no `lib/` change needed, which is the answer to "how much red would this add to
a blocking gate" and an answer only obtainable by adding the cells.

So at that point the gate held **43 pages as 48 cases** and **11,232** page cells, the committed
dataset was **14,847** rows, and the roster held **45** rows of which **43** were swept:
`page_roster.tsv` keys on the page view *file*, so five more cases add no row, and its
`# tabs` block is where the five tabs' measured ms/cell figures live, because the register has
no column for a second case on one path. That block also carries the finding those figures
made: the inherited number is wrong by **+66% on `wifi_settings`** and by **−7% and +2% on
`port_forwarding`**, so the error has no fixed direction — it tracks how alike a page's tabs
are, which is exactly what a register keyed on the file cannot see.

The transferable finding is not about tabs. It is that **a limit inherited from another case
is a measurement nobody took** — and this one was pasted twice and wrong at both ends before
anyone tried it. The 234 green cells above it were honest the whole time; what they were
silent about was everything they did not cover.

**Two more cases have arrived since, both on pages already swept, and the counts above are
the #1489 snapshot rather than today's** (re-measured 2026-09-16 under #1554 §4). #1549 split
one firmware entry point into two views, so `firmware_ota` is a 44th swept page and a 49th
case. Then #1554 §4 added the family's **first second case for one page that is not a tab**:
`pnp_setup_firmware` sweeps `pnp_setup_view.dart` in the locked firmware stage #1553 gave the
setup wizard, a page-sized tree with no stepper and no fields, which the form case could not
be re-pointed at because it fails both of that case's lists. Both entered clean — **234 cells,
zero incidents** for the second, so `known_overflows.json` is still empty across all of it.

So the gate now holds **44 pages as 62 cases** and **14,508** page cells (#1636 added the
Wi-Fi page's third tab, +234), the committed dataset is **18,123** rows, and the roster holds **46** rows of which **44** are swept. Two
consequences of the second case are recorded where they bite rather than here: the roster's
`# second-state` block carries its measured ms/cell (**9.9**, against the row's 34.3 — a 3.5×
over-projection, the largest inheritance error this register has recorded, and larger than any
in the `# tabs` block above), and `kPagesWhoseLoaderIsContent` gained its second entry, because
a wizard telling the user not to unplug a router mid-flash is the same "the spinner is the
subject of the screen" argument `auto_parent_first_login` was exempted on.

**The first cell this gate has ever lost, and it is a correction** (#1367, 2026-08-25).
`forced_form.skeleton|variant=stats` measured a box production never produced:
`stats_panel` is the one card with no popup path at all (its `minColumns: 6` floors it at
288px, above `kPopupBelow`), so no width the grid chose put that skeleton under a popup
scope. #1367 then replaced the panel's row-wide skeleton with a per-tile one and left
`CardSkeleton.stats()` with no production caller, so the variant and its cell are gone:
**forced_form 78 → 77**, the dataset **4,032 → 4,031**, and the sweep's
`expectedCellCount` pin is what required this paragraph rather than allowing the row to
vanish. The panel's own loading and error branches are swept at the 288px box the grid
really gives it, in `usp_stats_panel_test.dart` — which is a `layout-gate` carrier (**46 →
47**) and deliberately not an `overflow` one, per §5's rule that the tag means a
registered sweep with a frozen baseline.

The three figures in that paragraph are `dev-2.7.0`'s own, and they are kept as #1367 wrote
them because that is the branch the change belongs to. On **this** branch, where #1380 had
already landed when the merge arrived on 2026-08-27, the same edit reads **forced_form 78 →
77**, the dataset **13,678 → 13,677** and the carrier count **48 → 49** — the arithmetic is
identical, the bases are not. Two things are worth taking from the pair. First, the cell
loss is the *smaller* consequence: 78 → 77 is a coordinate retired, but 48 → 49 is a new
carrier that arrived tagged `dashboard-card`, a name retired at #1336, and was enrolled only
because someone renamed it by hand — the fourth file to arrive that way, and the reason
`dart_test.yaml` keeps a carrier count at all. Second, this is the first time the committed
dataset has gone **down**, so §5's rule needs saying explicitly: a shrinking baseline is a
diff to be read exactly like a growing one, and `page.tsv`'s `no longer measured` verdict is
what distinguishes it from a sweep that stopped measuring.

**Ticket map.** R1 → #1336 ✅ · R2 → #1338 (parser) ✅, #1351 (retire the gate's dependency on the golden parser) ✅, #1340 (surface/collector) ✅ · R3 → #1342 (runner, proved on chrome) ✅, #1341 (ratchet) ✅, #1343 (main card sweep) ✅, #1344 (forced-form) ✅, #1345 (popup) ✅ · **R4 → gone; it left this epic on 2026-08-22 (§9.4)** — #1346 is a standalone golden-facing ticket, and #1339 (retire the golden framework's own parser) stays as a gate-side finishing ticket whose verification is offline rather than CI-bound (§3.5) · **R5 → #1348 (acceptance)** · **pilot → #1349** · plus **#1361**, the fixture-decoupling ticket §9.4 opened. Plus #1337, which has its own document rather than a section here: a byte-stable baseline capture, because R3's "compared cell-by-cell against a pre-port run" names a comparison without naming a mechanism, and 1,898 cells cannot be diffed by eye. **#1337 is implemented and its four baselines are captured at `4fb1ac5e-dirty`** (that sha plus #1337 itself — a baseline cannot name the commit containing it; `chrome` was re-captured at `785c6f67-dirty` when #1356 took the action count out of its cell ids and unified the locale spelling, a pure rename proved row-for-row) — see [overflow_baselines.md](overflow_baselines.md); R3 and R5 both consume `./tool/overflow_baseline.sh check`.

**Two steps this document did not have (added 2026-08-21).** R1–R3 as written verify that each port matches its own baseline, which is necessary and not sufficient: a refactor that makes 3,800 cells run faster and quieter while measuring less satisfies all of it. So **R5 (#1348)** re-runs the card suite's existing mutation table against the ported code and adds one *executed* mutation per framework invariant — the precedent being that table's own row 1, where a real defect was killed by 26 of 26 `network_health` tab-0 cases while the main width sweep, the largest thing in the file, saw nothing (§9.3, which also records which of that table's counts no longer reconcile). And the **pilot (#1349)** is now ticketed inside the epic rather than deferred past it, gated on R5, with §10 Q5 as its deliverable.

## Purpose

The #1183 overflow gate grew into two independent frameworks that measure the
same thing. `test/page/dashboard/cards/dashboard_card_overflow_test.dart` (the
card sweep) and `test/page/shell/page_chrome_overflow_test.dart` (the chrome
sweep, #1314/#1328) share exactly one file — `test/util/overflow_probe.dart` —
and re-invent twelve other things between them. (Written of the pre-refactor
tree. Since #1338/#1340 the shared spine is three files under `test/layout_gate/`,
still reached through that path, which is now a re-export; the parser, the
collector and the surface have left the re-invented list. Since #1341/#1342 it is
six — `incident`, `collector`, `surface`, `locale_tag`, `ratchet`, `sweep` — plus
`families/`, and the chrome sweep reaches all of them rather than one.) A third path,
`test/golden_test/golden_framework/golden_runner.dart`, parses the same overflow
string a third way and then discards its own verdict.

This document records the alignment that established which differences are
essential and which are accidental, the architecture that absorbs the accidental
set, and the migration order that gets there without a red intermediate state.

**It is a refactor, not a feature.** Nothing here adds a surface to the gate. The
pages pilot depends on it and is deliberately sequenced after it (§9), because
adding a third family to two frameworks would produce three.

**Companion documents**

| Document | Role |
|---|---|
| [overflow_baselines.md](overflow_baselines.md) | **#1337, landed.** The mechanism R3 and R5 compare against: `./tool/overflow_baseline.sh check <sweep>`. Baselines for the four dashboard-and-chrome sweeps are captured at `4fb1ac5e-dirty`, before any port — `chrome` re-captured at `785c6f67-dirty` for #1356's cell-id fixes, all four re-captured at `25d1b8ed-dirty` for the `dev-2.7.0` merge, and a fifth (`page`, 416 cells) captured at `69079cb0-dirty` for #1349. Also **`render <sweep>`**, which reads a committed baseline into an MD/HTML coverage report without running anything — the only report that works for all five sweeps, since §5's card report is card-shaped — and **`shoot <sweep> <pattern>`**, which photographs cells and links them into a report of its own run — by cell-id pattern, the only way to see what a cell the gate calls `clean` actually renders as, or as `shoot <sweep> failed`, exactly the cells that run failed (§7). |
| [../dashboard/dashboard_density_design.md](../dashboard/dashboard_density_design.md) | How the card family's 560 → 27 → 0 allowlist was eliminated; the measurements the card axes rest on. |
| [../dashboard/dashboard_framework_overflow_investigation.md](../dashboard/dashboard_framework_overflow_investigation.md) | How a declared spec constraint becomes a real `BoxConstraints`. |
| [overflow_gate_usage.md](overflow_gate_usage.md) | **The operator's guide.** Nothing on this page is needed to find an overflow — send anyone whose first question is "how do I run it" there instead of here. |
| [../../.claude/skills/layout-gate/SKILL.md](../../.claude/skills/layout-gate/SKILL.md) | How to operate and extend the gate today — triage, allowlist, new card, new probe. Renamed from `dashboard-overflow-gate` 2026-08-25 (§10 open question 3). Its "adding a new probe" section is superseded by §3 here once R3 lands. |

---

## 1. What exists today

### 1.1 The two frameworks, aligned

| Aspect | Card sweep (#1183) | Chrome sweep (#1314/#1328) | Verdict |
|---|---|---|---|
| cell↔test mapping | 1 cell = 1 `testWidgets` | 1 test = N cells (inner loop over locale × mode) | accidental |
| Axis source | derived from grid geometry (`narrowestRealizationOf`) | hand-written width list | **essential** |
| Monotonicity in width | yes — narrowest realization is the worst case | no — the failure band is 601–767px | **essential** |
| Host construction | shared `buildDashboardCardApp` in a probe util | private `_topBarHost` / `_headerHost` in the suite | **essential** |
| Fresh render tree | one test per cell | `ValueKey(cellKey)` on the host root | accidental |
| Overflow collection | `probeCardOverflow` → `runWithOverflowCollection` | `collectOverflow` directly | accidental |
| Surface set (`setSurfaceSize` + `view.physicalSize` + `devicePixelRatio`) | inside the probe, 2 sites | hand-copied **7** times in the suite | accidental — **closed at #1340**: one `setLayoutSurface` |
| Surface reset | none | `_resetSurfaceAfter` teardown | accidental (the second was right) — **closed at #1340**: the primitive registers the teardown itself, so the card path resets too |
| Tolerance | `const _tolerancePx = kOverflowTolerancePx` | inline `> kOverflowTolerancePx` | accidental |
| Locale filter | `_targetLocales` + `--dart-define=LOCALE` | always all 26 | accidental |
| Ratchet | `known_overflows.json` + dead-exemption detection | none | accidental — **re-keyed on `file:line` at #1341**, **bounded by `maxOverflowPx` at #1356's review** (`test/layout_gate/ratchet.dart`); dead-entry detection is now one `tearDownAll` verdict over the whole run, suppressed when the run was filtered (§5 contract 4) |
| Report | `OverflowReportItem` → MD/HTML/PNG dumps | none | accidental |
| Failure surface | `fail()` per cell with a remediation paragraph | aggregated `failures` list + `expect(isEmpty, reason:)` | accidental (the second reads better for locale-driven defects) |
| Localizations access | not needed (`find.textContaining` on markers) | `localizationsByTag` preloaded in `setUpAll` | accidental |
| Readability assertions | 7 separate suites | inline in the same file | accidental |
| Tag | `layout-gate` + `overflow` | `layout-gate` + `overflow` | same |

Fifteen differences; three are essential.

**Four of the accidental rows are closed as of 2026-08-21** — the parser (#1338),
the surface set and the surface reset (#1340) and the ratchet key (#1341). The
table is kept as the diagnosis the epic was scoped from rather than rewritten to
the current tree; each row now says where it landed.

**A sixteenth difference surfaced at review and is closed too (#1356): the two
families spelled one locale two ways.** The three card sweeps each defined
`zh_TW` privately; the chrome sweep called `Locale.toLanguageTag()` and got
`zh-TW`. It is not on the table above because it is not visible from either suite
— each was self-consistent — and it took the committed datasets sitting next to
each other to show. It matters twice: the four baselines are grepped by hand
(`overflow_baselines.md` §2), and the ratchet matches the tag a sweep hands it
against locale lists a human wrote, so once #1342 puts the chrome sweep on the
runner a `zh-TW` would silently match no entry and read as "not deferred". Now
`localeTag()` in `test/layout_gate/locale_tag.dart`, imported by all four — and by
`sweep.dart`, which reaches it rather than `Locale.toLanguageTag()` for exactly
this reason. `sweep_test.dart` pins the `zh_TW` spelling so that "simplifying" it
back is a red test rather than a silent re-key of 8,764 rows.

```
  dashboard_card_overflow_test.dart      page_chrome_overflow_test.dart      golden_runner.dart
  844 lines · 1898 sweep cells           707 lines · ~1468 pumps             31 golden configs
  (1041 at #1343 → 496 after)            (721 at #1342 → 418 after)
  ═══════════════════════════════        ═══════════════════════════         ══════════════════
  locale   --dart-define filter          locale   all 26, always             locale   CI-injected
  tolerance  const _tolerancePx          tolerance  inline                   tolerance  NONE
  ratchet    known_overflows.json        ratchet    –                        ratchet    –
  report     OverflowReportItem→MD/HTML  report     –                        report     overflow_warnings.json
  fresh tree 1 cell = 1 test             fresh tree ValueKey(cellKey)        fresh tree n/a
  surface    inside probeCardOverflow    surface    3 lines × 7 copies       surface    golden device
  host       buildDashboardCardApp       host       _topBarHost/_headerHost  host       ShellType
  axes       card × span × tab × locale  axes       width × locale × mode    axes       device × locale
        │                                        │                                    │
        └────────────┬───────────────────────────┘                                    │
                     ▼                                                                ▼
        ┌────────────────────────────┐                          ┌──────────────────────────────┐
        │ test/util/overflow_probe   │                          │ golden_framework/            │
        │ worst side                 │  ◄── the only sharing    │ overflow_diagnostics         │
        │ tolerance 2.0px            │                          │ first side · no tolerance    │
        │ unparseable → ∞ (loud)     │                          │ + file:line  ◄── UNIQUE      │
        └────────────────────────────┘                          └──────────────────────────────┘
                                                                               │
                                                       pass/fail discarded (:373–391 `return;`) — correct
                                                       file:line survives into the report rows, at
                                                       combine_results.dart:181 — since #1197, NOT lost
                                                       what stays screen-keyed is golden CI's collector
```

**The chrome column is now history, as of #1342.** Six of its rows moved to the
framework and the file is 721 → 419 lines — the diagram's `707` was measured at
`c4070eb9`, before #1351 and #1356 added to the file: `tolerance inline` and
`fresh tree ValueKey(cellKey)` and `surface 3 lines × 7 copies` are
`runOverflowSweep`'s, `host` and `axes` moved to
`families/page_chrome_family.dart`, and `locale all 26, always` is now the runner's
inner loop rather than a hand-written pair of nested `for`s. What remains in the
suite is the seven tests whose oracle is not "did a `RenderFlex` overflow" — the
readability assertions the sweep cannot make.

**The card column is history too, as of #1343**, and it took two files rather
than one. `1,041 → 496` lines in the suite, with the sweep's declaration now three
`runOverflowSweep` calls; the enumeration and the per-cell verdict moved to
`families/dashboard_card_family.dart` (435 lines, **three** families — the dataset
already keyed `card.width` / `card.normal_band` / `card.profile` separately, and
`family.name` *is* that key), and everything the runner has no opinion about moved
to `families/dashboard_card_gate.dart` (528 lines): the ratchet consult, the
report row, the PNG pair, the coverage counters and the failure prose. Ten of the
table's rows are that file — `Ratchet`, `Report`, `Locale filter`, `Tolerance`,
`Failure surface`, `cell↔test mapping`, `Fresh render tree`, `Overflow
collection`, `Surface set`, `Surface reset` — which is why the card port was
sequenced last and alone.

**The golden column changed in exactly one row, at #1339: its parser.** Everything
else about it — no tolerance, no ratchet, pass/fail discarded, one report file
appended per suite — is by design and untouched, because it is a scout and not a
gate. What went is the *second reading of the string*: the box on the right of the
diagram above no longer exists, `golden_runner.dart` calls the box on the left, and
what is left in its place (`golden_framework/overflow_record.dart`) decides the
record's shape and parses nothing. So "the only sharing" in that diagram is now the
whole of the parse, and the diagram's `+ file:line ◄── UNIQUE` has been true of the
left box since #1338.

The swap kept the golden report byte-identical except where it was meant not to.
Two differences, both attributed: a two-sided overflow now reports its **worst**
side rather than its first (the reason the merge happened at all — a 41px right
overflow was being recorded as 0.5px bottom), and a sub-pixel amount in exponent
form now parses instead of being dropped. Verified offline against a real captured
report, `test/fixtures/golden_overflow_warnings.json` — 16 records over 6 dumps, all
unchanged — with the two-sided case pinned separately against a live SDK string,
since no record in the corpus names two sides. Byte-identity was deliberately not
the criterion: §3.5's rule is that every difference is attributable, and an
unattributable one is a defect.

### 1.2 The measured cost model

Measured on this branch 2026-08-20, every row re-measured 2026-08-21, again
2026-08-22 after #1343, again the same day after #1344/#1345, once more the same
day for **#1348's acceptance**, again on **2026-08-24 at the `dev-2.7.0` merge**, and
every row once more the same day for **#1349's page pilot** (§11) — the table below is
that last run, and the parenthesised figures are what each row read before it. The last
two rows are newer: they are **#1382's** run on 2026-08-25 (§11.5), measured both before
and after that change, which is how the +3 / +25 they had already drifted was found.
**Every row re-measured twice more on 2026-08-26** — for #1377's wave 1 (§11.7) and then
for #1378's wave 2 (§11.8), five and then eight more pages in the page sweep, so the page
row and the four totals below it moved both times. **The last five rows were then
re-measured a third time the same day for #1379's wave 3** (§11.11), six more pages: the
figures below are wave 3's and the parenthesised ones read `pre-#1379`, `pre-#1378` and
`pre-#1377` behind that. The four card/chrome/popup/forced-form rows were *not*
re-measured for wave 3 — a wave that only appends to `kPageSurfaceCases` cannot move
them, which is the same claim `check` proves byte-for-byte on their four datasets.

**The last two rows were re-measured once more the same day for #1371** (§11.10), which
adds 20 tests and no cell: the page-sweep register. Its cost is inside the session noise
and reads *negative* on the wall clock in both selections — the gate's own CPU went
354.70s against the 356.78s/362.81s the same selection took at 1,652 tests — so the two
clocks below are current figures, not a +20 delta. **The first attempt at this pair was
thrown away rather than published**: a FortiClient scan took 66% of a core mid-run and
the gate came out at 242.01s, *slower than the whole PR gate that contains it* (226.56s),
which is impossible on a quiet box and is the cheapest contention check this table has.

**That contention check is now retired, and #1379 is where it stopped working** (§11.11's
Counts). Wave 3's pair reads **3m45s / 3m54s** on the gate against **3m27s / 3m32s** on
the whole suite that contains it — the same inversion, on a quiet box, reproduced by the
committed figures one row above it (3m21s vs 3m00s at wave 2). The mechanism is the page
sweep becoming the long pole: `--tags layout-gate` loads all 328 suites and then leaves
most workers idle behind the page file's ~113s serial block, while the untagged run fills
those same workers with the other 4,000 tests, so the subset's *wall clock* can exceed the
superset's without any of its work being slower. The inversion first appeared when
`pnp_setup` landed — before it the pair read 2m49s vs 3m02s, the right way round — so the
heuristic was true only while the page suite was small. Use the two clocks' **CPU**
columns for a contention check instead (392.96s gate against 400.18s suite here, which is
the containment the wall clock no longer shows), and read §11.10's ceiling for the reason
this matters rather than being a curiosity.

**#1380 re-measured every row and the table's shape changed, not just its numbers**
(§11.12). Twenty-one more pages doubles the page sweep's cells and multiplies its clock by
**4.9** — 1m53s to 9m13s — and it takes the two totals with it: the gate goes 3m45s →
9m34s and `./run_tests.sh` 3m27s → 9m40s. Three readings are worth taking off this table
rather than out of §11.12:

- **Run by itself, the page sweep is 95% of the whole PR gate's wall clock** (558.25s of
  586.15s, shell) and the gate's long pole outright. The two totals are within 6s of each
  other and of the page file itself, because everything else in either selection finishes
  while the page file is still running: with the page suite moved aside the same two arms
  read **2m17s** (1,573 tests) and **3m09s** (5,566 tests).
- **The per-cell column stopped agreeing with the roster, and that is the finding.** This
  column is always the whole file's clock ÷ its cells, so it is an *in-situ* figure. At 22
  pages it read 21.9ms against a 22.4ms roster median — near-identical, which is why the
  epic's additive cost model looked sound. At 43 pages it reads **55.0ms** against a
  **21.5ms** median: the model is a floor, not an estimate (§11.12).
- **The inversion above is gone, because the long pole is now in both selections.** Wave
  3's oddity was the gate's wall clock exceeding the suite that contains it; at 43 pages
  the containment reads the right way round again (9m34s inside 9m40s) for the same reason
  it broke — one serial block dominating both. So the retired heuristic is not restored;
  it is simply not being contradicted this wave. Keep using the CPU columns: 553.68s gate
  against 580.48s suite.

| Suite | `flutter test` tests | Pumped cells | Wall clock | Per cell |
|---|---|---|---|---|
| Card sweep (one file) | **102** (99 pre-merge, 1,921 pre-#1343) | 1,924 | 17s (**21s** wall) | **8.8ms** |
| Chrome sweep (one file) | **57** (31 pre-#1342) | ~1,468 | 9s (**14s** wall) | **6.1ms** |
| Popup sweep (one file) | **80** (354 pre-#1345) | 347 | 4s (**8s** wall) | — |
| Forced-form sweep (one file) | **37** (38 pre-#1367, 37 pre-merge, 80 pre-#1344) | 77 | 1s (**6s** wall) | — |
| **Page sweep (one file, new at #1349)** | **643** after #1636's tab case (+10; not re-clocked) — **633** measured after all of #1602 — 610 cell tests (61 cases x 10) and **23** readability guards. Its completion-pair half read **551**, and that reading is what found the drift: adding +20 to the row's previous **528** predicts 548, so the 528 had been three short since the guards grew and the arithmetic inherited it. Measure this cell, do not add to it. 528 since #1554's second pair (518, then 508 since #1549), **498** since #1489, **448** when this row's clock was taken (222 pre-#1380, 162 pre-#1379, 152 pre-`pnp_setup`, 137 pre-#1372, 65 pre-#1378, 19 pre-#1377) | 14,274 since #1602, 11,934 since #1554, 11,232 since #1489, 10,062 clocked + 845 guard pumps | **9m13s** (**9m18s** wall) — median of three consecutive runs, {8m54s, 9m18s, 10m15s} shell clock, an 81s spread, so read the per-cell figure and not the difference (1m53s / 1m58s pre-#1380) | **55.0ms** (21.9ms pre-#1380 and pre-#1379, 24.8ms at fifteen, 23.1ms pre-#1372, 27.5ms pre-#1378; 33–38ms over the pilot's two alone) |
| The five overflow sweeps (5 files, named) | **804** since #1554's second pair (794, then 784 since #1549), **774** since #1489, **724** clocked (725 pre-#1367, 499 pre-#1380, 439 pre-#1379, 429 pre-`pnp_setup`, 414 pre-#1372, 342 pre-#1378, 296 pre-#1377, 277 pre-#1349, 273 pre-merge) | 15,549 rows † (13,677 clocked) | **8m17s** (**8m22s** wall) — 2m11s / 2m17s pre-#1380 | — |
| The same five via `--tags overflow` | **804** since #1554, **724** clocked | 15,549 rows † (13,677 clocked) | **9m23s** (**9m40s** wall) — 3m14s / 3m32s pre-#1380; the tag's own cost is the 77s gap, was 63s | — |
| Whole `layout-gate` family (50 files since #1488; 49 when this row was measured) | **2,061** (2,041 pre-#1367; 1,764 pre-#1380; 1,685 pre-#1379; 1,672 pre-`pnp_setup`; 1,652 pre-#1371; 1,636 pre-#1372; 1,543 pre-#1378; 1,482 pre-#1377; 1,476 pre-#1370; 1,443 measured pre-#1382 where this row read 1,440 — see below; 1,428 pre-#1339, 1,414 pre-`shoot`, 1,379 pre-#1349, 1,368 after #1364, 1,362 at the merge, 1,299 pre-merge) | > 13,847 | **9m34s / 9m43s** wall (3m45s / 3m54s pre-#1380, 3m21s / 3m29s pre-#1379, 2m49s / 2m57s pre-`pnp_setup`, 2m44s / 2m53s pre-#1371, 2m13s / 2m21s pre-#1372, 2m21s / 2m30s pre-#1378, 2m10s / 2m19s pre-#1377, 2m07s pre-#1370, 2m06s pre-#1382, 2m12s pre-#1339, 1m52s pre-#1349) | — |
| Whole PR gate (`./run_tests.sh`) | **6,063** (6,034 pre-#1367; 5,757 pre-#1380; 5,678 pre-#1379; 5,666 pre-`pnp_setup`; 5,646 pre-#1371; 5,630 pre-#1372; 5,530 pre-#1378; 5,469 pre-#1377; 5,463 pre-#1370; 5,430 measured pre-#1382 where this row read 5,405 — see below; 5,410 pre-#1339 — *down* 5; 5,384 before `shoot`, 5,362 before the baseline reporter, 5,343 same session with the page suite moved aside, 5,327 pre-#1349, 5,316 after #1364, 5,310 at the merge, 5,223 pre-merge) | — | **9m40s / 9m46s** wall (3m27s / 3m32s pre-#1380, 3m00s / 3m08s pre-#1379, 3m02s / 3m08s pre-`pnp_setup`, 3m13s / 3m20s pre-#1371, 3m02s / 3m08s pre-#1372, 3m19s / 3m25s pre-#1378 where 5,530 reproduced on two runs, 2m51s / 2m58s pre-#1377, 3m13s pre-#1370, 2m49s pre-#1382, 2m52s pre-#1339) | — |
| Full-page golden (for contrast) | 6 | 6 | ~1s | ~170ms |

The last two rows moved at the 2026-08-27 `dev-2.7.0` merge without a sweep being
touched, and the arithmetic is worth keeping because it is the first time this table
subtracted: #1367 removed one forced-form coordinate (−1) and brought
`usp_stats_panel_test.dart` (+21, a new `layout-gate` carrier), and #1376 brought
`dhcp_reservation_identifier_test.dart` (+8, not tagged) **and one more test inside
`port_forwarding_rule_identifier_test.dart`** (10 → 11, also untagged). So
2,041 − 1 + 21 = **2,061** and 6,034 − 1 + 21 + 8 + 1 = **6,063** — and the reason both were
measured rather than left as the arithmetic is that the first draft of this paragraph stopped
at the two *new* files and predicted 6,062. A merge edits test files as well as adding them,
and `git status`'s `A` lines are the only ones easy to count.

**Both clocks in those two rows are pre-merge and are kept, and the run that confirmed the
counts is why.** Measured back to back on the merged tree: the gate 2,061 green in **1081s**
wall / 672s user / **552s sys**, the suite 6,063 green in **962s** wall / 702s user / 506s
sys. The counts are exact; the clocks are nearly double the 9m34s / 9m40s above at
comparable user CPU, which is a box under memory and IO pressure rather than a gate that got
slower — half a run's wall clock spent in the kernel says so. It also **inverts the
containment** §1.2 and the usage guide both read as reassuring: the gate measured *longer*
than the suite that contains it, on 30s less user CPU. So the rule the usage guide already
states is the one that survives contact — compare user CPU, not wall clock — and a wall
clock in this table is only comparable to another taken on the same box in the same state.

† **Dataset rows, not sweep cells**, and the two differ by design. The table above quotes
the dataset as it stood when each clock was taken (13,677, pre-#1489); the totals in this
footnote are current. The five committed
baselines hold 1,943 + 347 + 77 + 1,248 + 11,934 = **15,549** rows (15,315 pre-#1554's second pair, 14,847 pre-#1549,
13,677 pre-#1489, 13,678 pre-#1367, 8,764 pre-#1380), of
which the *sweeps* pump 14,125 and **20 are hand-written guards that pump a real card and
record their coordinate
anyway** — `card.tab_registry` (6), `card.single_view` (12), `card.profile_data` (1) and
`popup.exempt` (1). Each is in the dataset for the same stated reason, and it is the
reason this column is rows: they are what decides how much the sweeps cover (which tabs
are registered, whether an untabbed card really is untabbed, whether the profile's data
reached the tree, whether the one card exempted from the popup sweeps still deserves to
be). A port that dropped one would diff clean while taking a guard with it. The page
sweep adds no guard *of this kind* — its premise is a *value* on the case, pinned by an
oracle outside the `overflow` tag (§11.4), which is the #1364/#1366 shape rather than
this footnote's. Its hand-written tests — one at #1349, a second at #1377 — are
**readability** guards (§7), and they deliberately name no cell: they never install the
collector, so the `page` baseline is exactly 16 × 234 and the 20 above stays 20.

**Only the gate row moved for the baseline reporter** (`overflow_baseline.sh render`,
[overflow_baselines.md](overflow_baselines.md) §1): +22 tests in
`test/test_scripts/overflow_baseline_test.dart`, which is a plain script test —
strings in, strings out, no binding and no pump. So `--tags overflow` stays **296**,
`layout-gate` was unmoved by it at **1,414**, every cell count is untouched, and the
clock column is left as the quiet-session figures above rather than replaced by the
3m04s the verifying run measured under contention. A reporter that reads a committed
dataset cannot change what the gate measures; if any row but the last one had moved,
that would have been the finding.

**`shoot` then moved the gate and PR-gate rows and nothing else** (measured
2026-08-25): 1,414 → **1,428** and 5,384 → **5,410**. The gate's +14 is all in
`test/layout_gate/sweep_test.dart`, which carries `layout-gate` and not `overflow`:
twelve cases with the dump itself (7 in `83e90159`, 5 in `58a0b245`) and two with the
manifest's commit stamp. The suite's +26 is those plus twelve script-test cases in
`test/test_scripts/overflow_baseline_test.dart` (7 + 1 with the dump, 4 with the stamp),
which is untagged. Worth stating because the epic record carried the gate as **1,419 by
arithmetic** for a day and it should have read 1,426 — the estimate added one of the two
`shoot` commits and missed the other, while the suite's arithmetic over the same commits
was right. Both are now measured. `--tags overflow` stays **296** and all five baselines
stay identical: a dump that is off by default cannot change what a sweep enumerates, and
a `failed` shoot reproduced all 4,032 rows to prove it.

**#1339 is the first entry that moves the PR-gate row *down*** (measured
2026-08-25): the gate goes 1,428 → **1,440** while the suite goes 5,410 → **5,405**.
Deleting a parser deletes its oracle, and the deleted oracle was larger than what
replaced it: `+12 −27 +10`. The **+12** is `overflow_probe_test.dart`, which carries
`layout-gate` — so all of the gate's gain and none of its loss lands there, which is
why the two rows move in opposite directions. The **−27** and **+10** are both in
`test/test_scripts/`, which is untagged. Read the sign, not the size: a suite count
that falls is normally the shape of lost coverage, and here it is the shape of a
duplicate that no longer needs pinning twice — the 27 are accounted for one by one
in §3.5, and `--tags overflow` stays **296** with all five baselines identical
because nothing a sweep enumerates was touched.

**#1382 moved both rows by the same +33, and found them already stale by +3 / +25**
(measured 2026-08-25). The ticket said *re-measure, do not copy* the figures it quoted,
and that instruction paid: measured on `6f8ce5ed` **before touching anything**, the gate
read **1,443** and the suite **5,430**, where this table said 1,440 and 5,405. The drift
is two commits that landed after the #1349 run and reconciles exactly, which is the only
reason it is worth a paragraph rather than a silent overwrite:

| Commit | Test declarations added | `layout-gate` | Suite |
|---|---|---|---|
| `a41243fa` (report write order) | +21 −1 in `test/test_scripts/overflow_details_test.dart`, +1 in `overflow_record_test.dart` | +0 | **+21** |
| `51a8bc71` (three advisory paths) | +1 each in `ratchet_test.dart`, `sweep_test.dart`, `util/overflow_probe_test.dart` — and +1 in `test/test_scripts/overflow_details_test.dart` | **+3** | **+4** |
| | | **+3** | **+25** |

Both columns land on the measured drift with nothing left over. The rule that makes it
readable is the one §3.5 states for baselines and it holds for counts too: a test file
under `test/test_scripts/` is untagged, so it moves the suite and not the gate — the
gate's whole +3 is three files that carry `layout-gate`.

Then #1382's own contribution: 1,443 → **1,476** and 5,430 → **5,463**, +33 on both,
all of it `test/layout_gate/page_roster_test.dart`. Both rows moving by the same amount
is the expected shape for a new `layout-gate` carrier, because the tag is not excluded
from `./run_tests.sh` — a new gate file that moved only one of these two rows would be a
finding about the other. **The clock did not move and this row's clock should not be read
as if it did**: the oracle's own file reports `00:00` on `flutter test`'s clock, and the
gate measured *faster* after the change than before it (2m20s → 2m07s wall) purely
because the earlier run shared the machine. One directory walk, 45 `readAsLinesSync`
calls for the join and 45 `existsSync` checks cannot be timed against a 4,300-cell
sweep. The spread measured across this session's runs is the reason to say so out
loud: the gate 2m07s–2m27s wall and the PR gate 2m59s–3m13s, all four of them *after*
the change, so the noise floor is ±14s — an order of magnitude more than the whole
oracle. Read this row's test count; the clock column is context. `--tags overflow`
stays **296**, all five baselines stay byte-identical, and no cell count moves: the
roster records what the gate covers and pumps nothing.

**#1370 moved both rows by the same +6, and the first figure published for it was
wrong** (measured 2026-08-25). 1,476 → **1,482** and 5,463 → **5,469**, and it
reconciles by declaration:

| File | Test declarations | `layout-gate` | Suite |
|---|---|---|---|
| `test/layout_gate/page_roster_test.dart` | 33 → **39**, i.e. +9 −3 (three of the removals are renames of a narrowed rule, six are new) | **+6** | **+6** |
| `test/layout_gate/families/page_surface_family_test.dart` | 12 → **12**: one test renamed and its assertion changed from golden CI's "two coordinates" to `containsAll([320, 480, 1241, 1280])` | +0 | +0 |
| | | **+6** | **+6** |

Both rows moving by the same +6 is the expected shape again, for the same reason as
#1382: both changed files carry `layout-gate` and neither is under
`test/test_scripts/`. **The reason this paragraph exists is the error, not the
delta.** The gate figure first written for #1370 was **1,476** — #1382's
post-landing number, carried forward on the assumption that an inventory ticket
whose output is a `.tsv` and a doc could not have added tests. It added six, in the
parser oracle, because narrowing a rule needs more cases than the rule it replaced.
This is the same lesson as the +3 / +25 drift above, one ticket later and with the
stale number authored here rather than inherited: **re-measure both rows in the
session that edits this table.** The suite row was measured **twice in the same
session and reproduced 5,469 both times** (test clock 2m51s and 2m52s, wall 2m58s) —
which is the check worth copying, because a count that reproduces is the only kind
that can be reconciled against a declaration diff. `--tags overflow` stays **296**, all five baselines
stay byte-identical, and no cell count moves — #1370's 9,360-cell sweep ran on a
scratch branch that is deleted by design (§11.6).

**The whole table moved at #1343, and only the test-count column.** The pumped
cells are unchanged — 1,898 in the card sweep, `check card` identical at 1,917
dataset rows — which is the entire claim a port is signed off against. Per-cell
cost is unchanged too, at the top of the band it already occupied: the runner
pumps the same host at the same surface, and a loop over 26 locales inside one
`testWidgets` costs what 26 `testWidgets` did. The four sweeps were then **590**
(`99 + 354 + 80 + 57`), the family **1,615** across **41** files (the forty-first
being `families/dashboard_card_gate_test.dart`, the gate's own oracle, `layout-gate`
and deliberately not `overflow`), and the gate **5,539** — which is
`7,339 − 1,921 + 99 + 11 + 11` exactly: the card suite's regrouping, plus 11 new
cases in `sweep_test.dart` for the judge hook and the three-way count decision, plus
the gate oracle's 11.

**#1344 and #1345 moved the same column and nothing else, and this time not even
the oracles.** Popup goes **354 → 80** and forced-form **80 → 37**, so the four
sweeps read **273** (`99 + 80 + 37 + 57`), the family **1,298** and the gate
**5,222** — each exactly 317 lower, with no new test written anywhere: both ports
are pure regrouping over an unchanged runner. The cells are unchanged at 347 and 75,
which is what the two ports are signed off against (`./tool/overflow_baseline.sh
check popup forced_form`); `popup` is byte-identical and `forced_form` differs in
exactly the six ids §2's locale rule renames. The two `--tags overflow` clocks read
higher than #1343's despite less work, which is the noise the paragraph below warns
about: almost all of that time is compiling the 313 files the tag then skips.

**#1348 re-measured all four clock rows and found the test counts stationary and
one claim in this section wrong.** Stationary: the four sweeps are still
`99 + 80 + 57 + 37 = 273` per file, and all four baselines are byte-identical at the
R3 tip — card 1,917, popup 347, forced-form 75, chrome 1,248, **3,587 dataset rows**,
`./tool/overflow_baseline.sh check` exit 0. The family reads **1,299** and the gate
**5,223**, each exactly one higher than #1345's, and the one is named: the
tolerance-boundary case R5 wrote (§9.3). So the whole of R3 reconciles with no
residue — `7,339 − 1,822 + 22 − 274 − 43 + 1 = 5,223`, where the four terms after
the subtraction are the three ports' regroupings and the oracle cases each of them
needed.

**The `dev-2.7.0` merge moved five rows, and all 87 tests it added are named.** The
gate goes **5,223 → 5,310**, and the arithmetic closes with no residue:
`+71` in six new suites (`usp_node_detail_backhaul_overflow_test` 25,
`usp_device_detail_speed_card_overflow_test` 20, `usp_dhcp_reservations_density_test`
14, `static_route_dialog_test` 6, `di_test` 3,
`dashboard_card_semantics_absorption_test` 3), `+12` net across five existing
suites, and `+4` in the sweeps themselves — card `99 → 102`, forced-form `37 → 38`.
Those last four are the only ones this epic owns, and three of them are #1321
arriving: **one** new `card.normal_band` coordinate (`dhcp_reservations`'s threshold,
+26 cells) and **two** hand-written fixture-freshness tests. The forced-form `+1` is
`selectableForms` reading the same field. Nothing was written for the merge.

**#1364 and #1366 then added 17 tests and moved nothing else** — `5,310 → 5,316 → 5,327`,
and the family `1,362 → 1,368 → 1,379`. All 17 are oracle cases in
`families/dashboard_card_gate_test.dart` (**11 → 17 → 28**), and the four sweep rows are
stationary at `102 + 80 + 38 + 57 = 277` with all four baselines byte-identical at 3,616.
That split is the whole shape of both tickets: they move a premise out of a hook body and
into a value the framework checks, so the assertions grow and the measurements do not
(§9.5).

**The two new card-file tests are the entire defence of the fixture they guard**, and
F9 is what measured that (§9.5): they are the only two tests in 1,362 that notice
#1321's fix being reverted. A sweep cannot see it, because a stale lease renders
*less* text and narrower never overflows.

**#1349 added 35 tests and a fifth sweep, and the split is 19 / 16 by the same rule.**
The gate goes **5,327 → 5,362**, the family **1,379 → 1,414** and the sweeps
**277 → 296** — `+35` in all three, so the whole ticket is two new files and no test
moved anywhere else. **19** in the new
`test/page/_shared/page_surface_overflow_test.dart` (16 coordinate tests — 8 widths × 2
pages — one `cell count` pin per family, which `runOverflowSweep` requires, and the
readability guard of §7, which pumps 52 trees and names no cell), and
**16** in `test/layout_gate/families/page_surface_family_test.dart`, the family's oracle,
which carries `layout-gate` and deliberately **not** `overflow` — the fourth file on that
split, for the reason §4 gives. The `+35` is checkable from the other side, and was:
moving the sweep file aside and re-running `./run_tests.sh` in the same session reads
**5,343**, exactly 19 lower. The arithmetic §4 uses to check the split still closes at
the new numbers: `--tags overflow` selects **296** and naming the five sweep files selects
**296**, so the oracle did not quietly join the pre-commit run. Two rows above are new in
kind rather than in size, though: **the page row is the first per-cell figure in this
table outside the 5–10ms band** (37.7ms, ~6× a chrome cell), and it is the number §10 Q5
had been open for. §11 is that measurement and what was decided from it.

**The clocks did not move with the work, again.** +29 cells and +63 tests inside the
`layout-gate` tag cost 6 seconds (2m00s → 2m06s), and `--tags overflow` reads *3
seconds faster* than at #1348 while selecting 4 more tests. The bill is loading 323
suites, which is the paragraph below.

**#1349 is the first exception, and only in one row.** `--tags layout-gate` goes
**1m52s → 2m06s** for +416 cells and the guard's +52 pumps, and +14s is within three
seconds of what that work costs at the per-cell figures below (~17s) — the first ticket
in this epic whose new work is visible in a clock at all, because it is the first whose
cells are not 6–9ms ones. The other two rows behave as before and in opposite
directions: naming the sweep files goes **22s → 25s** for the same 416 cells, because
`flutter test` parallelises suites and the page file runs alongside the card file rather
than after it; and `--tags overflow` reads **1m52s → 1m48s**, *faster* while measuring
15% more, which is the load-dominated noise this section keeps warning about. Read
together, those three say the same thing the projection in §11.3 rests on: a page's cost
shows up in a saturated run and disappears into a parallel one, so the number to plan the
gate against is the CPU cost per cell, not the clock of whichever selection happened to
be measured.

**How much noise, measured: about 10% of wall, which is more than some of the deltas
above.** Every clock in this section was taken twice on the same tree — once when the
sweeps landed and once after the readability guard, +1 test — and the two passes read
`--tags layout-gate` 2m19s / 2m14s, `--tags overflow` 1m57s / 2m03s and the whole gate
3m04s / 2m49s wall. So a delta of a few seconds in this table is not a finding, and the
one delta that *is* a finding (the layout-gate row) is one because it exceeds that band
and because the CPU that explains it was measured independently (§11.2).

Wrong: **the tag's cost is not a function of how much it selects.** Selecting 273
tests costs 1m57s and selecting 1,299 costs 2m03s — a **4.8× difference in work for a
4% difference in clock** — because in both cases the tool loads all **317** suites to
read their `@Tags`, and loading is the bill. (Re-measured at the merge: **277** costs
2m08s and **1,362** costs 2m12s, against **323** suites. The ratio held while both
sides of it moved, which is what makes it a property of the tool rather than of this
epic. And again at #1349: **296** costs 2m03s and **1,414** costs 2m14s, against **325**
suites — a **4.8× difference in work for 9%** of clock. The first pass over the same tree
read 1m57s and 2m19s, i.e. 19%, so what widened at #1349 is somewhere between 9% and
19%: the page cells are the first ones heavy enough to put real time on the larger side
of the ratio, and the amount is inside the ±10% band the noise paragraph above
measures.) The JSON reporter separates the two
halves cleanly: under `--tags overflow` the last of the 273 tests finishes at
**48.8s** and the run continues to **115.3s**, so **66.5s — 58% of the run — is
spent loading files after the last measured cell**. Under `--tags layout-gate` there
is no such tail (last test 120.3s, done 120.3s), not because the tag is cheaper but
because its 41 files are spread through the load order — 44 since the merge and 46 since
#1349, neither of which changed the shape. Naming the four files loads 4 suites and costs
**25.4s**, of which 22.9s is the tests (**28s / 22s** at the merge; **27.7s / 23s** for
five files at #1349).

**Re-measured 2026-08-21.** Test counts are deterministic and are what the
tickets assert on; wall clock is not, because `flutter test` parallelises suites
across cores — read that column as an order of magnitude. The two `overflow` rows
now carry both clocks, because they differ by more than the noise: the first is
what `flutter test` prints, the second what the shell sees, and the gap is the
package resolution and build the tool does before it starts counting.

- The card sweep was **1,921** tests, not 1,922, so the file's non-sweep remainder
  is 23, not 24 (§6). Since #1343 it is **99** — `73 + 3 + 23`, the third term
  being one mandatory `cell count` test per family, which §6's projection of 96 did
  not foresee because #1342 made that pin a required parameter rather than an
  optional one.
- **The 2,386 row was mislabelled, not wrong.** It is the four *sweeps*
  (1,921 + 80 + 354 + 31 = 2,386, the `--tags overflow` pre-commit selector of
  §4), not the 39-file family, which measured **3,362** — 3,340 before #1356's
  review, which added 19 to `ratchet_test.dart` and 3 to
  `overflow_probe_test.dart`. Both rows now appear, because R1's two tags select
  exactly these two sets and the tickets assert on each separately. Since #1342
  they read **2,412** (`1,921 + 80 + 354 + 57`) and **3,415** across **40** files
  — the fortieth being `sweep_test.dart`, the runner's own oracle, which carries
  `layout-gate` and deliberately **not** `overflow` (§4: that tag means "pumps
  cells and asserts zero overflow", and this file is a framework self-test). Since
  #1343 they read **590** (`99 + 80 + 354 + 57`) and **1,615** across **41**, the
  forty-first being `families/dashboard_card_gate_test.dart` on the same split, for
  the same reason. Since #1344/#1345 they read **273** (`99 + 37 + 80 + 57`) and
  **1,298** across the same 41 files — the two ports added no file, because a
  family is not a suite (§1.1: `test/layout_gate/families/` carries no `@Tags`).
- **#1342 moved the chrome sweep's visible test count *up*, from 24 to 50, and
  §6's policy is why.** The cells are unchanged at 1,248 — proved row for row —
  but the suite had been grouping by width only: 12 top-bar tests of 26 locales
  and 12 header tests of 78 (3 modes × 26 locales). The policy is one test per
  *non-locale coordinate*, and `mode` is an axis, so the header's 12 tests became
  36 and the two pinned cell-count tests brought the file to **57** with its 7
  non-sweep tests. Worth stating plainly because §6's card table moves the other
  way (1,898 → 73): the rule is not "fewer tests", it is "locale aggregated and
  every other axis visible" — which for chrome meant un-aggregating an axis it had
  been hiding.
- **Selecting by tag costs 1m57s where naming the four files costs 25.4s**, for the
  identical test set — 273 since #1344/#1345, re-measured 2026-08-22 for #1348
  (2m09s / 27s earlier that day; 590 and 1m43s / 26s after #1343; 2,412 and 1m43s /
  28s after #1342; 2,386 and 1m53s / 32s at #1336; **296 and 2m03s / 32.1s at #1349**,
  where the selection grew by a whole sweep and the ratio stayed at 3.8×). The tag's cost barely moved
  while the sweeps' own work fell, which is the point of the paragraph above: almost
  all of that time is compiling files it then skips. `@Tags` is read by loading a
  suite, so the tag compiles all 317 test files in order to skip 313 of them (**323
  and 319** since the merge, **325 and 320** since #1349). The
  selection is exactly right either way, so the tag is correct for a pre-commit
  run and for `tool/run_overflow_test.sh` — both of which must not miss a fifth
  sweep — and naming the file is correct for an inner loop. **#1336's ticket text
  claimed "about half a minute" for the tag; that figure belongs to the filename
  path.** #1348 closed this: the filename path is **25.4s**, so "the 30-second
  pre-commit run" is true of it and has been measured five times; the tag path is
  **4.6× that**, and no ticket in this epic has ever measured it below 1m43s. A gate
  whose advertised cost is the wrong path by a factor of five is a gate people stop
  running, which is why this is a row in the table rather than a footnote.
- The gate total **7,339 is exact** as of #1342, and moves with the
  tickets: 7,144 when the epic was written, 7,200 after #1337's baseline
  instrumentation, 7,217 after #1338's 17 parser tests (14, plus 3 pinning
  `toString()` after review found its output change untested), 7,221 after #1351
  (+4: one emitter test and three pinning the record's keys and types), 7,229 after
  #1340 (+8, the surface primitive's own group), 7,258 after #1341 (+29,
  `ratchet_test.dart`), 7,260 after that ticket's review (+2, pinning that `@` in
  a path is a site and that a whitespace key is rejected for the reason it really
  was — see Invariant 2's second count correction), and **7,286 after #1356's
  review (+26)**: +19 in `ratchet_test.dart` (1 for the site key's portability, 5
  for the fixture's integrity rules, 13 for the `maxOverflowPx` ceiling), +3 in
  `overflow_probe_test.dart` (an unmapped path is not silently kept), +4 in
  `test/test_scripts/overflow_baseline_test.dart` (the `-dirty` stamp's pathspec
  and the wrapper's flag surface). Then **7,339 after #1342 (+53)**: +27 in
  `sweep_test.dart` (the runner's oracle — 23, plus 4 from this ticket's own
  review: three pinning the group/test names and one for invariant 3's build-phase
  half) and +26 in the chrome suite, for the regrouping reason above. The whole run
  is green at that total.
  §6's projection therefore read `7,339 − 1,898 + 73 = 5,514`, **not the 5,319
  the epic's acceptance criterion and #1348 still name** — whoever runs #1348 must
  re-derive it from the total standing at that moment rather than assert on 5,319.
  Every ticket in this epic has moved this number, which is the whole reason it is
  a subtraction rather than a literal.
  **#1343 landed at 5,539, and the 25 above 5,514 are all new oracle cases**: the
  regrouping cost 1,822 (`1,921 − 99`, not 1,825, because the count pin is per
  family and there are three), and it bought 11 in `sweep_test.dart` and 11 in
  `dashboard_card_gate_test.dart` — the last 3 of those written during the port's
  own review, for the empty-enumeration branch it found. So the projection was accurate to the four rows
  it was a claim about, and short by the tests the port itself had to write —
  which is the shape every remaining ticket's estimate should be read in.
  **R3 finished at 5,223, measured by #1348**, and every test that disappeared is
  accounted for by a named regrouping: `−1,822` card, `−274` popup (`354 − 80`),
  `−43` forced-form (`80 − 37`), against `+22` of oracle (11 + 11) and `+1` for the
  tolerance boundary. Read against the criterion's literal, the gate is **96 lower
  than the 5,319 it names** — and the difference is not lost coverage, it is three
  ports the criterion was written before. This is the last time this document
  restates that: the number to assert on is the subtraction, and #1348 is where the
  subtraction was finally checked against a run.

The per-file sweep counts behind that row — main **1,921 → 99**, popup
**354 → 80**, forced-form **80 → 37**, chrome **31 → 57** — are each a port's
baseline, so R3's four tickets (#1342–#1345) each own one of them. **All four are
now spent**, and what a port is signed off against is the *cell* count, not the
test count (1,248 · 1,917 · 347 · 75, `./tool/overflow_baseline.sh check chrome card
popup forced_form`) — the two counts moved in opposite directions on chrome and the
same direction on the other three, which is the whole reason the baselines exist
rather than a test-count assertion.

Two things follow, and both were previously mis-stated:

1. **Per-cell cost is the same order in both frameworks** (5–10ms). An earlier
   reading of "31 tests / 8s = 260ms" mistook a per-*test* figure for a
   per-*cell* one and produced a phantom 26× gap. The chrome sweep is in fact the
   cheaper of the two per measurement, because its hosts are provider-free while
   the card hosts stand up `kitchenSinkOverrides` and a
   `FallbackFontResolver`-wrapped theme.
2. **The 170ms figure belongs to the golden runner, not to overflow.** It is the
   right proxy for a *full page with its orchestrator*, and the wrong proxy for a
   chrome-style probe. The pages budget therefore stays open, and the pilot's job
   is to measure which of the two a real page resembles.

The card sweep's cells decompose perfectly: **74 non-locale coordinates × exactly 26
locales each = 1,924**, with no ragged group — first verified 2026-08-21 at 73 × 26 =
1,898 by grouping the JSON reporter's test names, and the merge added the 74th
coordinate without disturbing the shape (`1,924 + 19` hand-written guards `= 1,943`
dataset rows, `check card` exit 0). This is what makes §6's regrouping a clean cut,
and the ratio is the one figure in this section that has never needed correcting —
only re-adding.

### 1.3 The third path: a source location measured and then flattened

`golden_runner.dart:373–391` hooks `FlutterError.onError`, recognises the
overflow, builds a record via `buildOverflowRecord(...)`, and returns — justified
in-place by "overflow in golden tests is cosmetic (visible in the golden image
itself)". `tearDownAll` at `:72` writes `goldens/overflow_warnings.json` (`:420`).

**Corrected 2026-08-21, against the code.** An earlier revision of this section
read that as a verdict "thrown away". Two things are wrong with that:

1. The `return` discards only the **pass/fail verdict**, and §8 argues it should
   keep doing exactly that — advisory is the right setting for a scout. The
   *record*, `file:line` included, is captured faithfully and written out.
2. The record is then parsed by `test_scripts/overflow_details.dart` into
   `OverflowDetail{widget, file, line, pixels, side, message, occurrences}` — a
   **richer** row than the gate's own card-shaped `OverflowReportItem`, which
   carries no source location at all. The direction R4 was written in was therefore
   backwards: it is the gate that needs to learn the golden side's join column,
   not the reverse, and #1338/#1343 already deliver it. (R4 itself left the epic on
   2026-08-22 — §9.4.)

**Corrected again 2026-08-22: the site is not lost in this repo either.** An
earlier revision of this section put the loss at
`test_scripts/combine_results.dart:178`, which is one line above what that file
actually does:

```dart
final sites = overflowDetails[goldenName] ?? const [];
test['hasOverflow'] = sites.isNotEmpty;                          // :178
test['overflowSites'] = sites.map((s) => s.toJson()).toList();   // :181
```

`:181` landed 2026-08-07 with #1197 (`83758c5c`, PR #1209) and carries widget /
file / line / pixels / side / occurrences into every report row;
`generate_gallery_report.dart:629` and `html_generate_functions.dart:649` both
consume it. The report layer therefore **already emits the join column**, and the
first acceptance criterion #1346 was written with is already met.

What is screen-keyed is the **consumer**, and it lives in the other repo: golden
CI's day-over-day collector (`PrivacyGUI-golden-ci`,
`triage-agent/collector.py:190`) reads `hasOverflow` and keys its diff on
`{tsName}|{locale}|{deviceType}` — which is why one source location multiplies
into hundreds of rows, and why that collector's new-overflow issue creation is
**held in code** (`:543-549`) against a ~361-issue blast.

That pipeline is not idle. It runs in the golden CI repo across 26 locales and
four devices (`desktop1280`, `desktop1241`, `phone480`, `phone320` — more devices
than the local defaults, which declare no `locales:` at all and fall back to
`[Locale('en')]` at `golden_test_config.dart:85`), and it has already produced
roughly 135 ticketed coordinates:

- **#1302** (closed 2026-08-21): 15 coordinates collapsing to **5 source
  locations** across devices / shared / statistics / topology, every one
  locale-driven (`fr`, `fr_CA`, `fi`).

  **#1370 re-checked four of the five from this side and they are clean**: the
  devices pair (`usp_device_detail_view`, `usp_device_list_view`) and the topology
  pair (`usp_topology_view`, `usp_node_detail_view`) each ran 208 cells — 8 widths
  × all 26 locales, `fr` / `fr_CA` / `fi` included — with zero incidents. The
  fifth, `statistics`, is **unverified from here**: its populated fixture lives
  inside `test/golden_test/` and #1361 forbids importing it, so the page never got
  past its loader (see §11.6).

  Read that as evidence and not as proof. Golden CI's coordinates are four devices
  at golden heights; the page sweep is 9 widths at 1600px. The two are different
  geometries, and §1.3's whole point is that they cannot be joined — so "clean
  here" says the debt does not reproduce on *these* coordinates.
- **120 further coordinates** in admin, all at `firmware_update_card.dart:77`
  across 10 locales.
- One site is in ui_kit (`app_dialog.dart:95`) and therefore not fixable from
  this repo (constitution Article XIV).
- One site (`usp_node_detail_view.dart:467`) was found by a human, not the
  pipeline, because no fixture sets `lastContactTime`.

So the question the refactor has to answer is not "how do we detect page-level
overflow" — that already happens daily — and not "why is a measured signal
advisory" either, since §8 concludes advisory is correct for the scout. It is
**"why can the two datasets not be compared"**, and the answer is a key choice in
the collector rather than a missing column in this repo. §8 is the shape that
comparison would take.

**And it is no longer this epic's question (2026-08-22, §9.4).** Making the two
datasets comparable is worth doing and its benefit lands entirely on golden CI's
triage; the gate's own correctness does not depend on it. Keeping it here made the
guard's acceptance wait on the scout's pipeline, so §1.3 is now a diagnosis this
document records and #1346 owns standalone.

---

## 2. Essential versus accidental

The three essential differences are all about *what is being measured*, and none
of them should be abstracted away:

1. **Where the axes come from.** The card family derives width from production
   grid geometry, so a card added to `UspWidgetSpecs.all` is swept automatically.
   The chrome family enumerates a literal width list, because there is no
   geometry to derive it from — the widths that matter are breakpoints.
2. **Whether overflow is monotone in width.** The card sweep pumps one width per
   span and calls it exhaustive, and that argument is only sound because wider is
   never worse *within a form* (`narrowestRealizationOf`'s doc carries the proof,
   bounded by `kEnumerationSlackPx` = 0.5px, a quarter of the tolerance). Chrome
   has no such property: `menu_holder.dart:79` renders the top nav as
   `SizedBox.shrink()` at ≤600px, so #1328's failure band is 601–767px with clean
   water on both sides. A framework that assumed either property would be wrong
   for one of its families.
3. **How one cell's host is built.** A card needs the factory, tab pinning,
   density scope and the kitchen-sink fixture. The top bar needs a `GoRouter`
   ancestor, a mounted `Navigator` under `uspShellNavigatorKey`, and an
   `ExcludeSemantics` around it. These have nothing in common and never will.

Everything else on the list is the same problem solved twice.

---

## 3. Target architecture

### 3.1 Layers

Files **do not move**. `app_test_fonts.dart` has 28 importers,
`dashboard_card_probe.dart` has 24, `overflow_probe.dart` has 21; relocating them
means touching ~70 files for no behavioural gain. The new layer is additive and
the old paths re-export from it.

**Counts re-measured 2026-08-21** (files carrying an `import` of the path, which
is what a relocation would have to edit; an earlier revision wrote 20 in this
paragraph and 22 in the §3.2 diagram, counting different things). `overflow_probe.dart`
had **22** importers at #1338 and has **21** since #1351: `test/util/overflow_baseline.dart`
now imports `test/layout_gate/incident.dart` directly, because reaching the parser
through the shim would put it in a cycle with `collector.dart` — the one importer
the whole R2 sequence moved, and it moved for a reason the re-export cannot serve.

```
   SUITES ─ stay next to the code under test
   test/page/dashboard/cards/          test/page/shell/              test/page/_shared/
   dashboard_card_overflow_test        page_chrome_overflow_test     page_surface_overflow_test
          │ runOverflowSweep(                  │                              │
          │   CardWidthFamily(gate))           │                              │
          ▼                                    ▼                              ▼
  ┌──────────────────────────────────────────────────────────────────────────────────┐
  │ FAMILIES ─ own the three essential differences, and only those                    │
  │ test/layout_gate/families/                                                        │
  │                                                                                  │
  │   CardWidthFamily              ChromeTopBarFamily ─┐      PageSurfaceFamily       │
  │   CardNormalBandFamily         axes  screen_px     │ two  axes  route            │
  │   CardProfileFamily            ChromeHeaderFamily ─┘      monotone ? (pilot)     │
  │   axes  card × span × tab      axes  screen_px × mode     host  shell + route    │
  │         (+ profile)            monotone ✗ (601–767)       geometry  –            │
  │   monotone in width ✓          host  chromeTopBarHost /                          │
  │   host  buildDashboardCardApp        chromeHeaderHost                            │
  │   geometry  grid math          geometry  literal list                            │
  │        └─ CardSweepGate ◄── the run-level state the runner has no opinion on:    │
  │           ratchet · report rows · PNGs · declared/measured counters              │
  └──────────────────────────────────────────────────────────────────────────────────┘
                                    │ extends OverflowSurfaceFamily
                                    │   name / axisNames / enumerateCells / onCellSettled
                                    │   + judgeCell / enumerationGaps  (defaulted, #1343)
                                    ▼
  ┌──────────────────────────────────────────────────────────────────────────────────┐
  │ test/layout_gate/  FRAMEWORK ─ absorbs the twelve accidental differences          │
  │                                                                                  │
  │   sweep.dart       runOverflowSweep   declares tests; never awaited              │
  │                    OverflowSweepCell  key = ordered axes, then locale            │
  │   surface.dart     set + reset        once                                       │
  │   ratchet.dart     file:line → {locales, maxOverflowPx} + dead-entry detection   │
  │   locale_tag.dart  localeTag()          one spelling of a locale: zh_TW           │
  │   report.dart      base row + family extension columns                           │
  │   collector.dart   runWithOverflowCollection / collectOverflow / settle           │
  │   incident.dart    ONE parser: worst side + tolerance 2.0 + ∞ + file:line         │
  └──────────────────────────────────────────────────────────────────────────────────┘
            ▲                              ▲                          ▲
            │ re-export                    │ re-export                │ R2: shares the parser
   test/util/overflow_probe.dart   dashboard_card_probe.dart    golden_framework/
   (22 importers unchanged)         (26 importers unchanged)     (golden_runner unchanged;
                                                                  #1339 finishes the swap;
                                                                  the report rows are #1346's,
                                                                  outside this epic — §9.4)
```

<details>
<summary>Same diagram as mermaid (for GitHub rendering)</summary>

```mermaid
graph TD
  subgraph S[Suites — next to the code under test]
    S1[dashboard_card_overflow_test]
    S2[page_chrome_overflow_test]
    S3[page_surface_overflow_test]
  end
  subgraph F[Families — the 3 essential differences]
    F1["CardWidthFamily · CardNormalBandFamily · CardProfileFamily<br/>axes: card × span × tab (+ profile)<br/>monotone ✓<br/>host: buildDashboardCardApp<br/>share one CardSweepGate"]
    F2["ChromeTopBarFamily · ChromeHeaderFamily<br/>axes: screen_px, screen_px × mode<br/>monotone ✗ 601–767<br/>host: chromeTopBarHost/chromeHeaderHost"]
    F3["PageSurfaceFamily<br/>axes: route<br/>monotone ?<br/>host: shell + route"]
  end
  subgraph K["test/layout_gate — the framework"]
    K1[sweep.dart · runOverflowSweep · OverflowSweepCell]
    K2[util/overflow_baseline.dart · OverflowCell]
    K3[surface.dart]
    K4[ratchet.dart · keyed on file:line]
    K5[report.dart]
    K6[collector.dart]
    K7[incident.dart · one parser]
    K8[locale_tag.dart · one locale spelling]
  end
  S1 --> F1 --> K1
  S2 --> F2 --> K1
  S3 --> F3 --> K1
  K1 --> K2 & K3 & K4 & K5 & K6 --> K7
  K4 --> K8
  U1["test/util/overflow_probe.dart<br/>21 importers"] -.re-export.-> K7
  U2["dashboard_card_probe.dart<br/>24 importers"] -.re-export.-> K6
  U3["golden_framework<br/>golden_runner unchanged"] -.R2 shares parser.-> K7
  U4["test_scripts/combine_results.dart<br/>:181 carries overflowSites since #1197"] -. "#1346 · outside this epic" .-> K5
```

</details>

**One file sits at a layer its path does not name, and #1349 made it visible.**
`test/util/detail_view_probe.dart` (#1302) is not a framework re-export like the two
probes in the bottom row — it is a **suite-level** asset, the hand-written form of a
sweep, kept in `test/util/` only because its two callers share it. That is why it may
import a family: since #1349 it calls `pageSurfaceHost` from
`families/page_surface_family.dart` instead of keeping the second copy of that tree
its own header warned about, which is a *suites → families* edge (the diagram's top
arrows), not an upward edge out of the framework. Read as a `test/util/*` file it
looks like a layer inversion; read as what it is, it is the same edge every sweep
file has. The host stays in `families/`, where this section puts host construction,
and if `detail_view_probe.dart` ever grows a third caller the honest fix is to move
the file next to the suites rather than to move the host down.

### 3.2 The two core types

**As landed in #1342** (`test/layout_gate/sweep.dart`). The sketch this section
originally carried is kept below it, because the two differences between them are
both decisions rather than drift.

```dart
/// One measurable coordinate: enough to pump exactly one tree, plus a stable
/// identity for the dataset, the freshness key and the test name.
class OverflowSweepCell {
  /// The non-locale coordinate, in reading order — insertion order is the id.
  /// e.g. {'card': 'device_info', 'width': '191', 'tab': '2'}
  final Map<String, Object?> axes;
  final Locale locale;
  final Size surfaceSize;
  final Widget Function() build;
}

abstract class OverflowSurfaceFamily {
  /// 'chrome.top_bar' / 'card.width' — the `<baseline>.<group>` the dataset,
  /// the ratchet and the report are all namespaced by.
  String get name;

  /// Ratchet key order and report column order. The first axis becomes the
  /// enclosing `group` name — see §5 for why that is a contract.
  List<String> get axisNames;

  Iterable<OverflowSweepCell> enumerateCells();

  /// Runs once the cell has settled, still inside the overflow collector.
  /// This is the readability slot; see §7 on why it has no default.
  Future<void> onCellSettled(WidgetTester tester, OverflowSweepCell cell);
}
```

Two deviations from the sketch, both forced by work that landed after it was
written:

1. **The name is `OverflowSweepCell`, not `OverflowCell`.** #1337 had already
   taken that name for the *dataset's* coordinate
   (`test/util/overflow_baseline.dart`: a sweep name and its axes, and nothing
   about how to render one), and it is what four committed baselines and three
   unported sweeps are keyed on. A duplicate definition is the one thing Dart
   will not tolerate, and renaming the dataset's type would have meant editing
   the sweeps this ticket is not porting. `overflowSweepBaselineCell()` is the
   one-line bridge between them, so there is exactly one place the two can
   disagree — and `overflowSweepCellId()` is single-sourced through it, which is
   what keeps the `KeyedSubtree` key and the baseline row key literally the same
   string.
2. **`axes` is an ordered `Map`, and `locale` is not in it.** The sketch's
   `List<(String, String)>` and a `Map` have the same ordered-projection
   property in Dart (insertion order is preserved and is what the id is built
   from), and the map reads better at the call site. Keeping locale *out* of the
   axes is the load-bearing half: §6's policy has to single locale out to group
   by "every axis except locale", and a magic axis name would be a second
   spelling of the same fact. `overflowSweepEnumerationProblems()` reports a
   family that declares `locale` as an axis for exactly this reason.

A family answers two questions and no others: **which coordinates exist**, and
**how one coordinate becomes a host widget**. Geometry, the monotonicity
argument, and host scaffolding all stay inside the family, which is why the three
essential differences need no abstraction at all.

**One family per widget, not per suite.** The sketch shows a single
`PageChromeFamily`; the tree has `ChromeTopBarFamily` and `ChromeHeaderFamily`,
because the chrome suite measures two widgets with unrelated hosts and different
axes (`screen_px` versus `screen_px × mode`), and #1337's dataset already records
them as two groups. One class would have had to carry a widget discriminator as an
axis — the `OverflowReportItem`-demands-a-`cardId` mistake of §1.1, in the other
direction.

### 3.3 The runner

**As landed in #1342:**

```dart
runOverflowSweep(
  family: const ChromeTopBarFamily(),
  expectedCellCount: 312,           // required — §6's only defence
  tolerancePx: kOverflowTolerancePx,
);
```

The sketch it replaces took an `OverflowSweepConfig` object carrying `ratchet:`
and `report:` as well:

```dart
runOverflowSweep(OverflowSweepConfig(
  family: DashboardCardFamily(),
  tolerancePx: kOverflowTolerancePx,
  ratchet: OverflowRatchet.fromFixture(),   // #1341; path defaults to
                                            // kKnownOverflowsFixturePath
  report: cardReportRowBuilder,   // optional
));
```

**Named parameters, and no ratchet or report yet — both deliberate.** The chrome
family needs neither hook, and #1343 is where they take shape with the only family
that has them (`known_overflows.json`, PNG dumps, `OverflowReportItem`). An unused
hook is a guess with no way to be wrong, and #1341 already landed the ratchet as a
module the runner can call when there is a caller to shape the call. The config
*object* goes the same way: two required parameters and one defaulted do not need a
wrapper type, and the wrapper is cheap to introduce in #1343 if three more arrive.
What is **not** deferred is `expectedCellCount` — required from the first family,
because it is what §6's regrouping trades away.

**The names a coordinate produces are their own function**, `overflowSweepNames`,
returning `(group:, test:)`. Extracted at #1342's review rather than left inline:
§5 contract 1 is a promise about a *name*, and a promise buried in a closure inside
a `for` loop can only be checked by reading a test report. It also fixed a real
defect — the names were first recovered by `split(' ')` on the human-readable
coordinate label, which would have named the group after the first *word* of any
axis value containing a space. Nothing forbids one: `chrome.header`'s mode axis read
`mode=viewing, local (3 actions)` until #1356, and #1356 made only the **id**
prose-free, not the label. The oracle now pins both the contract and the spaced
value.

It must be a **top-level declarative function**, shaped like
`runViewGoldenTests(GoldenTestConfig)` — it *declares* tests. A helper you
`await` inside one `testWidgets` cannot work here: Flutter reports each
`RenderFlex`'s overflow once per render-object lifetime, so a loop inside a
single test silently drops every measurement after the first unless something
forces a fresh subtree. Making the runner a declaration keeps that decision in
the framework's hands (§3.4, invariant 1).

### 3.4 The three invariants the framework owns

```
╔═ DECLARATION TIME ═ main() runs once; there is no tester yet ═════════════════╗
║  runOverflowSweep(config)                                                     ║
║    │                                                                          ║
║    ├─ family.enumerateCells()             ◄── the family is the only axis      ║
║    │     └─ 1,638 + 208 + 52 OverflowSweepCell  authority                      ║
║    │                                                                          ║
║    ├─ test('cell count')                 ◄── pins enumerateCells().length      ║
║    │     └─ the only defence against silent coverage loss (§6)                 ║
║    │     └─ or markTestSkipped, when family.enumerationGaps() is non-empty:     ║
║    │        a LOCALE-filtered run must not pin a subset (#1343)                ║
║    │                                                                          ║
║    ├─ group by every axis except locale   ◄── framework policy, fixed          ║
║    │     └─ 73 groups × 26 locales                                             ║
║    │                                                                          ║
║    └─ per group: group(axis0) { testWidgets(remaining axes) { … } }            ║
║                      └─ card id stays a group prefix                           ║
║                         contract: run_overflow_test.sh:162 --name "$CARD_ID"    ║
╚═══════════════════════════════════════════════════════════════════════════════╝

╔═ RUN TIME ═ one testWidgets = 26 cells ═══════════════════════════════════════╗
║  for locale in 26:                                                            ║
║    ┌────────────────────────────────────────────── owned by the framework ──┐ ║
║    │ 1  surface.set(cell.surfaceSize)                                       │ ║
║    │ 2  pumpWidget( KeyedSubtree(key: ValueKey(cell.key),   ◄── INVARIANT 1 │ ║
║    │                             child: cell.build()) )                     │ ║
║    │ 3  settleIgnoringAnimations(tester)                                    │ ║
║    │ 4  try  family.onCellSettled(tester, cell)   ◄── readability slot      │ ║
║    │    catch → record as this cell's failure     ◄── INVARIANT 3           │ ║
║    │ 5  incidents.where((i) => i.pixels > tolerance)                        │ ║
║    │ 6  try  family.judgeCell(tester, cell, verdict)  ◄── ONE hook (#1343)  │ ║
║    │    catch → record as this cell's failure         ◄── INVARIANT 3       │ ║
║    │      └─ default: any significant incident = a failure line             │ ║
║    │      └─ CardSweepGate: ratchet.consultCell(file:line, locale)          │ ║
║    │                     + report.add(baseRow) + the PNG pair               │ ║
║    └────────────────────────────────────────────────────────────────────────┘ ║
║  expect(failures, isEmpty, reason: '… in N locale(s): …')                     ║
║  teardown: surface.reset()                                    ◄── INVARIANT 2 ║
╚═══════════════════════════════════════════════════════════════════════════════╝
```

<details>
<summary>Same lifecycle as mermaid</summary>

```mermaid
flowchart TD
  A[main loads] --> B[family.enumerateCells]
  B --> C["test('cell count') pins length"]
  B --> D[group by all axes except locale]
  D --> E["group(axis0) → testWidgets(rest)"]
  E --> F{{run time: loop 26 locales}}
  F --> G[1 surface.set]
  G --> H[2 pumpWidget KeyedSubtree ValueKey cell.key]
  H --> I[3 settleIgnoringAnimations]
  I --> J[4 family.onCellSettled — try/catch]
  J --> K[5 filter by tolerance]
  K --> L["6 family.judgeCell — try/catch<br/>ratchet.consultCell + report.add + PNGs"]
  L --> F
  F --> N["expect(failures, isEmpty)"]
  N --> O[teardown surface.reset]
```

</details>

**Invariant 1 — every cell host is wrapped in `KeyedSubtree(key: ValueKey(cell.key))`.**
Both existing frameworks dodge the once-per-render-object reporting rule, by
different means (a fresh test / a hand-written `cellKey`). Handing the dodge to
the framework makes it impossible to forget, and it upgrades "multiple pumps in
one test" from a trap to a safe operation — which the card family needs, because
its adjusted-screenshot capture re-pumps inside the same test.

**Landed 2026-08-21 (#1342), and it is load-bearing rather than defensive.** The
key is `overflowSweepCellId()`, which is the same string the baseline record is
keyed on — one identity, so a port cannot let the freshness key and the dataset key
drift apart. Proved by mutation: deleting the `KeyedSubtree` from
`measureOverflowCell` fails exactly one test, `sweep_test.dart`'s *INVARIANT 1: the
same shape overflows again in the same test*, with "the second cell must get its
own render objects" — and leaves the other 22 green, which is what makes it a
killer rather than a coincidence. The chrome family's `cellKey` parameter survives
for the suite's seven non-sweep tests, which pump many trees per test for oracles
of their own and are not on the runner.

**Invariant 2 — the surface is set and reset in one place.** The three-line
surface dance appeared **thirteen** times across the gate's measuring paths:
seven in the chrome suite, twice in the card probe, once inside the shared
`collectOverflow`, once in the stats-section probe, once in the popup-form gate
and once in the SNR render-parity gate — and only two of those paths reset it
afterwards. A width leaking into the next test silently measures the wrong
viewport.

**Landed 2026-08-21 (#1340).** All thirteen are `setLayoutSurface(tester, size)`
in `test/layout_gate/surface.dart`, which registers the restore itself, so the
paths that never had a teardown gain one and no caller of the spine can opt out.
There is deliberately no standalone reset primitive: every site that reset also
set, so a second entry point would be the "one place" this invariant forbids. The
chrome suite's private `_resetSurfaceAfter` is gone and its baseline is unchanged
(`./tool/overflow_baseline.sh check chrome`, 1,248 cells identical).

Two count corrections, both worth keeping because each was a different mistake.
An earlier revision wrote "eight times in the chrome suite": the total of ten was
right, the split was not — the eighth copy was in `collectOverflow`, which is a
materially different fact, because that one was already shared and simply was not
reset for the card half. Then ten itself proved short: the review of #1340 found
three more, in `stats_section_probe.dart`, `card_popup_form_test.dart` and
`wifi_snr_render_parity_test.dart`. Two of the three reset nothing at all, so
they were leaks of exactly the kind this invariant is about, and the first sat
twenty lines under a header that already credited the shared layer with owning
the restore.

**Where the invariant stops.** It binds the paths that reach the gate's spine —
anything that pumps through `runWithOverflowCollection` / `collectOverflow`, or
imports `overflow_probe.dart` to size a card. Five `layout-gate` carriers still
write the triple by hand (`card_density_scope_test.dart`,
`usp_info_row_test.dart`, `card_form_toolbar_test.dart`,
`usp_wifi_status_card_legibility_test.dart`, `dhcp_card_test_harness.dart`) and
are deliberately left: they collect no overflows and do not otherwise depend on
`test/layout_gate/`, so porting them would add a dependency on the spine to buy
consistency alone. `overflow_probe_test.dart` keeps one copy on purpose — it is
the dirty-all-three fixture the primitive is measured against.

**Invariant 3 — a per-cell exception is recorded as that cell's failure.** This
is the precondition that makes the locale inner loop safe: one locale throwing a
non-overflow exception must not take the other 25 down with it. Roughly ten lines,
and without them §6's regrouping trades reporting quality for isolation.

**Landed 2026-08-21 (#1342).** `measureOverflowCell` never throws for anything the
cell did; it returns a verdict carrying the error, and the aggregated failure
changes verb — `overflowed or threw … (1 threw)` — because "overflowed at 640px in
1 locale(s)" would be a lie about a tree that never finished building, and the two
are remediated differently: a layout to fix versus a fixture or a host to fix. The
oracle asserts both halves in one test: the throwing locale fails *and* the next
locale is still measured.

**"Exception" is two mechanisms, and a `catch` only sees one of them** — found by
#1342's own review. A host that fails while *building* does not propagate: Flutter
reports it through `FlutterError.onError`, `collector.dart` forwards anything that
is not an overflow to the binding, and `pumpWidget` returns as though nothing
happened. Left there, the cell's baseline row is written **unflagged** — the
`measured-and-clean` reading `overflow_baselines.md` §2 calls the dangerous one,
for a tree that never built — and the grouped test fails later with a bare stack
instead of the aggregated reason. So the runner claims the pending exception
(`tester.takeException()`, after the hook) and re-throws it, which routes it into
the same verdict as any other and tells the collector to flag the row `threw`. The
oracle covers this as a second case, and it is mutation-checked: delete the two
lines and the case fails with exactly the stack the fix removes. Any future family
whose hosts can fail to build inherits this for free; #1343's, which stands up a
provider scope per cell, is the one that will use it.

### 3.5 One parser

**Closed 2026-08-25 by #1339 — one parser, repo-wide.** The table and the
narrative below are kept as the diagnosis, not rewritten to the current tree; the
landing notes at the end of the section say what is now true.

Two independent parsers of the same string existed, and each had what the other
lacked:

| | `test/util/overflow_probe.dart` | `golden_framework/overflow_diagnostics.dart` (#1197) |
|---|---|---|
| Side chosen | worst | first |
| Tolerance | `kOverflowTolerancePx` = 2.0 | none |
| Unparseable | `double.infinity` — fails loud | failure-tolerant |
| Source location | — | **`file:line`, with path normalisation** |

The merged parser keeps the loud-failure behaviour, the worst side and the
tolerance, and absorbs `file:line`.

**Landed 2026-08-21 (#1338), and "exactly one" is not true yet.** The merge lives
at `test/layout_gate/incident.dart` and `overflow_probe.dart` re-exports it, so
its 22 importers are untouched. Call sites still reach the second parser, and they
split into two groups that do **not** belong in one ticket:

| | Call site | Verifiable locally? |
|---|---|---|
| **gate side** (#1351) ✅ | `test/util/overflow_baseline.dart:185` spread `parseOverflowSource` into every baseline record — the *only* parser coupling between the gate family and the golden framework, and the reason that file imported it at all | **yes** — `./tool/overflow_baseline.sh check` |
| **golden side** (#1339) | `golden_runner.dart` uses its own copy; #1339 deletes it and points the runner here | **yes, offline** — corrected 2026-08-22, see below |

The gate side is a byte-for-byte no-op today, and provably so: all 3,587 rows
across the four frozen baselines are `clean`, with `-` in every incident column,
so nothing exercises the source fields. What changes is only the shape of a row a
*future* overflow would write — `parseOverflowSource` returns
`Map<String, String>`, so `line` serializes quoted, while `OverflowIncident.line`
is an `int`. (An earlier revision of this section called that "rewrites rows in a
dataset #1337 froze byte-for-byte". It does not; the dataset has no such row.)

**#1339's verification is offline — corrected 2026-08-22.** The row above read
"**no** — needs golden-ci artifacts" until this date, which confused *producing*
the data with *verifying against* it. The golden runner preserves the raw
diagnostics strings verbatim: `_writeOverflowReport` at `golden_runner.dart:458`
writes `{'records': …, 'logs': […]}`, and `combine_results.dart:201` carries that
table into the published report as `overflowLogs`. Both parsers are pure functions
of that string, so the difference between them — the golden copy takes the *first*
overflow side it matches, the gate's takes the *worst* — is diffed by running the
two over a stored `logs` array on a developer machine. That is not a weaker check
than a live CI diff, it is a stronger one: a diff of two report runs is polluted by
suite-completion append order, by `logIndex` drift, and by the lost-record race
`golden_runner.dart:404-415` documents and accepts, none of which touch a parser.

**Consequence for sequencing.** Nothing in R2, R3 or R5 depends on the golden
side. Re-checked 2026-08-24: of the **44** `layout-gate` files, **six** import
`golden_framework`, and all six import only `mocks/` (four distinct modules) — and
that residual import is the one real code coupling left, ticketed as **#1361** on
2026-08-22 (§9.4). Both figures were 39 and four on 2026-08-21; the `dev-2.7.0`
merge moved them, and the two new importers arrived without anyone deciding to add
a dependency on golden's fixtures, which is #1361's case restated by arithmetic.
Doing the gate side of the parser separately — split out as **#1351** on
2026-08-21 — took golden-ci off R2's and R3's critical path entirely, and #1339
finishing the job is now a gate-side tail rather than a gate to anything.

**The gate side landed 2026-08-21 (#1351).** `overflow_baseline.dart` reads
`OverflowIncident.file` / `.line` / `.widget` instead of calling the golden
parser, and `grep -rn parseOverflowSource test/` now finds callers only in
`overflow_diagnostics.dart` and its own test. Verified exactly as predicted:
`./tool/overflow_baseline.sh check` exits 0 on all four sweeps, 3,587 cells
identical. The `runDirectory` parameter of `overflowBaselineRecordLine` was
**removed** rather than left unused — an ignored parameter still reads as "this is
what the recorded paths are relative to", and nothing would have caught it
becoming false.

So the epic's "exactly one parser of Flutter's overflow string exists in the repo"
is now met **inside the gate family** — one parser is canonical and one runs — and
partially met repo-wide: `golden_runner.dart` still uses the copy, which is what
#1339 finishes.

**The golden side landed 2026-08-25 (#1339), and the criterion is now met
repo-wide.** `overflow_diagnostics.dart` is deleted. `golden_runner.dart` imports
`golden_framework/overflow_record.dart`, which builds the report record — which
keys, in which order, which omitted — and parses nothing;
`grep -rn 'RegExp' test/golden_test/ test/util/ test/layout_gate/ | grep -i 'pixels\|overflowed'`
returns `incident.dart` and nothing else.

Four things about the swap are worth carrying, because none of them was visible
from the ticket:

1. **The verification data did not exist and had to be made.** #1339 asked for the
   comparison to run offline against a real `overflow_warnings.json`, without
   saying where one comes from — and the two committed golden coordinates
   (`phone480`, `desktop1280`) produce **zero** overflows, so there was nothing to
   compare. `golden_runner.dart:43` takes `--dart-define=screens=<width>` and
   synthesises a device from it, which is how golden CI got `screen1080` on
   2026-08-24; the same define captured 16 records over 6 dumps locally, now frozen
   at `test/fixtures/golden_overflow_warnings.json` with its provenance. It must
   never be regenerated: it is the *old* parser's output, and regenerating it with
   the new one would compare the new parser against itself.

   **That fixture has since acquired a second reader, and it is not a parser test.**
   #1372 (§11.9) needed to know what golden CI's `screen1080` actually finds *in this
   repo*, and these 16 records are the only committed answer: two sites, both outside
   every gate baseline. Read the caveat with them — the capture is `screens=1080`
   **alone**, so it cannot say whether those two sites also break at 320 or 480. The
   "all 53 flags were at `screen1080`" claim is #1368's, from a multi-width CI run,
   and it is cross-repo and uncommitted here.
2. **The corpus cannot exercise the difference the ticket is about.** All 16
   messages name exactly one side, so first-side → worst-side cannot arise in any
   of them. That is the finding, not a gap — it says the swap is invisible on real
   data — and the attribution rule is still written as executable code over the
   corpus, with the two-sided case pinned separately against a live SDK string
   (`ConstraintsTransformBox`, the one shifted box carrying
   `DebugOverflowIndicatorMixin`; `Stack` and `OverflowBox` report nothing).
3. **`pixels` in that report is a *String*, and that decided the design.**
   `test_scripts/overflow_details.dart:61,110` renders it verbatim into a badge and
   into a site key, so `"18"` becoming `"18.0"` is user-visible churn on every
   record. A mirror of Flutter's `_formatPixels` cannot fix it — precision is
   chosen from the *unrounded* value, so `10.04` prints `10` and re-formats as
   `10.0` — which is why `OverflowIncident.pixelsText` carries the matched clause's
   own text. A field on the shared parser for the benefit of the advisory caller
   was the cheaper of the two honest options.
4. **The advisory opt-out is a null check, deliberately.** The shared default for
   an unreadable message is loud (`unparseablePixels` = ∞, which survives every
   tolerance). The report judges nothing, so it omits the amount instead — spelled
   as `if (incident.pixelsText != null)` at the one call site, not as a tolerance
   argument or a lenient mode. A future gate-side caller cannot inherit the
   leniency by omission; it has to write the same three lines and own them.

The deleted parser's oracle held **27 tests** — and counting them is the fifth
finding, because the obvious count is wrong. `grep -c "test("` says 22; five of
the cases are `testWidgets`, and the two that matter most (the real-dump parse,
and all four record-shape cases) are among them. The first draft of this section
said 22, and the error surfaced only when the suite measured **5,404** against a
predicted 5,409 — the gap closing exactly at `5,410 + 11 − 27 + 10`. A count that
reconciles is worth more than a count that is merely plausible, and this one only
reconciled after the recount. (The figure committed at #1339 was **5,405**: the recount is
what turned up the third porting gap below, and porting it added the twelfth
oracle case.)

None of the 27 was deleted with the parser. **15 were already covered case for
case** by `overflow_probe_test.dart`. Of the other 12: **4 moved** there with the
dump transforms they exercise (`stripEphemeralIds` → `stripOverflowObjectIds`),
**3 were ported** there because nothing covered them — a malformed `1.2.3` amount,
a percent-encoded non-ASCII run directory, and a pub-cache path that is *itself*
percent-encoded; that last one is an ordering case (the decode has to precede the
`/.pub-cache/git/` lookup, or a developer whose home directory has a space in it
gets a SHA-carrying absolute path as an allowlist key), and the space and the
pub-cache collapse had each been tested alone but never together. **1 was
superseded** by the behaviour change: `keeps the first side when one overflow
reports two` is now false on purpose, so it was replaced by the assertion that the
worst side wins rather than retired quietly. The remaining **4** stayed behind as
`overflow_record_test.dart` — the record's shape, the key order, the opt-out, and
the fixture comparison.

Counting them before deciding is what kept the swap from arriving with a 27-test
hole or 27 duplicated tests. Recounting them *after* is what found the third gap,
which a coverage number alone would never have shown: the case existed, it was
deliberate, and it was about to be deleted as redundant.

`file:line` is not decoration, and it earns its place here for **one** reason: it
is the correct ratchet key. A coordinate-keyed allowlist invalidates wholesale
whenever a layout is rearranged, whereas a source-location key survives it — which
is why #1341 rekeyed the fixture and why `deadEntryFailure` can tell a moved
exemption from a fixed one.

It *also* happens to be a column golden CI's advisory findings could be joined on
(§8), and until 2026-08-22 this paragraph stated both roles in one breath. That
fusion is how a scout-side deliverable entered a guard-side epic: the two roles
have different owners. The ratchet key is verified by `./tool/overflow_baseline.sh
check` on a laptop; the join is verified by a triage pipeline in another repo,
three hours per round trip. Only the first is this epic's (§9.4).

**But the key is not the whole entry, and #1356's review is where that was
noticed.** The very property that makes `file:line` durable — one location is
rendered by every cell that reaches it — is what makes a bare exemption there too
broad: the coordinate key at least implied *one card at one width*, whereas
`lib/…/view.dart:120` alone says "an overflow of any size at this line, in these
locales, is fine". A 40px defect deferred under a ticket would then absorb a 400px
one arriving later at the same widget, and the gate would report it to whoever
read the log as that ticket's known debt. So an entry is now an object with two
required fields:

```json
"lib/page/x/view.dart:120": {"locales": ["de"], "maxOverflowPx": 41}
```

Three consequences worth carrying into #1342–#1345:

- **The magnitude is required, not optional.** The first entry written under a
  deadline would have omitted it and every entry after would have copied that one.
  The pre-#1356 bare list is refused by name, with the object to write in its
  place printed in the message.
- **The ceiling is checked with `kOverflowTolerancePx` of slack on top**, because
  the gate already has exactly one noise floor and a second number would be a
  second thing to keep true. Every message that mentions an allowance prints both
  halves, so the slack is never found only by reading source.
- **The question a caller can ask changed shape.** `isAllowlisted` takes the
  magnitude as a required argument, so the incomplete question ("is this site
  listed?") is no longer askable; the locale-only question has its own name,
  `ceilingBreaches`, because a breach needs the *opposite* remediation from an
  unlisted site — fix or raise the ceiling, not "add the tag" the entry already
  names.

The committed fixture is `{"tracking": {}, "allowlist": {}}` under either shape,
so none of this was a migration.

---

## 4. Tags

`layout-gate` is carried by **48 test files** (measured 2026-08-26; more files
*mention* the tag, in comments like `test/golden_test/flutter_test_config.dart:9`)
— 38 until #1341 added `test/layout_gate/ratchet_test.dart`, which carries
`layout-gate` **only**: it pumps no cell, so the `overflow` pre-commit selector has
nothing to gain from it. **9** of the 48 have "overflow" in the filename and only
**5** carry the `overflow` tag; the rest are density, readability, form and gesture,
layout blocks, probe self-tests, the ratchet oracle and render-parity gates.
Renaming the tag to `overflow` would therefore mislabel **43** files.

The `dev-2.7.0` merge is what took 39 to 44, and it widened the gap the paragraph
above is about: two of the five new carriers *are* named `*_overflow_test.dart`
(`usp_node_detail_backhaul_overflow_test.dart`,
`usp_device_detail_speed_card_overflow_test.dart`) and neither carries the
`overflow` tag, because neither is one of the sweeps the pre-commit selector
names. So "overflow in the filename" and "in the `overflow` tag" have drifted
further apart — 9 files named for it, 5 tagged with it, and the inclusion runs one
way only: every tagged file is also named for it, and four of the nine named ones
are not tagged (`overflow_probe_test.dart`, `overflow_baseline_test.dart`,
`usp_node_detail_backhaul_overflow_test.dart`,
`usp_device_detail_speed_card_overflow_test.dart` — self-tests of the mechanism,
and per-widget regressions that are not sweeps). Reading the tag off the filename
gets four files wrong in the direction that matters, since each would be added to a
pre-commit selector it does not belong in.

**#1371 moved neither set.** It considered splitting the page sweep into four
cost-balanced shards — which *would* have moved it out of the named set while
leaving it in the tagged one, since a shard is named for its shard letter and not
for what all four do — and the measurement said not to (§11.10). What it added is a
48th carrier of the third kind: `test/layout_gate/page_sweep_suites_test.dart`,
named for neither and tagged with neither, which is the shape every oracle in this
gate has.

**#1349 added one of each kind, which is the cleanest illustration of the split
this section has.** Its sweep, `test/page/_shared/page_surface_overflow_test.dart`,
is named for overflow and tagged with it; its oracle,
`test/layout_gate/families/page_surface_family_test.dart`, is neither named for it nor
tagged with it and is nonetheless what makes the sweep's 416 cells mean anything
(§11.4). Both are `layout-gate`, so both block the PR — which is the property that
matters, and the reason the two tags are not a hierarchy. #1371's
`page_sweep_suites_test.dart` lands on the same side of that line for the same
reason — it reads the page tree as text and pumps nothing — and it is the file that
makes the *pairing* mean something: without it the sweep can drop a page while the
oracle's exact-list pin stays green.

`dart_test.yaml` documents the tag's real meaning — since #1336 landed, in the
name as well as the comment:

```yaml
  # Defensive widget gates that must run in the PR test command (#1183), said in
  # the name since #1336: a PR-blocking defensive layout gate. All 49 carriers
  # are one — density, readability, form and gesture, layout-block, probe
  # self-test, ratchet oracle, sweep-runner oracle, card-gate oracle,
  # page-family oracle, page-roster oracle, page-sweep register, render-parity
  # and overflow. […]
  # NOT excluded by run_tests.sh's --exclude-tags="golden||loc||ui", so a
  # failure here blocks the PR — and tagging one of these `golden`, `loc` or
  # `ui` instead is how a gate leaves the PR command in silence.
  layout-gate:
```

(Abridged — the file also records *when* each count moved, so that a file arriving
with the wrong tag is noticed rather than merged in silence. It read 39 when this
section was written, 44 at the merge, 46 since #1349, 47 since #1382 and 48 since
#1371's page-sweep register.)

Dart test tags are a set, not a hierarchy, so the answer is two tags:

| Tag | Applied to | Purpose |
|---|---|---|
| `layout-gate` | all 50 files (49 before #1488's `stats_legend_rows_test.dart`, the first carrier added because a sweep found something rather than by a tag rename; 39 before #1342 added `sweep_test.dart`; 40 before #1343 added `families/dashboard_card_gate_test.dart`; 41 until the `dev-2.7.0` merge on 2026-08-24 brought three files written against the retired `dashboard-card` name, whose tag had to be renamed by hand — the merge is green either way, which is what makes the carrier count in `dart_test.yaml` worth keeping; 44 until #1349 added the page sweep and its oracle the same day; 46 until #1382's roster oracle, the one carrier that measures no cell — §11.5; 47 until #1371's `page_sweep_suites_test.dart`, the second such carrier; 48 until the *second* `dev-2.7.0` merge, on 2026-08-27, brought #1367's `usp_stats_panel_test.dart` — the **fourth** file to arrive under the retired name and the fourth to be enrolled by a hand rename, which is the carrier count doing the only job it has) | "PR-blocking defensive layout gate" — the semantics the comment already describes |
| `overflow` | the five sweep files only, as `@Tags(['layout-gate', 'overflow'])`. Not `page_sweep_suites_test.dart`, which pumps no cell and therefore stays out of the pre-commit selector — which is why a deleted `runOverflowSweep` call is caught by `./run_tests.sh` and the PR gate and *not* by `--tags overflow` (§11.10) | the fast pre-commit selector |

**The split is checked by arithmetic, not by inspection** (#1342): `--tags overflow`
measures **296** (277 before #1349, 590 after #1343, 2,412 before it), which is exactly
what naming the five sweep files measures, so the framework's own oracles —
`sweep_test.dart`, `families/dashboard_card_gate_test.dart` and
`families/page_surface_family_test.dart` — are provably outside that
selector. Had all three picked up `overflow`, the tag run would read 379
(`296 +39 +28 +16`); when this paragraph was written there were two of them and the
figure was 636 (`590 +35 +11`).
The check is the *equality*, not either literal: both numbers move with every port,
and what must hold is that they move together.

That arithmetic covers the **standalone** readability suites, which are separate
files carrying `layout-gate` alone. It does **not** reach the readability
assertions that live *inside* a sweep file: `@Tags` is a library annotation, so the
chrome suite's seven non-sweep tests carry `overflow` with the rest of their file
and are part of that count — as are the card suite's 23 (**25** since the merge), which is why #1343 left them
in place rather than splitting the file. The tag therefore means "every test in a file that
pumps cells", not "only cell measurements" — and the AC's requirement is about the
suites whose *whole* oracle is legibility, which is what the file split gives.
Prising the seven out would mean a second file sharing the chrome family, which
buys a tidier tag at the cost of splitting one widget's coverage across two
suites.

Both must be declared in `dart_test.yaml`. Neither appears in `run_tests.sh`'s
`--exclude-tags="golden||loc||ui"` (lines 80 / 92 / 96), so both stay
PR-blocking — gating comes from *not being excluded*, which is also why tagging a
sweep `ui` or `loc` would remove it from the gate silently.

`flutter test --tags overflow` becomes the local pre-commit run. `tool/run_overflow_test.sh:18`
drops its hardwired `TARGET_TEST` in favour of the tag.

---

## 5. Contracts that must survive the refactor

1. **`run_overflow_test.sh:162` filters by test name** — `--name "$CARD_ID"`,
   which resolves today through the `group('${spec.id} overflow')` wrapper. The
   card id must remain a group-name prefix. Generating the enclosing group from
   `axisNames.first` satisfies this by construction.

   **Landed 2026-08-21 (#1342), and #1343 should know the exact shape.** The group
   name is the first axis as `name=value`, not the bare value — chrome's groups are
   `screen_px=320`, so the card family's will be `card=connected_devices`. Checked
   against the script rather than assumed: it appends `--name "$CARD_ID"`
   unanchored (`tool/run_overflow_test.sh:199` — **the `:162` above is stale**, from
   before #1336 rewrote the selection), and `flutter test --name` is a substring
   match, so `-c connected_devices` still resolves through the `card=` prefix. An
   anchored or equality-based filter would not, so the prefix is a real constraint
   on #1343 and not merely a tidy convention. **Held at #1343**: the card id is now
   the enclosing `group('card=<id>')`, so the substring still resolves — verified by
   running `-c network_health` and getting 10 tests rather than 99.

   **This contract is why two non-sweep tests were renamed**, which #1343's AC5
   (*"the 23 non-sweep tests in the file are untouched"*) did not anticipate. Both
   profile guards named the card *after* the rest of the name
   (`tab 2 exists on wifi_performance`, `triband data reaches the render (tab 2)`),
   so `-c wifi_performance` selected the 52 profile cells but not the two tests that
   say those cells are pumping the profile at all. They now lead with the card id.
   Nothing they assert changed, and the dataset is keyed on cell ids rather than test
   names, which is why `check card` stayed identical across the rename — but a test
   name *is* the `-c` interface, so this is a deliberate change to it and not a
   tidy-up.
2. **`--dart-define=LIST_CARDS`** (`:133`) prints the registry and returns early.
   Keep it as a family capability, not a framework one.
3. **`--dart-define=LOCALE` / `MIN_SCREEN` / `DUMP`** stay honoured; they are the
   dump tooling's only interface.
4. **`test/fixtures/known_overflows.json`** currently holds
   `{"tracking": {}, "allowlist": {}}` — zero tolerance is already fact, not
   aspiration. Nine `.dart` files name it, but it has exactly **one real reader**:
   `dashboard_card_overflow_test.dart:98`. The five further mentions in that same
   file are remediation text inside failure messages, and the ten mentions spread
   across the other eight files are comments. Re-keying it on `file:line` is
   therefore a one-file change plus a documentation pass.

   **Landed 2026-08-21 (#1341), and the prediction held.** The one real reader is
   now `test/layout_gate/ratchet.dart`, which took the card sweep's place in that
   set of nine; the sweep names the path through `kKnownOverflowsFixturePath` and
   no longer contains the literal at all. **Since #1343 the sweep does not load it
   either**: `CardSweepGate.loadRatchet()` does, from the suite's `setUpAll`, and the
   five remediation mentions moved with it into `families/dashboard_card_gate.dart`. The **fixture bytes did not change** —
   both maps are empty under either key shape, so there was nothing to migrate, and
   an empty allowlist still means zero tolerance. Two behaviours changed and are
   worth carrying forward into #1342–#1345:

   * **A key the ratchet cannot parse now throws** (`OverflowRatchetFormatException`,
     from `setUpAll`, once) instead of being read as "not allowlisted". A leftover
     `card|width|tab[@profile]` key gets its own message naming the old shape. The
     pre-#1341 loader wrapped the load in `catch (e) { print(...) }`, and a printed
     warning inside a 1,898-test run is not a signal — and since #1343 that run
     prints 99 test names, which makes a stray warning easier to see and the throw
     no less necessary.
   * **Dead-entry detection moved from the cell to the run.** One source location
     can be rendered by many cells, so a clean cell no longer proves an entry is
     dead; the verdict is taken once in `tearDownAll` over the union of observed
     sites, and it is **suppressed entirely** when the run measured less than the
     full sweep (`LOCALE`, `MIN_SCREEN`, or a `--name` / `-c` filter, which the
     suite detects by counting declared against measured cells). What that gives up
     is granularity and timing, both stated on `OverflowRatchet.deadEntryFailure`:
     `FlutterError.onError` only ever observes overflows, so "this site rendered
     here and fitted" is unobservable, and a false "dead" verdict on a partial run
     would be strictly worse than a later true one.

   **#1356's review changed the entry itself**, and again the bytes did not move
   because both maps are empty. Three rules the fixture now enforces at load, each
   of which would otherwise be a way for an exemption to say more than its author
   meant:

   * **An entry is one exemption plus the reason for it.** `"tracking"` and
     `"allowlist"` must name the same sites. A note with no exemption documents
     debt the gate is not carrying; an exemption with no note says nothing about
     whether it is deferred debt or an accident, which is the state a ratchet
     exists to prevent. Both are refused by name.
   * **An exemption carries a ceiling** — `{"locales": […], "maxOverflowPx": N}`,
     both required. §3's paragraph on the key has the argument.
   * **`"*"` is checked by which locales are missing, not how many were seen.**
     The dead-entry report compares the sweep's declared locale set against what
     actually overflowed and names the gap, because the two sets are not drawn
     from one vocabulary: a single tag observed outside the declared set makes the
     counts equal while a covered locale never overflowed at all — an over-broad
     `"*"` surviving on arithmetic.

   Dead-entry reporting gained the mirror of the ceiling too: an allowance nothing
   in the run came close to is slack a regression can land in, so it is reported
   with the number to tighten it to. An unparseable measurement is evidence for
   neither side and does not trigger it.
5. **`test/util/app_test_fonts.dart` is shared with `test/golden_test/flutter_test_config.dart`
   deliberately**, so that both font loaders answer "how wide is this text"
   identically. Do not fork it. `test/util/test_viewports.dart` is the second file of
   that shape (#1361, §9.4): the golden `GoldenDevice` sizes and the DHCP card tests'
   `phoneSize` are the same two constants, for the same reason — a measurement shared
   with the baselines is only shared while there is one copy of it.

---

## 6. The cell↔test mapping decision

**Decided 2026-08-20: the framework always groups by every axis except locale, and
loops locale inside one test.** The visible test count is not the figure of merit —
the usefulness of the signal is.

Rationale: locale is universally the highest-cardinality and most aggregatable
axis, and an aggregated failure (`top bar overflowed at 640px in 7 locale(s)`)
is materially easier to act on than seven separate red tests that each have to be
opened. Invariant 3 removes the isolation cost that would otherwise make this a
trade.

Measured consequences for the card sweep:

| | Before | Projected | **Landed (#1343)** |
|---|---|---|---|
| Pumped cells in the main sweep | 1,898 | 1,898 (unchanged) | **1,898 ✓** |
| Per-cell assertions (tolerance, ratchet, report row) | 1,898 | 1,898 (unchanged) | **1,898 ✓** |
| `flutter test` tests, main sweep | 1,898 | 73 | **73 ✓** |
| `cell count` pins | 0 | 1 | **3** — required per family, and there are three |
| Other tests in the same file (tab registry 18, normal-band meta 3, profile guards 2) | 23 | 23 (untouched) | **23 ✓** |
| Tests in the file | 1,921 | 96 | **99** |
| `./run_tests.sh` total | 7,339 | 5,514 | **5,539** |

**Re-measured at the `dev-2.7.0` merge (2026-08-24), and four of the seven rows
moved** — none of them by a decision this table records. Pumped cells and per-cell
assertions **1,898 → 1,924**, main-sweep tests **73 → 74**, other tests in the file
**23 → 25**, the file **99 → 102**, `./run_tests.sh` **5,539 → 5,310**. The count
pins stay at 3. The decomposition still closes: `74 + 3 + 25 = 102`. Everything in
that list is #1321 arriving through `UspWidgetSpecs` — one threshold produced the
74th coordinate, and the two new file-level tests are the fixture-freshness pair
(§9.5's F9 is what they are worth).

Every figure in the first two columns was re-measured 2026-08-21; the third was
measured 2026-08-22, after the port. The decomposition is exact — 73 non-locale
coordinates × exactly 26 locales, no ragged group — so this is a clean regrouping
and not a merge of unlike things, and the totals close without a remainder:
`1,898 + 23 = 1,921` before, `73 + 3 + 23 = 99` after.

**Two rows landed above the projection, and both are additions rather than
misses.** The count pin is one per family, not one per file, because #1342 made
`expectedCellCount` a required parameter — and the card sweep is three families,
since the dataset keys `card.width` / `card.normal_band` / `card.profile`
separately and `family.name` is that key. And the gate total is 22 above 5,514
because the port wrote its own oracles: 11 cases in `sweep_test.dart` for the
`judgeCell` hook and the three-way count decision, 11 in
`families/dashboard_card_gate_test.dart` for the ratchet consult, the failure prose
and the declared-vs-measured arithmetic. The four rows this table was a claim about
are exact; what it did not predict is the cost of proving them.

**Only the last row moves with unrelated work**, and it has moved seven times
already: 7,144 when this table was written, 7,200 after #1337, 7,217 after #1338,
7,221 after #1351, 7,229 after #1340, 7,260 after #1341, 7,286 after #1356's
review, 7,339 after #1342, **5,539 after #1343**, **5,222 after #1344/#1345**,
**5,223 after #1348** and **5,310 after the `dev-2.7.0` merge** (§1.2, where the 87
are itemised). The four
rows above it are properties of the card sweep and are the ones a port is signed
off against; the gate total is a subtraction from whatever the suite measures on
the day, so #1348 must re-derive it rather than assert on the literal 5,319 the
epic's acceptance criterion still names. The last two ports moved it downward only
— 317 (`274 + 43`) of pure regrouping, and no oracle of their own, because the
runner they stand on was already proved by #1342 and #1343 and neither port grew it.

The non-sweep remainder is worth naming exactly, because it is what the port must
leave alone: **18** tab-registry meta-tests (six cards asserting their tab count,
twelve asserting they are single-view), the **3** `normal band coverage`
meta-tests, and **2** profile guards. The mutation table is a comment, not a test —
an earlier revision of this table counted it and put the remainder at 24.

**25 since the merge**, and the two arrivals are a different kind of test from the
other 23: `$_sharedFixturePath has no DateTime literal` greps the fixture's own
source, and `dhcp_reservations renders it (tab 0)` counts three duration strings in a
pumped card. Neither measures a box. They are here because #1321 proved a fixture can
go stale silently and every cell keep reporting clean — so the file now guards its
inputs as well as its geometry, and F9 (§9.5) is the measurement that says those two
are the *only* guard.

**The two profile guards are one existence check and one data-profile test**, which
is not what the ticket and this section said (*"2 triband existence checks … no
data-profile test lives in this file"*, corrected here after #1343's review). The
first pins that the tab a profile sweeps still exists on the card; the second pumps
the profile at one desktop coordinate in `en` and asserts its markers reach the
tree. The second is the load-bearing one — it is what stops the 52 `card.profile`
cells from pumping the default fixture and reporting green, which is why
`CardProfileFamily.onCardSettled` is empty rather than re-checking it 52 times. The
total of 23 was right either way; the itemisation that says what must be left alone
was not.

**The risk this creates, and the mitigation.** Visible test count falls by 96%.
After that, "deliberately regrouped" and "accidentally stopped enumerating 800
cells" look identical in the report. That is the failure mode #1321 already
demonstrated in another form: a DHCP fixture whose lease expired in 2024 turned a
red gate green and nothing said so. Hence the `test('cell count')` in §3.4 —
`family.enumerateCells().length` pinned as a literal, in the same spirit as
`dashboard_card_probe_geometry_test.dart` pinning the column mapping. **Without
that test this section's change is not safe to make.**

**Landed 2026-08-21 (#1342) as `expectedCellCount`, a required parameter** — not a
defaulted one and not derived, since `widths.length * locales.length` would be the
enumeration restating itself. The same test also runs
`overflowSweepEnumerationProblems()`, which closes the three holes underneath the
count: a cell that does not carry the declared axes or carries them out of order
(the id is the axes in insertion order, so either renames every cell), two cells
sharing one id (the second is counted but not measured — it overwrites the first's
row and its freshness key), and a family declaring `locale` as an axis. A count of
312 means 312 measurements only while all of that holds.

**#1343 found the one case where pinning the count is the wrong thing to do**, and
it is the case the card sweep introduced: `--dart-define=LOCALE=de` narrows the
enumeration itself, so a 1,638-cell pin fails on a run that is behaving exactly as
its operator asked. Neither branch of the obvious fix is acceptable — a pin
computed from the filter is the enumeration restating itself, which is what
`expectedCellCount` exists to prevent, and dropping the pin under a filter silently
turns the only defence against coverage loss off. So the family answers
`enumerationGaps()`, and a non-empty answer makes the count test **skip with the
reason in it**: both counts, every gap, and the sentence that matters — *the pin is
a claim about the whole sweep, so it is not checked here; run the sweep unfiltered
before reading a green count as coverage.* This is `OverflowRatchet.coverageSkipNote`'s
rule applied one level up, and for the same reason: a narrowed run must not be able
to *assert* anything about coverage, in either direction.

**That skip opened one hole, and #1343's review closed it.** A gap explains
measuring *less* than the pin; it never explains measuring nothing.
`--dart-define=LOCALE=zz` matches no shipped locale, so `cardSweepLocales` is empty,
all three families multiply out to **zero** cells, and every pin would skip with a
perfectly accurate note — a green suite that rendered nothing at all. So the
decision is three-way, not two (`overflowSweepCountAction` in `sweep.dart`): pin,
skip, or **fail** when the enumeration is empty against a non-zero pin. It is a pure
function precisely because the count test cannot be observed — `runOverflowSweep`
declares it at top level and no test can assert that another test skipped — so the
decision is the part made reachable, and `sweep_test.dart` covers all three
branches.

**One over-breadth is accepted and named**: `CardSweepGate.enumerationGaps()` is
gate-global, so a `MIN_SCREEN` that only moves `card.width`'s widths also skips the
pins for `card.normal_band` and `card.profile`. That errs toward skipping a check
rather than failing a legitimate run, which is the safe direction here, and the two
defines are dump-tooling interfaces that no CI run passes. Per-family gaps would be
the fix if a third narrowing ever lands.

**The policy is not "fewer tests", and the first port proves it.** Chrome's sweeps
went 24 → 50 visible tests at 1,248 unchanged cells, because its header had been
aggregating `mode` — an axis — inside a per-width test, and the policy groups by
every axis except locale (§1.2). The card sweep moves the other way, 1,898 → 73
(**landed 2026-08-22, #1343**). Both are the same rule applied to
differently-shaped suites.

Cost: the card sweep loses 1,898 per-locale test names in favour of 73 group
names plus aggregated reasons. Reversible, but reverting means touching every
family again.

---

## 7. What the framework deliberately does not absorb

- **Grid geometry** (`dashboard_card_probe.dart`'s math and its monotonicity
  proof) — card-family private. Forcing a card-shaped model onto non-card
  surfaces is exactly how `OverflowReportItem` came to demand `cardId`,
  `columnSpan` and `recCols` from things that have no span.
- **The normal-band groups, the tab-registry meta-tests and the profile guards**
  (23 tests: 18 + 3 + 2, itemised in §6) — hand-written `group`s in the card suite, not part of any
  sweep. The mutation table is a *comment* in the same file rather than a test,
  and R5 (#1348) is what keeps it honest.
- **The readability probes** (7 suites) — they keep `layout-gate` and do **not**
  get `overflow`. Their oracle is a different question ("is it still legible")
  and merging the two would blur both.

  But `onCellSettled` is a **required** parameter with no default, because a
  sweep that only checks overflow can be fully green while text is truncated to
  nothing — measured: four cards pass at 191px rendering unreadably, and the
  gate is blind to it by construction.

  **What "required" buys is the declaration, not the assertion** — §9.5 measured
  the difference and #1364 closed it. An emptied body was killed by nothing at
  all: 102 of 102 card tests green, all four baselines identical, while paired
  with the normal band's threshold mutation the killers fell from 10 to 1 and 234
  cells measured a form their coordinate did not name. The fix was to stop asking
  the body for the one premise that is a value: `CardSweepCell.expectedDensity`
  (plus the reason it holds) is declared per cell and checked by
  `CardOverflowFamily.onCellSettled` for all six card families, which is the move
  `expectedCellCount` made for coverage. So the two empty bodies are now distinct
  by construction — a cell declaring no premise is *answering* — and the pairing
  is back to 10 killers with the family's reason quoted in each.

  Writing `(t, c) async {}` is therefore still allowed, and still has to say why
  in its doc comment: everything a declared value cannot carry — readability,
  structure, gesture — remains the family's business, and #1240 AC1 owns the four
  unreadable cards above.

  **#1349 is the first family to decline per-cell readability with a reason that had
  to be argued rather than asserted, and the argument cost it a guard.** A page-wide
  ellipsis check fires on the many labels that are *designed* to ellipsize (device
  names, SSIDs, lease hostnames), so the verdict would be unactionable; and the one
  string a page owns itself, `UiKitPageView`'s title, is `maxLines: 1` inside a
  `Tooltip`, so asserting on it is a test that cannot fail. What the decline does
  **not** cover is a site the pilot's own fix changed: the `Flexible` in
  `usp_dhcp_reservations_detail_card.dart` turned an overflow into a *wrap*, which is
  precisely the degradation this section exists to catch and which every cell in the
  family is blind to. So that site carries a hand-written guard in the sweep file —
  both widths the defect appeared at, all 26 locales, `isTextClipped` and
  `hasSplitToken`, and its own premise pinning that some locale really does wrap
  (16 of the 52 coordinates do; `ar` onto four lines). The pattern to copy is not
  "pages decline readability"; it is **decline the sweep, guard the site you
  changed**.

  **Both blindnesses named above were also invisible in every artifact the family
  produced**, which is a separate problem from being unasserted. The card sweep's
  PNG pair is written downstream of `if (significant.isEmpty) return null`, so a
  green tree yields zero images and there was nothing to *look at* for a cell that
  passed. `./tool/overflow_baseline.sh shoot <sweep> <pattern>` (#1337's fourth
  subcommand, [overflow_baselines.md](overflow_baselines.md) §1) photographs cells
  by cell-id pattern rather than by verdict, and links them into a report of the
  same run: `shoot card 'px=191|tab=0|locale=en'` is the four unreadable cards in
  nine images. It asserts nothing and changes nothing — the capture sits between the
  measurement and `judgeCell`, inside a `RepaintBoundary` *outside* the per-cell
  `KeyedSubtree`, and swallows its own errors because invariant 3 would otherwise
  attribute a mistyped directory to every cell. So it does not close #1240 AC1;
  it makes the manual half of that work possible at all.

  The verdict-driven selector, `shoot <sweep> failed`, is the same mechanism pointed
  the other way, and it is what a red sweep wants: exactly the cells that failed,
  photographed, beside the rows that failed them. It is worth naming here because it
  is the one mode that pays a structural cost — the boundary must exist before the
  pump, when no verdict does, so every cell is wrapped and most wrappers are
  discarded. That the wrapping moves nothing is not assumed: a `failed` shoot of all
  five sweeps at `83e90159-dirty` reproduced all 4,032 committed rows exactly.

---

## 8. Scout and guard, and the `file:line` join

```
        DISCOVER (scout)                                HOLD (guard)
   golden CI · separate repo                       local · pre-commit
   26 locales × 4 devices                          tag: overflow · 30s
   advisory · has baselines                        zero tolerance · no baseline
   oracle: "same as last time"                     oracle: "always 0"
   launderable via --update-goldens                not launderable; guards new pages
            │                                                ▲
            │ overflow_warnings.json → OverflowDetail          │ graduation rule:
            │ (carries file:line into the report rows          │ a surface earns a probe
            │  at combine_results.dart:181, since #1197)       │ only after it is at 0
            ▼                                                 │
   ┌──────────────────────────────────────────────────────────────────────────┐
   │  join key = file:line                                                    │
   │  ──────────────────────────────────────────────────────────────────       │
   │  in CI, not in the gate  → candidate for a new probe (~135 today)         │
   │  in both                 → the gate is doing its job                     │
   │  in the gate, not in CI  → the gate reaches where CI cannot (#1328's band)│
   └──────────────────────────────────────────────────────────────────────────┘
```

The two oracles are not redundant, and the difference is why both exist:

- **Overflow's correct answer is 0, always.** No reference image is needed, so it
  can guard a brand-new page, and nobody can launder it.
- **Golden's correct answer is "the same as last time."** It needs a baseline,
  which is what lets it discover territory nobody thought to probe — and also
  what lets whoever last ran `--update-goldens` bless a regression.

**The scout's two matrices are not the same, and only one of them finds anything.**
`golden_test_config.dart:85` falls back to `[Locale('en')]`, so a golden run on a
developer machine sweeps **one locale**; golden CI's `daily-verify.yml:90` calls
*this repo's* `run_golden_verify.sh -l <26 locales> -s 480,1280`, so it sweeps
**26**. (Corrected 2026-08-22: the difference is the locale list, not the device
list — `-s 480,1280` is byte-identical to `run_golden_verify.sh`'s own default, and
a suite declaring custom devices keeps them either way through `_resolveDevices`.
An earlier revision of this paragraph read "26 by four", which does not reconcile
with the workflow.) Measured 2026-08-21, the local run costs 2m13s and reports
**zero** overflow — `goldens/overflow_warnings.json` is not even created — because
every one of the ~135 coordinates that pipeline has found is locale-driven (`fr`,
`fr_CA`, `fi`).

So the scout has no local baseline to capture, and **verifying the scout's output
means verifying against a CI artifact**. That is a true statement about the scout,
and it is why #1337's baseline mechanism is scoped to the four local sweeps only.
It is *not* a constraint on this epic, and reading it as one was the mistake
corrected on 2026-08-22 (§9.4): the join in the box above is a triage improvement
whose whole benefit lands in the other repo, so it is owned by a golden-facing
ticket rather than by the guard. Nothing the guard asserts about itself needs a
golden run — which is what lets the epic's own acceptance (#1348) be a laptop
command instead of a three-hour round trip.

Advisory is the *right* setting for the scout and the *wrong* one for the guard.
The graduation rule follows: a surface gets a local probe only after it has been
fixed to zero. Adding a probe to a surface that still carries debt would force a
second allowlist into existence, which is precisely what the empty
`known_overflows.json` exists to avoid.

**The rule now has a second, independent justification, and it is a price** (#1349,
§11). It was written as a purity constraint — one ratchet, not two. The page pilot
measured what the constraint happens to buy: a whole page costs **7.8s** in the gate,
so the 43 remaining page views cost **5m37s** against a PR gate that is under three
minutes. Graduating a class of surfaces at once is not affordable at any level of
tidiness, so a per-surface opt-in is the only shape available — and the graduation
rule is what orders the queue. The two rules therefore compose rather than compete:
a surface joins when it is fixed, and the budget in §11.3 says when to stop adding.

**And the "in the gate, not in CI" cell of the box above has a second entry.** #1349
found `usp_dhcp_reservations_detail_card.dart:31` overflowing by up to 141px at 320px
and 601px, in `ar` and `ru`. The scout sweeps 480 and 1280; the card is clean at both,
so no amount of golden CI would have reported it. That is the concrete form of "the
gate reaches where CI cannot", and it is the first instance this mechanism found on
its own rather than confirmed after a bug report.

---

## 9. Migration

### 9.1 Branch position, and the one conflict that is accepted

The refactor is built **on top of `fix/1314-1328-chrome-overflow`**, not on
`dev-2.7.0`. That branch already carries #1314/#1328 and the chrome sweep — R3's
second input — so stacking removes any need to merge it first, and its PR is
deliberately deferred (decided 2026-08-20).

One dependency does not dissolve. **PR #1325 is open** (`fix(dashboard): stack the
DHCP Active Leases row and declare its threshold (#1321)`, base `dev-2.7.0`) and
modifies `dashboard_card_probe.dart`, `card_data_profiles.dart` and all three card
sweeps — which is every file R3's card port rewrites. The conflict is **accepted
and deferred**: R3 lands here first, and the merge is resolved once, when #1325
goes in. Whoever resolves it should treat #1325's side as authoritative for card
data and thresholds, and this branch's side as authoritative for structure.

### 9.2 The four steps

Each is individually green. R1–R4 were the original plan; **R5 was added
2026-08-21** because a port matching its own baseline is necessary and not
sufficient (§9.3). **R4 then left this epic on 2026-08-22** (§9.4), so the plan is
**R1 → R2 → R3 → R5 → pilot**: its row is kept below, struck through, because two
other rows refer to it and because the reason it left is the document's own
correction rather than a change of mind about the work.

| Step | Content | Verification |
|---|---|---|
| **R1** | Tag swap: the old card-shaped gate tag becomes `layout-gate` on 38 files (37 when this row was written; #1337 added the 38th); add `overflow` to the sweeps; `dart_test.yaml`; `run_overflow_test.sh` consumes the tag; prose (`SKILL.md` ×10, `dashboard_density_design.md` ×5, `dashboard_framework_overflow_investigation.md` ×1, `doc/theme/unicode_glyph_coverage_decision.md` ×1, `test/golden_test/flutter_test_config.dart:9` comment). No behavioural change. | `./run_tests.sh` reports the same total as before the swap; `flutter test --tags overflow` selects the four sweeps only |
| **R2** | `test/layout_gate/` spine: merged parser (with `file:line`), `surface.dart`, `collector.dart`; old paths re-export. Then **#1351** drops the gate's own last call into the golden parser (`overflow_baseline.dart:185`). Deleting the duplicate in `overflow_diagnostics.dart` and pointing `golden_runner.dart` at the shared one — with the advisory caller opting out of the loud-failure default **explicitly**, so a future gate caller cannot inherit tolerance by omission — **moved out of R2 on 2026-08-21 as #1339** (§3.5) — to R4, then out of the epic's critical path with it on 2026-08-22 (§9.4). The move itself stands: nothing in R2 or R3 needs the golden runner to have changed parsers. The *reason* recorded for it — "verifiable only against golden-ci artifacts" — was wrong, and §3.5 corrects it. Revised 2026-08-21: the chrome suite *does* change here, collapsing its seven hand-copied surface blocks, because otherwise this step has no verification signal of its own. The card suites still do not. **Landed 2026-08-21** (#1338 → #1351 → #1340). | family still green; count **7,229** after all three (7,217 at #1338 — its own 17 parser tests being the whole delta from #1337's 7,200 — then +4 at #1351 and +8 at #1340), and no existing test moved; `overflow_probe_test.dart` extended for the new fields, including a real Flutter overflow whose `file:line` is asserted against the line the `Row` is written on, 3 tests pinning `toString()`, and #1340's 8-test surface group whose six mutations all have recorded killers; chrome's failure set unchanged; #1351's and #1340's swaps both verified by `./tool/overflow_baseline.sh check` exiting 0 on all four sweeps, 3,587 cells identical — **entirely local**, since #1339 left with the golden runner (and, per §3.5, is verifiable locally too) |
| **R3** | `runOverflowSweep` + `OverflowSurfaceFamily`. Port **chrome first** (31 tests → 57, no ratchet, no report — the proof, **#1342, landed 2026-08-21**), then the ratchet re-key (**#1341, landed 2026-08-21 ahead of the runner** — it is a module extraction plus a key change, and neither needs `runOverflowSweep` to exist), then the card family last because it carries ratchet, report and PNG dumps: main sweep (1,921 tests, **#1343, landed 2026-08-22**), forced-form (80 → 37, **#1344**) and popup (354 → 80, **#1345**), both landed 2026-08-22 in one pass over one shared cell type. **Four tickets, not one** — see the note below the table. | `./tool/overflow_baseline.sh check <sweep>` exits 0 against #1337's pre-port baseline — cell counts and verdicts compared by diff, not by eye; `./run_tests.sh` legitimately drops by **1,822** (`1,921 − 99`) from whatever it measures at the time — **5,539** from #1342's 7,339, not the epic's literal 5,319 — with a `cell count` test per family pinning 1,638 / 208 / 52. **#1343 is verified and closed:** `check card` reports **1,917 cells identical**, the card suite is 99 tests green, `dashboard_card_gate_test.dart`'s 11 cases pin what a green sweep cannot reach (the ratchet's tolerate / block / ceiling-breach branches, the paste-ready entry, and declared-vs-measured), `sweep_test.dart` grew 11 for the `judgeCell` hook and the three-way count decision, and all four dump-tooling contracts of §5 were exercised end to end — `-l` still lists 18 cards, and `--name network_health --dart-define=LOCALE=de --dart-define=DUMP=3 --dart-define=MIN_SCREEN=400` still writes `overflow_report.html` and `.md`. **One path could not be exercised locally**: no card overflows today, so the PNG pair and the report row — both reached only when a cell has a significant incident — ran their surrounding code but never their bodies, exactly as before the port. **The port's own review then found four things the baseline diff could not**, all fixed before it landed: a narrowing that matches nothing left every pin skipped and the suite green over zero measurements (now `overflowSweepCountAction`'s third branch, with an oracle case); the report row judged its re-measured screenshot against `kOverflowTolerancePx` while the cell beside it used the sweep's `tolerancePx` (now carried on `OverflowCellVerdict`); `dart_test.yaml` still documented 40 carriers and 2,412 tests; and the three families each re-declared the `gate` field, the cached enumeration and the `enumerationGaps` delegate, where a fourth that forgot the last of those would have pinned a subset as the whole sweep (now a private `_CardFamily` base that also pays the `CardSweepCell` cast once). **#1342 is verified and closed:** `check chrome` reports 1,248 cells identical, its two counts are pinned as the literals 312 and 936, `sweep_test.dart`'s 27 cases pin the three invariants (invariant 1 and invariant 3's build-phase half each by an executed mutation), and the **negative check** — #1328's fix reverted in `lib/` while the ported sweep ran — put 601px red in 22 locales, 640px in 13 and 700px in 2 with 320/375/480/600 and 768–1280 all clean, which is the band §2 says is not monotone, recovered by the framework rather than by the hand-written suite. #1341's own share is verified without any of that: `ratchet_test.dart` proves the allowlisted-passes / not-allowlisted-fails / dead-entry-reported triple against a string, and the card sweep's 1,921 tests and its `card` baseline were both unchanged by it (#1343 then regrouped the tests and left the baseline alone). **#1344 and #1345 are verified and closed, in one pass:** `check popup` reports **347 cells identical** and `check forced_form` **75 cells with exactly six ids renamed** — the skeleton rows gaining the `|locale=en` the runner appends by construction, re-captured and stated in the ticket — the two suites are 37 and 80 tests green, `check card chrome` is still identical (the shared cell type moved without moving a measurement), and the gate falls to **5,222**. Neither port needed an oracle of its own: the runner and the three invariants were already proved at #1342/#1343, so the only new code is enumeration, and the baselines are what prove the enumeration. **The ports' own review found three things the baseline diff could not**, all fixed before they landed and none of them a measurement: the popup families re-derived each card's narrowest width *per cell* rather than per card, so a 26-locale family paid `narrowestCaseFor`'s 320-to-2560 scan 52 times per card at declaration (now one `_bandCells(locales)` both width-path families call, which is also the duplicated comprehension gone); the two dialog families each carried the same tap-and-assert body, where the argument for the tap being inside the hook is the thing that must be said once (now `_openPresentation`); and `forced_form_card_family.dart` was one line off `dart format`. `check popup` is identical across all three. **The residual risk these ports were reported with turned out not to be one.** The runner claims the binding's pending exception after `onCellSettled` where `probeCardOverflow` never did, and the review read that as "a benign pending exception from the dialog tap would newly fail". It cannot: an untaken pending exception fails the test it happened in either way — checked directly after the ports landed, bare and through `probeCardOverflow`'s own `after:` hook, both red. What the claim describes is a change to the **dataset**, which §3.4, the decision log and the oracle's own comment all had right: without the two lines the cell's row is written `clean` for a tree that threw, and the grouped test dies with a bare stack instead of an attributed failure. So there is nothing here for #1348 to carry — and the 78 tapped cells raise nothing today in any case |
| ~~**R4**~~ | ~~Report rows carry file / line / side / pixels / occurrences; plus #1339's parser deletion; plus a collector re-key in `PrivacyGUI-golden-ci`.~~ **Left this epic 2026-08-22 (§9.4)**, split in two. Its report half is **#1346, now standalone and golden-facing** — and its first acceptance criterion was already met by **#1197** (`83758c5c`, PR #1209), which has carried `overflowSites[]` at `combine_results.dart:181` since 2026-08-07, so what is left there is read-time normalisation, the join demonstration and the collector follow-up (§1.3). Its parser half is **#1339**, which stays a **gate-side finishing ticket** — one parser repo-wide is the gate's own invariant, and §3.5 shows its verification is offline. | #1339: both parsers run over a stored `logs` array, every difference attributed first-side → worst-side, **no golden run** (§3.5). #1346's verification is golden CI's and is no longer this epic's acceptance |
| **R5** | Acceptance (#1348). Part A: `./tool/overflow_baseline.sh check` exits 0 for all four sweeps against the committed baselines (`4fb1ac5e-dirty`; `chrome` `785c6f67-dirty`). Part B: every row of the card suite's existing mutation table re-run, plus one executed mutation per framework invariant — keyed subtree removed, surface teardown dropped, per-cell exception allowed to propagate, a coordinate dropped from `enumerateCells()`, tolerance at 1.9/2.1px, a dead allowlist entry, `onCellSettled` omitted, #1328's fix reverted. **#1342 offers four of those rows a recorded killer; whether R5 accepts them or re-derives them is #1348's call, not #1342's** — an inherited killer was executed against a framework one ticket old, and R5's job is to ask the question again of the framework three ports later. The four, with what killed each: keyed subtree removed (`sweep_test.dart` INVARIANT 1, and only that case); a per-cell exception propagating (INVARIANT 3, which also asserts the next locale is still measured); an error raised while *building* a host, which is invariant 3's other half and reaches the binding rather than any `catch` (INVARIANT 3's second case — removing `tester.takeException()` from the runner fails it with a bare stack, which is exactly the report the fix exists to prevent); and #1328 reverted (the 601/640/700 band, red in 22/13/2 locales). A fifth row changed shape rather than gaining a killer: `onCellSettled` omitted cannot be *executed* as a mutation, because the member is abstract and a family that skips it does not compile — so R5 should either record it as compile-time-enforced or replace it with a mutation that can run, e.g. a hook body emptied. Part C: §1.2's cost table re-measured. | every mutation has a recorded killer; a mutation killed by *nothing* becomes its own issue rather than vanishing from the table. **Verified 2026-08-22 (§9.5):** 18 mutations executed, all four baselines identical at 3,587 rows, the gate at 5,223 with every disappearance named, and §1.2's four clock rows re-measured. Two mutations survived. The significance filter's `>`/`>=` boundary was **closed** by one new oracle case rather than filed, because the ratchet grants the same figure inclusively and a flip would have made 2.0px unexemptable. An **emptied `onCellSettled` is killed by nothing at all**, and was filed as **#1364**: paired with row 3 it takes that sweep from 9 killers to 1, so the framework's guarantee was that the hook *runs*, not that it asserts. **#1364 closed it on 2026-08-24** by moving the one premise that is a value onto the cell (`CardSweepCell.expectedDensity`, checked for every card family), which restores the pairing to 10 killers and leaves all four baselines identical — §9.5. R5's own prediction about this row — "record it as compile-time-enforced or replace it with a mutation that can run" — resolved to both. **F9 then ran on 2026-08-24**, when the `dev-2.7.0` merge made #1348's one unrunnable row available: reverting #1321's DHCP fixture fix is killed by 2 tests of 1,362 and by **no swept cell**, so the nineteenth mutation is the one that found a structural blindness rather than confirming an invariant (§9.5). **F10 and F11 then ran the same day, aimed at #1364's own closing note, and reopened this row in two further shapes**: the `find.byType` two forced-form families held (emptied, killed by nothing; paired with a density fall-through defect, **7 killers → 0**, and the popup form being the *smaller* of the two forms is why the sweep still passes), and the tile-tap two popup families held — which was not an assertion at all but the **production of the measured surface**: emptied, the popup suite is 80 of 80 green *and* `check popup` reports 347 cells identical while 78 of them measure a tree another family already covers. **#1366 closed both on 2026-08-24** with `widgetPremises` / `openWith` on the cell, checked by the framework, and an oracle that pins which families declare them (17 cases → 28); the pairing is 7 killers again and all four baselines stay identical at 3,616 (§9.5) |

The pages pilot is sequenced after **R5** — the acceptance step, not merely the
last port — so that the third family arrives to one framework that has been proved
both invariant *and* still capable of failing. (This sentence read "not merely after
R4" while R4 was the last step; the point was always R5's mutation pass, and R4
leaving the epic does not move the pilot one ticket earlier.) Two pages only, one
cheap form page and one provider-heavy page, both at zero beforehand per §8's
graduation rule.

**R3 is four tickets** (#1341–#1345), not the one step the table's single row
suggests. The two secondary card files are not one sweep each: the forced-form
file holds three sweep shapes and the popup file another three, each with its own
axes and host, across ~1,050 lines. One ticket would not fit a single context
window.

**#1344 and #1345 in fact shared one seam and were done in one pass**, which the
split had not foreseen: both files' cells are the same shape as the card sweep's, so
both needed `CardSweepCell` widened the same way (a pinned density, a card override,
a screen height independent of the card's box). Two agents would have collided on
it. It moved to `families/card_sweep_cell.dart` with the new `CardOverflowFamily`
base — six families across three suites now depend on it, and #1343 had left it
inside `dashboard_card_family.dart`, whose own header says that file is the
enumeration and the verdict and nothing else. The move also broke the pre-existing
family↔gate import cycle, by lifting the PNG-dump key allocation out of the cell's
factory into `_CardFamily.newRepaintKey()` — behaviour-preserving, because the dump
is written from the report row and the report row is the width sweep alone.

**A local golden run produces nothing to compare, and only one of R4's halves
cared** (rewritten 2026-08-22; this paragraph asserted that *both* halves were
CI-bound, and that assertion is what put a three-hour round trip in front of this
epic's acceptance). The fact is unchanged: a full local golden run takes 2m13s and
writes **no `goldens/overflow_warnings.json` at all**, because the local run sweeps
one locale where CI sweeps 26 (§8) and every coordinate that pipeline has found is
locale-driven.

What follows from it is narrower than what was written. **#1346** does need CI data,
because its subject *is* the scout's rows — and it is now a standalone golden-facing
ticket, where that cost is ordinary rather than blocking. **#1339 does not.** Its
subject is a parser, the raw diagnostics strings are stored verbatim in
`overflow_warnings.json`'s `logs` array, and running two pure functions over a
stored string is not a CI operation (§3.5).

Either way the input must be normalised rather than trusted, and for reasons that
have nothing to do with where it is read: the merged parser reports the **worst**
side where the golden copy reported the **first**, so any multi-side incident
legitimately changes; and the file is written read-merge-append-write, so it is
never truncated, its record order is suite-completion order, and its `logIndex` is
an insertion-order integer. That is a stated precondition on #1346, and it is the
reason #1339's offline diff over `logs` is the *better* check rather than the
cheaper one.

### 9.3 Why R5 exists, and one thing it must not trust

R1–R3 each verify that a port reproduces its own baseline. That is necessary and
it is not sufficient, because **the cheapest way to pass all of it is to measure
less**: a framework that quietly stops enumerating a coordinate, stops resetting
the surface, or swallows a per-cell exception will match a baseline that was
captured from the same defect. Large, green and blind are not mutually exclusive.

#1337 closes the first of those three, and part of the third. Its dataset records a
clean cell as a *row*, so a coordinate that stops being enumerated is a missing row
the diff calls out as lost coverage; and each row states whether its pump finished,
so a cell that raised before laying anything out reads as `error` rather than as a
coordinate that fits — which is the same lie one level in, and the one an
exception-swallowing port would otherwise tell for free. What it cannot see is a
surface that leaks between cells, or an exception swallowed *below* the pump while
the tree still builds: both produce a full row set with the same verdicts. Those
need an executed mutation, which is Part B.

The precedent is in this repo already. The card suite's mutation table (a comment
block in `dashboard_card_overflow_test.dart`, five rows) exists because of exactly
this. Its row 1 mutates `usp_network_health_card` so a metric row takes a fixed
`width: 140` instead of `Expanded` — a real defect — and records that the main
width sweep saw **nothing**, while 26 of 26 `network_health` tab-0 normal-band
cases caught it. The biggest sweep in the file was the blind one.

**R5 must re-derive that table's case counts rather than trust them**, because
three of them no longer reconcile with the code:

| Row | Claim | Re-measured 2026-08-21 |
|---|---|---|
| 2 | normal-band sweep goes `208 → 130` | **exact** — 208 = network_health 78 + five single-coordinate cards × 26; dropping `normalAbove` removes the 78 |
| 3 | "208 of 208 sweep cases" | **exact** |
| 5 | threshold coordinates `8 → 6` | **exact** — 3 network_health tabs + 5 single-view cards; collapsing network_health to single-view gives 6 |
| 1 | "the 1,698-case main sweep", "3,213 other cases carrying the tag" | **does not reconcile.** The main sweep is 1,898 cells (1,690 outside the normal-band groups, 1,638 also outside triband), and the whole tagged family is 1,615 tests (3,270 when this row was written, before #1337; 3,300 after #1338; 3,340 measured 2026-08-21 after #1351, #1340 and #1341; 3,362 after #1356's review; 3,415 after #1342; **1,615 after #1343 regrouped the card sweep**) |

Rows 2, 3 and 5 are arithmetic against structures that still exist, and they are
exact. Row 1's two figures are cross-suite totals from an earlier state of the
tree, and re-running that mutation after the port will produce different numbers.
The row's *conclusion* — that the main sweep was blind to a defect a smaller group
caught — is what matters and is unaffected; the counts are not evidence any more.

**Re-derived on 2026-08-22, and the caution was right about more than row 1.** All
five rows were re-executed against the ported code and three of them gained killers
the pre-port table said they could not have — including row 2, whose entry argued the
cell count "stays green *if the pin is edited to match*". The re-derived table lives
where it is asserted (`dashboard_card_overflow_test.dart`, above the normal-band
group); the outcome is §9.5.

**Re-run a third time on 2026-08-24, at the `dev-2.7.0` merge, and this time the
scope was the finding.** #1325 gave `dhcp_reservations` a `normalAbove`, which is the
inventory four of the five rows are stated in terms of: seven thresholds at 9 card ×
tab coordinates and 234 normal-band cells, where #1348 measured six at 8 and 208. So
the rows were re-executed rather than re-derived by arithmetic, for the reason this
section gives about row 1 — and the re-execution found that **#1348 had counted two
rows in different scopes**. Row 1's killers were counted across three files; row 2's
in one. Fixing that is most of the movement: row 2 goes 4 → **18** killers and row 4
3 → **17**, against a scope now named in the table (eight paths, 427 tests, 27s), with
the eighteen readability and density satellites that also import the probe stated as
outside it. Two killers row 2 gains were already killable at #1348's re-run — #1344's
`forced_form.compact_floor` count and its partition test — and were simply not run;
`selectableForms` reads `normalAbove`, so deleting one un-picks a card two files away.
Row 4 gained one for a reason nobody chose: `dhcp_reservations` is the only card whose
threshold realizes below a 480px screen (369.0px @ 401), so the `kMinSupportedScreenWidth`
mutation now breaks `each threshold is realizable` too. Rows 1 and 5 are unchanged at 7
and 4, and row 3 moves 9 → 10 purely by the ninth coordinate.

### 9.4 R4 leaves the epic: the guard and the scout are decoupled (2026-08-22)

Reviewed on the principle that **overflow and golden are decoupled, not
interdependent** — the gate proves during development that a data flow produces no
overflow; golden verifies more broadly and produces the visual report. §8 already
said this, and the review's finding is that the *concept* layer agreed all along
while the *work-item* layer did not.

**What was already right.** The code direction is single, and was audited again:
`test/golden_test/` imports exactly one thing from outside itself,
`test/util/app_test_fonts.dart` — a neutral shared util, and the pattern this
section wants more of. Golden imports nothing from `test/layout_gate/`. #1351 had
already removed the gate's call into the golden parser. The epic's own framing was
right too: "It is a refactor, not a feature. Nothing here adds a surface to the
gate", and #1349 explicitly counts "too expensive — pages stay scout-only in golden
CI" as the pilot *succeeding*.

**Where the coupling actually was: three places, one root cause.** The root cause is
in §3.5 — `file:line` serves two roles, and one sentence stated them together. Role
(a) is the ratchet key, which is the gate's own correctness and is verified by a
laptop command. Role (b) is a join key between the scout's advisory rows and the
guard's verdicts, whose entire benefit lands on triage in `PrivacyGUI-golden-ci`.
Fusing them let (b) inherit (a)'s ownership:

| # | Where | Change |
|---|---|---|
| 1 | Epic **#1335**'s acceptance criterion "golden CI's advisory findings and the local gate's verdicts join on `file:line`" | **Removed** from the ACs, restated under Out of scope pointing at #1346. An epic's ACs are its definition of done, so a criterion that can only be checked in another repo's pipeline makes a three-hour round trip part of finishing the gate. The gate epic's ACs now contain only what is locally verifiable. |
| 2 | **R4** = #1339 + #1346, inside the gate epic | **Dissolved.** #1346 becomes standalone and golden-facing; #1339 stays as a gate-side finishing ticket ("exactly one parser repo-wide" is the gate's own invariant) with its verification restated as offline (§3.5). Roadmap: **R1–R3 ✅ → R5 (#1348) → pilot (#1349)**. |
| 3 | §8 and §9.2's "anything that verifies scout output has to be verified against a CI artifact" | **Split.** Kept as a fact about the scout; deleted as a constraint on this epic, since only #1346 has the scout's rows as its subject. Also corrected there: CI's difference from a local run is **26 locales**, not "26 by four" — `daily-verify.yml:90` passes `-s 480,1280`, the local default. |

Two facts found while auditing, both of which the tickets carried wrongly. **#1346's
first acceptance criterion was already met**: `overflowSites[]` has been on the
report rows since #1197 (`83758c5c`, PR #1209, 2026-08-07) at
`combine_results.dart:181`, and §1.3's "the site is lost at `:178`" was stale.
And **#1339 needs no CI artifact**, because `logs` preserves the raw diagnostics
strings verbatim (§3.5).

**The one real coupling left is the fixtures, and it is now #1361.** This
document had recorded the gate's `mocks/` import as harmless because it is only
`mocks/`. That is true of its blast radius and false of its shape: the shared card
fixtures and mock builders live *inside* `test/golden_test/`, so any test that wants
a realistic dashboard card has to reach into the golden suite for it. Measured
2026-08-22 — 18 files outside `test/golden_test/` name it, of which 2 are comments
and 1 is the parser's own test (#1339's subject), leaving **15 real importers: the
gate's `page_chrome_family.dart:58`, the two shared utils
(`kitchen_sink_overrides.dart:3-5`, `card_data_profiles.dart:3-4`), and 12
`test/page/**` widget tests** that have nothing to do with either oracle. The most
imported are `cards_test_data.dart` (6), `mock_dashboard_cards.dart` (5) and
`mock_common.dart` (5). CLAUDE.md's own convention is `test/mocks/test_data/` —
which exists and holds four files already — so #1361 moves the eight shared mocks
and fixtures there and has golden, the gate and the page tests each import it.
No behavioural change, and
afterwards neither oracle owns the other's fixtures. The target shape has a
precedent pointing the right way: `test/golden_test/flutter_test_config.dart:5`
imports `../util/app_test_fonts.dart`, a neutral util living outside both.

**#1361 landed 2026-08-24, and re-measuring first is what set its size.** The ticket's
scope was written on 2026-08-22 and the `dev-2.7.0` merge (§9.1) invalidated the count
two days later: **15 real importers became 19, and 8 files to move became 12.** The four
new importers are `usp_dhcp_reservations_density_test.dart`,
`usp_device_detail_speed_card_overflow_test.dart`,
`usp_node_detail_backhaul_overflow_test.dart` and `test/util/detail_view_probe.dart` —
none of them written with this ticket in view, which is the point: the coupling was
still spreading while the ticket to remove it sat open, and moving only the eight named
files would have left the AC2 grep dirty and the ticket looking done. So the four files
the new importers reach for moved too (`mock_devices`, `mock_topology`,
`devices_test_data`, `topology_test_data`).

Where they went, and why not all in one directory: `test/mocks/provider_overrides/` for
the **seven** mock builders (`mock_common.dart` exposes `commonOverrides()`,
`mock_dashboard_cards.dart` a set of `Fixed*DataNotifier`s — they build `List<Override>`,
not data) and `test/mocks/test_data/scenes/` for the **five** `*_test_data.dart`
fixtures. The `scenes/` subdirectory is not tidying: `test/mocks/test_data/` already
holds a `devices_test_data.dart` — 486 lines wrapping a `class DevicesTestData` of
static factories — and golden's is 172 lines of top-level scene instances
(`final wifiDevice1 = ClientDevice(...)`). Different shapes, same name, and the ticket
puts both consolidation and renaming out of scope, so a flat move would have had to pick
one of the two things it was told not to do. **30 files' imports were rewritten, 52
lines**, of which 12 files are golden's own — the direction is now golden → neutral,
like `app_test_fonts.dart`.

A **thirteenth** file moved for a different reason. `dhcp_card_test_harness.dart:7`
imported `golden_framework/golden_test_config.dart` — a 91-line framework header with
`GoldenTestConfig`, `ShellType` and `Interaction` in it — to read one thing:
`GoldenDevice.phone480.size`. It was the only non-fixture reason a page test named
`test/golden_test/` at all, and copying `Size(480, 800)` into the harness would have
silently ended the agreement the comment there claims ("shared with the golden suite so
both agree on 'mobile'"). Both sides now read `test/util/test_viewports.dart`;
`GoldenDevice` keeps the *names*, which are golden filename components and mean nothing
outside that suite. The gate's own widths are deliberately not in that file — §2's
enumerated `narrowestRealizationOf` has no viewport list to share, and offering it two
would invite back the sampled scan #1225 retired.

**What the move is verified not to have changed.** `./run_tests.sh` **5,327**,
`--tags layout-gate` **1,379**, all four baselines `check`-identical at card 1,943 ·
popup 347 · forced_form 78 · chrome 1,248 = **3,616**, `dart analyze test` 0 errors /
0 warnings. The AC2 grep returned, at the time of this move, **ten comment lines across
six files and exactly one import** — `test/test_scripts/overflow_diagnostics_test.dart:6`,
the golden parser #1339 has since retired (§3.5), which took that last import to
**zero**: the one remaining edge from `test/` into the golden suite is
`overflow_record_test.dart`'s import of the record builder, and the builder no longer
parses. Nothing else under `test/` reaches into the golden suite. One of the
comments is worth
keeping: `dashboard_card_overflow_test.dart` names the shared fixture's path in exactly
one place (`_sharedFixturePath`), which is why the F9 meta-tests that read the *file*
rather than a tree needed a one-line edit rather than a rewrite — the property #1321
asked for was written to survive this move, and did.

**Golden's own verdict is an argument, not a run.** The touched golden suites report
70 passed / 53 failed locally, and none of that is this move: all 489 baseline PNGs on
the machine predate 2026-08-23 while `dev-2.7.0` — #1325's card thresholds and #1301's
semantics work — landed on 2026-08-24, and the baselines are gitignored, so there is no
shared set to compare against. What makes the failures *provably* pre-existing is the
diff rather than the count: with renames detected, five of the seven moved mock builders
and four of the five moved fixtures are **0 changed lines**, and the three that differ
differ only inside `///` comments (a claim the move falsified, a path, a sibling path).
`GoldenDevice.phone480` still resolves to `Size(480, 800)`. A tree built from
byte-identical code at an identical viewport rasterizes identically, so no pixel diff
here is attributable to the move — which is the shape §9.5 keeps insisting on: the count
is not the evidence.

### 9.5 What R5 measured (#1348, 2026-08-22; F9 on 2026-08-24)

Nineteen mutations executed — each applied to the working tree, run, and reverted —
three of them also run *paired* with a real defect, because an invariant whose removal
is invisible on a clean tree is exactly the kind that gets refactored away. The two
tables live where they are asserted rather than here — the card suite's five rows above
its normal-band group, the framework's twelve in `sweep_test.dart`'s header — because a
table in a document is a claim and a table beside the assertion is a maintenance
obligation. This section is the outcome.

**Part A: the four sweeps measure what they measured.** `check` exits 0 on all four
against the committed baselines — card 1,917, popup 347, forced-form 75, chrome 1,248,
**3,587 rows, byte-identical**. Test counts are stationary per file (99 / 80 / 57 /
37) and every test that disappeared across R3 is explained by a named regrouping
(§1.2's `7,339 − 1,822 + 22 − 274 − 43 + 1 = 5,223`, measured, 0 failures).

**Part B: one invariant was worth nothing, and it is the one that looked safest.**
Emptying `onCellSettled` — leaving the hook declared and its body blank — is killed
by **nothing**: 99 of 99 card tests green, baseline identical, ratchet silent. The
member is abstract, so it cannot be *omitted*; `sweep.dart:60` and §7 above both read
that as the invariant being enforced, and it enforces only the declaration (both were
amended when #1364 landed — see the end of this section). What the
mutation
costs is measurable the moment it is paired with a second one: with the hook emptied,
the normal-band sweep's threshold mutation (row 3) drops from **9 killers to 1**. So
the density assertion is load-bearing and unprotected, and the honest form of the
claim is "the framework guarantees the hook runs; whether it asserts anything is the
family's business".

**Both halves were re-run after the merge, because the family grew a coordinate.**
`dhcp_reservations`' new `normalAbove` gave `CardNormalBandFamily` a ninth coordinate,
so every figure in the paragraph above is a measurement of a smaller sweep than the one
in the tree. Re-executed on 2026-08-24: the emptied hook is still killed by nothing
(**102 of 102** card tests green), and paired with row 3 the killers drop from **10 to
1** — the 9 coordinate tests go quiet, only `each threshold is realizable` notices, and
**234** cells keep measuring the wrong band. The numbers all moved and the finding did
not, which is the case for re-running a table instead of adjusting it: had it been
adjusted, "9 of 9" would have been arithmetic about code that no longer exists, and the
one figure worth knowing — that the gap widens as the family grows — would have been
invisible.

**Filed as #1364**, which is what #1348's last criterion asks for —
and the filing carries one fact the mutation pass turned up on its own: three families
empty this hook *deliberately* and say why in a doc comment
(`dashboard_card_family.dart:170` and `:374`, `forced_form_card_family.dart:254`), so
"require a non-empty body" is not available as a fix. Distinguishing a declared absence
from a deleted assertion is the ticket's actual problem, and #1364's option 2 — an
optional `expectedDensity` the runner checks, the move `expectedCellCount` already
made — is the one that does it by construction.

**#1364 landed 2026-08-24, and the row it closes had to be reinterpreted to be
closable.** Its AC1 asked that emptying `CardNormalBandFamily.onCardSettled` fail a
named test, which option 2 makes vacuous: the premise is now
`expectedDensity: CardDensity.normal` declared on each of the 234 cells with the reason
its width is the band's, checked by `checkCardDensityPremise` inside
`CardOverflowFamily.onCellSettled` (before the family's hook — two popup families open
a dialog that publishes a `CardDensityScope` of its own, so a check running afterwards
would read the presentation's form), and the body is *legitimately* empty. So the
criterion was read as the thing it was protecting: the premise cannot be deleted from
either side without a named failure. Both halves were executed. Emptying or deleting the
framework check fails `the declared form premise a tree in another form fails, naming
both and the reason`, alone; deleting `expectedDensity:` from `enumerate()` fails `the
declared form premise every normal-band cell declares normal, and says why`, alone —
both in `families/dashboard_card_gate_test.dart`, whose oracle went 11 cases → 17. A third
mutation was then aimed at the fix rather than at the old hook, because a *declared*
premise can still be vacuous: read the form with `selectedCardDensity`, whose absence
fallback is `normal`, and a tree that published no `CardDensityScope` at all satisfies the
one value this band declares — having read nothing. So the check reads
`publishedCardDensity`, which answers null instead, and `a tree with no scope at all
fails rather than reading normal` is what holds it. The
pairing was then re-run: the loosened `normalBandCaseFor` is killed by **10** again,
the same 9 coordinates plus `each threshold is realizable`, with the reason quoted in
each failure. And all four baselines stayed byte-identical at **3,616** cells, which is
the converse the ticket asked for — this changes what the gate asserts, not what it
measures. The three deliberate empties stay green, their reasons still in the source,
because a cell that declares no premise is never asked (one oracle case pins exactly
that). Left deliberately undone: the forced-form and popup families were **not** given a
declaration, since they pin their density and then assert something strictly stronger in
their hooks — the form's own widget is in the tree — so their premise is structural, not
a value. `ForcedCompactFloorFamily` is the one worth measuring later; nothing here
claims it was. **#1366 measured it, and the note above was too kind to the other five
families — see F10 and F11 below.**

**F10 and F11: the same hole in two more shapes, and one of them is invisible to the
baseline (#1366, landed 2026-08-24).** #1364's closing note above is what got measured,
and the finding is that "strictly stronger in their hooks" was an argument about what the
assertion *says*, not about whether anything requires it to exist. Two mutations, both
run against the merged tree:

* **F10, the structural premise.** Three families — `ForcedPopupTileFamily`,
  `ForcedCompactFloorFamily` and `PopupFormFamily` — each held a `find.byType` `expect`
  in `onCardSettled`. Emptying `ForcedCompactFloorFamily`'s two is killed by **nothing**:
  the forced-form suite is 38 of 38 green and the whole `layout-gate` tag 1,368 of 1,368.
  Paired with a density fall-through defect the pair goes from **7 killers to 0**. What makes this
  worse than #1364's row rather than a repeat of it: the popup form is *smaller* than the
  compact one, so a card that falls through to it fits the 261px box and passes every
  overflow assertion in the sweep while its content is gone. And `expectedDensity` — the
  #1364 fix — could not have covered it: these cells pin their own density, so the check
  would read back the override, while the defect publishes a scope the card obeys.
* **F11, the opener.** `PopupDialogFamily` and `PickedPopupDialogFamily`'s hooks were not
  asserting a premise at all; they were *tapping the tile open*, which is how the dialog's
  own layout gets inside the collection window. Emptied, the popup suite is **80 of 80
  green** and `./tool/overflow_baseline.sh check popup` reports **347 cells identical** —
  so **78 cells** silently re-measured the 122px tile `PopupFormFamily` already covers in
  all 26 locales, and the tool built for exactly this question could not see it. The cell
  id and the verdict are unchanged; only the surface behind the id moved. That is a
  second structural blindness in the dataset, and unlike F9's — which is to a *fixture*
  (§9.5 above) — this one is to the tree the cell pumps. A hook that produces its own
  subject is not an assertion that can be weakened; it is coverage that can be deleted.

**The fix is two more declarations, and a distribution oracle.**
`CardSweepCell.widgetPremises` is a list of `CardWidgetPremise.present`/`.absent` values,
each carrying the reason it exists; `CardSweepCell.openWith` is a `CardSurfaceOpener`.
Both are consumed by `CardOverflowFamily.onCellSettled` in a pinned order — density,
then widgets, then the opener, then the family's hook — because everything checking the
tree the cell pumped has to run before anything that pumps a second one, which is
#1364's reason for putting the density check first. `Type` rather than `Finder`, because
a finder is not `const` — and these are declared once beside the enumeration and shared
by every cell it produces, up to 234 of them. Six families declare neither,
deliberately, and are never asked.

**The oracle went 17 cases → 28, and eleven is not the interesting number.** Five pin the
mechanism (a required widget missing, a forbidden one present, both directions passing
together with the hook still running, a cell that declares none, and the failure naming
the premise's reason) and four pin the opener (it runs, it runs *before* the hook, a
failing premise stops it, a cell that declares none opens nothing). The two that carry
the ticket are the ones that pin **which families declare what**: the three premise
families against their named `const` lists, the other six declaring none; the two dialog
families against `kPresentationOpener`, and no other family carrying one. A declaration
is only enforceable if something pins its distribution — otherwise `widgetPremises:` is a
line a refactor deletes as quietly as it deleted the `expect` — and that is the same move
`expectedCellCount` makes for enumeration.

**Four mutations, each killed by name, with the sweeps green throughout.** Both
mechanisms were cut on both sides. Emptying `checkCardWidgetPremises` fails three cases
(`a required widget missing fails, naming it and the reason`, `a forbidden widget present
fails, and says the smaller form fits`, `a failing premise stops the opener`); deleting
`widgetPremises:` from one of the three enumerations fails `the three premise families
declare their structure, and say why`, alone; deleting the `await card.openWith?.open(…)`
line fails `the declared opener runs, and runs before the hook`; deleting `openWith:`
from the dialog cells fails `the two dialog families declare the presentation opener`,
alone. #1364's pairing was re-run and is **7 killers** again,
and all four baselines are byte-identical at **3,616** — the same converse #1364 asked
for, one ticket later.

**`onCardSettled` was kept, with all nine bodies now empty.** Not as ceremony: the three
premise shapes above are the ones that turned up, and a family whose claim is none of
them — neither a form, nor a widget's presence, nor a surface to open — needs somewhere
to put it, and the alternative is a fourth declaration invented before there is a
consumer for it. What changed is that an empty body is now the documented default rather
than a thing that might be a deletion, and the reason each family's is empty is written
where the body is.

**The other survivor was closed rather than filed.** Flipping the significance filter
from `pixels > tolerancePx` to `>=` killed nothing either: the existing 1px case
passes under both readings, and no cell in any of the four baselines overflows by
exactly 2.0px, so the dataset could not report the flip. A boundary no test names is a
boundary the next refactor picks — and the ratchet grants the same figure *inclusively*
(`coversMagnitude`: `pixels <= maxOverflowPx + kOverflowTolerancePx`), so a flip here
would make 2.0px a failure the allowlist cannot exempt. One oracle case now pins it
(the `+1` in the arithmetic above), and re-applying the mutation fails exactly that
case.

**Three findings that were not mutations.** (1) A dead allowlist entry and an
over-broad one are both caught only by the ratchet's `tearDownAll` close phase — the
sweep itself is fully green — which makes that phase, not the sweep, the thing an
exemption is audited by; a ceiling raised from 104px to 500px is invisible until it.
(2) Reverting #1328 in `lib/` **fails to compile** the chrome sweep, because
`page_chrome_overflow_test.dart:94` names `kTopNavLabelMinWidth`, the constant the fix
introduced: the gate is coupled to its fix at compile time, so that negative check has
to revert the behaviour and keep the constant. (3) Dropping a coordinate from
`enumerateCells()` is caught by the count pin *and* by the baseline's "no longer
measured" class — the two mechanisms §1.2 and #1337 each claim, confirmed to be
independent rather than one restated.

**The one row that was not runnable is now run, and it is the most interesting of the
nineteen.** #1321's stale DHCP fixture needed the fix present to revert, and PR #1325
was open; the `dev-2.7.0` merge brought it in, and F9 was executed on 2026-08-24.
Reverting the three `testDhcpClients` expiries to `DateTime(2024, 6, 16, ...)` is
killed by **2 tests out of 1,362** — a content assertion (three duration strings → 0)
and a grep of the fixture's own source — and **by no swept cell anywhere**. Every one
of the four sweeps goes green on the defect #1321 was filed for, because a stale lease
makes `leaseTimeFormatted` return the empty string, the trailing slot renders IP-only
~50px narrower than production's, and narrower never overflows. The density suite is
green by construction rather than by luck: it builds its own now-relative client and
never reads this fixture. So a 3,616-cell gate is structurally blind to its own
fixtures going stale, and what stands between it and #1321 recurring is two
hand-written tests that pump nothing. That is worth more than the eighteen rows that
confirmed an invariant works — and it is the argument for #1361 (the fixtures leaving
`test/golden_test/`) being a real ticket rather than tidiness.

**Observed versus predicted.** #1348's Part B named "tolerance at 1.9/2.1px" and
"`onCellSettled` omitted", and both came out differently from the ticket's
expectation. The tolerance pair is killed by **exactly one test each** — the literal
`kOverflowTolerancePx is still 2.0` pin, and nothing behavioural, because the oracle's
own cases overflow by 1px and by 100px and a ±0.1px move changes no verdict they
assert on. Only the gross variant (2.0 → 200.0) reaches five. So the constant's
*value* is defended by one hand-written literal while its *comparison* is defended by
behaviour, and it took three mutations to separate those two facts. `onCellSettled`
resolved into the compile-time case §9.2's R5 row anticipated **and** the emptied-body
mutation above, which is the half that runs. The ticket's cross-suite literals (5,319
and row 1's 1,698 / 3,213) were pre-port and are superseded by §1.2 rather than
asserted on.

---

## 10. Open questions

**Settled** — §6's cell↔test mapping (2026-08-20); the branch position with its
accepted #1325 conflict (§9.1); and, on 2026-08-21, Q2 (below), Q4 (families live
centrally under `test/layout_gate/families/`), plus one deviation agreed while
ticketing: R2 *does* touch the chrome suite, collapsing its eight hand-copied
surface blocks, because otherwise that step has no verification signal of its own.

**Still open**, each annotated with what it actually blocks:

1. **#1302's ~135 coordinates** — fixed one by one, or does an ownership table come
   first? Five source locations plus 120 admin coordinates at a single site is a
   small number of fixes and a large number of tickets. *Blocks nothing in R1–R3
   or R5; blocks the pilot's scope.*
2. ~~**Which repo holds the golden CI pipeline**~~ — **closed 2026-08-21.** The
   consumers of `overflow_warnings.json` are all in this repo:
   `test_scripts/overflow_details.dart`, `combine_results.dart` and
   `generate_gallery_report.dart`, each already covered by
   `test/test_scripts/overflow_details_test.dart`. `linksys/PrivacyGUI-golden-ci`
   only *runs* the golden suite (`daily-verify.yml:90` calls this repo's
   `run_golden_verify.sh`) and reads the finished report, so nothing here needs
   anything new from it; the collector re-key is a follow-up ticket in that repo,
   blocked by **#1346** rather than blocking it. **Re-read 2026-08-22 and the
   direction holds in code too:** golden-ci imports nothing from the gate, and the
   gate's only reach into golden was a `mocks/` import, ticketed as **#1361** and
   **landed 2026-08-24** — no test outside `test/golden_test/` imports anything
   inside it now (§9.4). *Blocks nothing.*
3. ~~**Does the skill get renamed?**~~ — **decided and done 2026-08-25:
   `.claude/skills/layout-gate/`.** The `dashboard-` prefix named three of the five
   sweeps and none of the other 41 `layout-gate` suites, so it was narrower than
   the skill's own "When to Use", whose first line is "a `layout-gate`-tagged test
   fails". `layout-gate` was picked over `overflow-gate` because it is the only
   candidate that already exists as an identifier in the code — the `dart_test.yaml`
   tag and the engine directory `test/layout_gate/` — and because it is what a red
   CI run prints, so the name you read is the name you type. `overflow-gate` would
   have matched this doc's filename while re-narrowing the skill to one oracle;
   the mismatch is in the `overflow_gate_*.md` filenames, not in the skill. The
   text was not card-shaped by the time the rename landed (#1349 had already put
   the page sweep, `render` and `shoot` in it); three measured drifts were fixed
   in the same change — `CardNormalBandFamily` 208 → **234** (#1364) in two places
   and the card suite's own test count 99 → **102**. *Blocks nothing.*
4. ~~**Where do family implementations live**~~ — **decided 2026-08-21, and
   implemented by #1342** (`test/layout_gate/families/page_chrome_family.dart`):
   centrally, under `test/layout_gate/families/`, so the families sit side by
   side and "only three differences are essential" stays checkable by reading them
   together. *Blocks nothing.*
5. ~~**Whether `page_surface` (full pages with orchestrators) is affordable**~~ —
   **closed 2026-08-24 by #1349 (§11).** Neither candidate profile: **37.7ms per
   cell**, ~6× a chrome cell and ~4.5× *cheaper* than golden's full-page pump. The
   answer is therefore split, and the split is the affordability answer rather than a
   hedge: **the two pilot pages graduate into the PR gate; pages do not graduate as a
   class.** One page is 7.8s and all 43 remaining are 5m37s, which is twice the whole
   2m43s gate's clock — and "the gate" there is `./run_tests.sh` as measured on
   2026-08-19 at 5,362 tests (§11.3's figure, same number, disambiguated at :2736
   and :2748), not `--tags layout-gate`, which is a different and much smaller
   clock. The pilot also found a real overflow at 320px and 601px that
   golden CI structurally cannot see, which is what makes graduating worth 7.8s a
   page. *Blocks nothing; §11.3 carries the budget to re-read when a third page is
   proposed.*

### 10.1 Decisions taken unilaterally in this document

Recorded so they can be reversed cheaply now rather than discovered later.

| Decision | Where | Reversal cost |
|---|---|---|
| Tag names `layout-gate` and `overflow` | §4 | one sweep over 37 files plus prose |
| `overflow` tags the **4 sweeps only**, not the probe self-tests — the tag means "pumps cells and asserts zero overflow", not "everything a verdict depends on", which would slide back to the whole family | §4 | one line per file |
| New directory `test/layout_gate/`, parallel to `test/golden_test/` | §3.1 | a move plus a re-export update |
| `OverflowCell.coords` is `List<(String axis, String value)>` — a stringly-typed identity, chosen because the ratchet key, the test name and the report columns all need the same ordered projection. **Landed as `OverflowSweepCell.axes`, an ordered `Map<String, Object?>`** — same ordered projection, better call site (#1342, §3.2) | §3.2 | touches every family |
| The cell type is named **`OverflowSweepCell`**, because #1337 had already taken `OverflowCell` for the dataset's coordinate and three unported sweeps are keyed on it. Bridged by `overflowSweepBaselineCell()`, so the freshness key and the baseline key are one string | §3.2 | rename plus one bridge deleted, after the last sweep is ported |
| **`locale` is a field on the cell, not an axis** — §6's policy has to single it out, and a magic axis name would be a second spelling of the same fact. A family that declares it anyway is reported, not silently accepted | §3.2 | touches every family |
| **`runOverflowSweep` takes named parameters, not a config object, and has no `ratchet:`/`report:` yet** — deferred to #1343, the only family that has either. `expectedCellCount` is required from the first family, since it is what §6 trades away | §3.3 | additive: the wrapper and both hooks arrive with their first caller |
| **One family class per widget, not per suite** — `ChromeTopBarFamily` + `ChromeHeaderFamily`, because the two widgets have unrelated hosts and different axes, and #1337's dataset already records them as two groups | §3.2 | merge plus a widget discriminator axis, which re-keys every cell |
| **The runner takes the binding's pending exception** (`tester.takeException()`) and re-throws it, so a host that fails during *build* is that cell's failure rather than a bare stack over the whole group. Taken at #1342's review, on the argument that invariant 3 says "exception" and Flutter has two kinds | §3.4 | two lines; reverting restores the pre-#1342 behaviour, in which the cell's baseline row reads clean |
| **A group's name comes from the cell's axes, not from parsing the coordinate label** (`overflowSweepNames`) — a label is prose and an axis value may contain spaces | §3.3 | inline it back, and re-accept that a spaced value splits a group name |
| **A family with no axes still declares**, under a `(no axes)` group, rather than throwing while naming groups — the count test is what reports the problem, and a throw at load stops that report from running | §3.3 | one ternary |
| **One family class parameterised by a `PageSurfaceCase`, where chrome has one class per widget** — the exception to the row above, and it does not weaken it: two pages share a host and an axis, and what differs (route, fixture, premise) are *values*. Each instance still carries its own `name` and its own pinned count, which is what that row protects | §11.1 | split into one class per page, and the two `enumerateCells` bodies become copies of each other |
| **`kPageSweepWidths` is a literal list** — ui_kit's four margin step-ups, the 320px product floor, the last width before the 906px step down, and three golden CI coordinates (480 and 1280 are `GoldenDevice.defaults`; 1080 is synthesised from `--dart-define=screens`, and #1370 corrected "golden CI's two coordinates" in §11.6 before #1372 closed the list in §11.9). Content width is *not* monotone in screen width for a page, so there is no "narrowest realization" to derive it from; the list is pinned against `AppLayoutConfig.margin` by `page_surface_family_test.dart` instead | §11.1, §11.9 | re-derive the list; every width added is 26 cells per page, and every width removed is a content box nothing renders |
| **The page family's premise is `requires`/`forbids` on the case, not an assertion in `onCellSettled`'s body** — both pilot pages fall back to a loader, and a loader cannot overflow, so an emptied premise is 234 green cells over a spinner | §11.1 | the two lists move into the hook and become deletable in silence again |
| **Pages graduate one at a time, not as a class** — 7.8s each, 5m37s for all 43 remaining (#1370's counts; filed as 5m29s for 42) | §11.3 | none; it is a budget, to be re-read each time a page is added |
| **`pageSurfaceHost` is the one whole-page host, and `probeViewOverflow` delegates to it** rather than keeping the copy it had — the duplication its own header warned about had become real | §11.4 | re-inline the tree into `detail_view_probe.dart` and re-accept two copies |

---

## 11. The page pilot (#1349, measured 2026-08-24)

Q5's answer. The deliverable was a number and the decision it supports, not two
green suites — so this section is organised as which pages, what they cost, what
that buys, and what the framework had to change to accept them.

### 11.1 Which two pages, and why those two

§8's graduation rule set the boundary before anything else did: a surface earns a
local probe only after it has been fixed to zero, which excludes every area holding
the ~135 coordinates golden CI reports — devices, `_shared`, statistics, topology,
and admin's firmware-update page. What was left was picked to **bracket** the cost
range §1.2 records, because one page measured once produces a number with nothing
to compare it against:

| Sweep | Page | Picked as | Fixture |
|---|---|---|---|
| `page.dhcp` | `UspDhcpDetailView` | the plain-form, cheap end | populated reservations + leases |
| `page.wifi_settings` | `UspWifiSettingsView` | the provider-heavy, expensive end | quick-setup-off (four bands, not two aggregates) |

**Both are at zero and neither needed an allowlist entry — but only one of them was
at zero before the probe existed.** The ticket's AC asked for two pages already
clean, and offered a swap as the remedy if one turned out not to be; `page.dhcp`
turned out not to be, and #1349 fixed the card instead of swapping the page (§11.3
has the defect, the widths and the reasoning). So the graduation rule was satisfied
in **substance** — no page enters the gate carrying debt, and the allowlist is still
empty — and not in **sequence**. That distinction is stated here rather than buried
because this table is what a later reader will cite as evidence that §8's rule was
followed, and the honest form of the evidence is "fixed, then pinned, in one
change", not "was already clean".

The axis is the **screen width**, and its list is the one thing here a card sweep
would not recognise. For a card, overflow is monotone in width, so the narrowest
realization is the worst case and can be *derived*. For a page it is not, and not
for the chrome sweep's reason (a nav bar appearing at 601px) but for a sharper one:
`AppLayoutConfig.margin(width)` steps **up** at four breakpoints, so the content box
a page is granted gets **narrower as the screen gets wider** — 601px grants 537px of
content where 600px granted 568px, and 1241px grants 841px where 1240px granted
1,192px. There is no single worst width to derive, so `kPageSweepWidths` is a literal
list of all four step-ups plus the 320px product floor and golden CI's join
coordinates: **8 widths × 26 locales = 208 cells per page** as the pilot shipped it,
pinned as a literal in the suite and pinned *against ui_kit* by
`page_surface_family_test.dart`, which walks 321–2560px and fails if any width where
the content box narrows is missing from the list.

**Nine widths and 234 cells since #1372** (2026-08-26), which added 1080 and cut
nothing. The step-up half of the list is unchanged — 1080 is not a step-up — so
what §11.9 argues is the other half: every width the pilot chose was chosen for a
*narrow*-side reason, which left the widest content box the sweep ever rendered at
977px while the app grants up to 1,192px. Read §11.9 before re-deriving this list;
the two arguments it rejects are the two that look obvious.

Two shape decisions, both recorded in §10.1: one family class parameterised by a
`PageSurfaceCase` rather than one class per page (two pages share a host and an axis;
route, fixture and premise are values), and the premise carried as
`requires`/`forbids` **on the case** rather than as assertions in `onCellSettled`'s
body. The second is #1364/#1366 applied before the fact rather than after: both pilot
pages open with `if (isLoading) return AppLoader()`, and a loader is a centred box
that cannot overflow at any width in any locale — so a drifted fixture does not turn
this sweep red, it turns all 234 of a page's cells **green over a spinner**. That failure mode is
what `page_surface_family_test.dart` measures directly: it pumps a loader-only cell,
asserts the overflow verdict is clean, and asserts the cell fails anyway.

### 11.2 What a page costs

Measured 2026-08-24 on the tip of `fix/1314-1328-chrome-overflow`, green. Each sweep
was isolated with `--plain-name`, run three times, and the median taken; the control
is the same file with `--plain-name enumerates`, which declares both count tests and
pumps nothing, so subtracting it removes package resolution, build and font loading
and leaves the pumps:

| Sweep | Cells | `flutter test` clock | Shell wall (median of 3) | Wall − 3.41s control | **Per cell** |
|---|---|---|---|---|---|
| `page.dhcp` | 208 | 9s | 12.73s | 9.32s | **44.8ms** |
| `page.wifi_settings` | 208 | 5s | 9.49s | 6.08s | **29.2ms** |
| Both, one file | 416 | 14s | 19.10s | 15.69s | **37.7ms** |
| *control (no pumps)* | 0 | 0s | 3.41s | — | — |

The two isolated runs sum to 15.40s against the combined run's 15.69s, so the control
subtraction reconciles to within 2%.

**Re-measured after §7's readability guard landed in the same file, the same subtraction
reads 33.2ms**, and the difference is the session, not the code: `--plain-name "lays out
cleanly"` selects exactly the 16 coordinate tests and their 416 cells at 17.04s against a
3.22s control (medians of 3 again), where the first pass read 19.10s against 3.41s. So the
honest figure is a **band, 33–38ms**, and §11.3 plans against the top of it. The band is
also why the per-page comparison in this section survives it: both pages were measured
inside one session, and it is their *ratio* that carries the finding below.

**Read the band as session noise on these two pages and not as a ceiling on any page**
(#1370, §11.6). It was originally written as one — "every CPU projection in §11.3 is an
upper bound rather than a best estimate" — and 26 more pages falsified that: **8 of the 28
measured exceed 38ms** and the worst is 315.4ms, 8× the top of the band. What the band
bounds is how much the *instrument* moves between sessions on a fixed page; what it does
not bound is the next page.

> **SUPERSEDED, and the whole section with it — read §11.12 for the final numbers.**
> Every figure above is a two-page reading, and #1380 finished measuring the population it
> was a sample of: **43 pages, median 21.5ms, mean 27.6ms, min 11.0, max 104.7**. Three
> specific things here are now known to be wrong rather than merely provisional. The
> **33–38ms band contains 3 of the 43 pages** — it is not a range pages fall in, it is
> where these two happened to sit, and it sits above the third quartile (33.4). The **inversion**
> below (dhcp dearer than wifi_settings) survives as a fact about two pages but not as
> evidence about a class: at 43 points cost tracks laid-out widget count loosely and
> nothing else at all. And 315.4ms, quoted just above as the worst page in the app, was a
> cross-basis artefact — the same page reads **58.6ms** on this basis. The section is kept
> because the *method* is what later waves inherited (isolate with `--plain-name`,
> subtract a pump-free control, take a median of three) and because the record of what a
> two-page sample could and could not support is the reusable part.

The guard itself costs **3.57s for 52 pumps — 68.7ms each**, twice a swept cell, and the
reason is which coordinates it pumps: 320px and 601px are the two narrowest content boxes
the page sweep visits, where dhcp's two tables wrap into the most lines. It is the
clearest evidence in this section that 37.7ms is a mean over a spread, not a per-page
constant.

**Against the two candidate profiles, the answer is neither.** A page costs
**~6× a chrome cell** (6.1ms) and **~4.3× a card cell** (8.8ms), and it is
**~4.5× cheaper than golden's full-page pump** (~170ms). The gap to golden is the
part worth naming, because it is what made the pilot worth running: golden's 170ms
buys a PNG comparison, and a sweep that only needs a layout verdict does not pay for
one.

It also reproduces the only prior measurement of a whole-page pump in this repo.
`usp_device_detail_speed_card_overflow_test.dart` carries the comment "Each cell
costs ~40ms", written for #1302 by a hand-written suite through a different code
path, months before this framework existed. 37.7ms against ~40ms is an independent
cross-check on both.

**The bracket inverted, and that is the pilot's second finding.** `page.dhcp` was
picked as the *cheap* end and is **1.5× more expensive** than the page picked as the
expensive one. Provider count is not the cost driver — laid-out widget count is:
dhcp renders two tables (a `LayoutBlock` plus four widgets per row, per row of
data), where wifi_settings renders four cards of fixed-arity tiles. So a future
page's cost **cannot be predicted from its provider graph** and has to be measured.
Any projection below that reads "37.7ms" is reading a mean of two, not a law.

### 11.3 The recommendation: these two graduate, the class does not

**What the pilot bought, concretely.** `page.dhcp` was *not* at zero when the sweep
first ran. It reported one source location —
`usp_dhcp_reservations_detail_card.dart:31`, a `Row(spaceBetween)` holding an
unbounded title against a rigid count-plus-button group — overflowing by **+113px
(`ar`) at 320px** and **+141px (`ar`) / +19px (`ru`) at 601px**. Golden CI sweeps 480
and 1280 only, and the card is clean at both. So this is the second recorded instance
of §8's **"in the gate, not in CI"** cell after #1328's band, and the first found by
the mechanism rather than by a bug report. It was fixed (a `Flexible` on the title,
landed with the suite, per §8's fix-first rule) and **no allowlist entry was added**.

Note which widths found it: the product floor and the *first margin step-up*. Neither
is a golden coordinate, and 601px is the width whose existence the non-monotonicity
argument in §11.1 is entirely about — the page overflowed *more* at 601px than at
320px, because above the mobile breakpoint the page lays its cards out two to a row
and each card's box is narrower than the full-width one. A width list derived from
"narrowest screen" would have found the 320px instance and missed the worse one.

**What it would cost to graduate the class.** There are **45** page views under the
roster's rule — a file named `*_view.dart` directly inside a `views/` directory at
any depth under `lib/page/`. The `lib/page/*/views/*_view.dart` glob this section
first used finds only 44; it misses
`lib/page/login/auto_parent/views/auto_parent_first_login_view.dart`, which sits one
level deeper (#1382, `page_roster.dart`). Two are swept, and **#1370's reachability
check found 42 of the 45 routed** — not 37:

| Scope | Pages | Cells | Added pump CPU | Serial bound on the gate | Interpolated at 0.32 wall-s/CPU-s |
|---|---|---|---|---|---|
| One more page | 1 | 208 | 7.8s | 2m51s | 2m46s |
| Five more | 5 | 1,040 | 39s | 3m22s (+24%) | 2m56s (+8%) |
| Eight more | 8 | 1,664 | 1m03s | 3m46s (+39%) | 3m03s (+12%) |
| Every remaining page-view file | 43 | 8,944 | 5m37s | **8m20s (3.1×)** | 4m31s (1.7×) |
| Every remaining *routed* view | 40 | 8,320 | 5m14s | 7m57s (2.9×) | 4m23s (1.6×) |
| Measured — 25 of the 43, §11.6 | 25 | 5,200 | **3m23s** | 6m06s (2.2×) | 3m48s (1.4×) |

**The routed-only lane is dead as a cost lever.** It was worth a row when the count
read 37 of 44; at 42 of 45 it drops **3 pages / 624 cells / 23s** out of 5m37s — 7%,
inside the noise the two right-hand columns already carry. And two of the three it
would drop are excluded outright by #1370 for the same reason, so the lane's real
saving over the roster's own bookkeeping is **one page**
(`usp_sliver_dashboard_view`, which is not routed and is still reachable —
`usp_dashboard_view.dart:64` constructs it). #1369's "not routed" exclusion lane is
empty; scope the epic by fixture cost instead, which is what §11.6 does.

**Only the third row's CPU is measured; the first two are still 37.7ms × cells.** The
measured row is the one to plan against, and it comes out **3% above** the interpolation
for the same pages — 25 pages at 37.7ms is 3m16s and they really cost 3m23s. That looks
like agreement and is not: the spread behind the average is 7.6ms to 315.4ms and one page
carries a third of the total (§11.6). The 43-page and 40-page rows above stay
interpolations because 16 of the 43 have never been measured, and #1370's rule was not to
invent a figure for a page it could not pump — so read them as "what the record can say
today", not as forecasts that got more solid.

**Read the two right-hand columns as bounds and an interpolation, not as a forecast,
because the measurements bracket a factor of eight.** The CPU column is what a machine has
to spend, but 37.7ms per cell is a **mean of two pages and not a ceiling**: #1370 measured
26 more and 8 of the 28 exceed the top of §11.2's 33–38ms band (§11.6). Both wall
columns are added to **`./run_tests.sh`'s 2m43s as measured on 2026-08-19 at 5,362
tests** — a base clock that has since moved to **3m17s at 5,646 tests** (measured
2026-08-26, §11.10), so every multiple in the two right-hand columns is stated
against the older and smaller base and reads high against today's. They are models
of how that CPU lands, and this pilot's own 416 cells calibrate both ends:

- **Serial bound** — the added CPU appended whole. That is what a single-core CI box
  pays, and it is also what *this* file will pay internally, since one suite runs its own
  tests in sequence: at 43 pages the page file alone is 5m37s of pumps and becomes the
  run's long pole no matter how many cores exist.
- **Free on the whole PR gate — measured at two pages, and it held at fifteen.** The
  sharpest measurement available then was a same-session A/B on `./run_tests.sh`: with
  the page suite in place, **5,362 tests in 2m43s**; with the file moved aside,
  **5,343 in 2m44s**. The suite added **+36s of user CPU** (238.3s → 274.3s) and
  **−1s of wall**, i.e. its wall cost was under the ~10% session noise §1.2 measures.
  `flutter test` had 320-odd other suites to fill the cores with and this one filled an
  idle core. Under `--tags layout-gate`, where there is much less to overlap with, the
  same work cost **+14s** — a ratio near 0.8, close to serial. **Both figures are
  2026-08-19 at two pages**; #1371 re-ran the same A/B at fifteen on 2026-08-26 and
  the shape survived seven times the page work: `./run_tests.sh` is 196.89s without
  the page cells and 196.82s with, still free, while `--tags layout-gate` went from
  149.79s to 195.41/197.69s — **+46.8s, +31%**. So the second ratio has risen toward
  serial as predicted and the first has not moved at all. §11.10 is the full table,
  and it is where the consequence for the file layout is decided.
- So the ratio is a property of the *selection*, and the interpolation column's 0.32 is a
  middle value between a measured ~0 and a measured ~0.8, not itself a measurement. It
  also has to decay upward as pump time approaches the rest of the run's — 8,944 cells
  cannot stay free when they exceed the whole current gate — which is exactly why the
  decision below is taken against the CPU column.

> **SUPERSEDED — the projections in this section are done, and §11.12 has the measured
> answer.** Every row above that is not marked measured is `37.7ms × cells`, and the
> epic's completed sweep says what that constant was worth. The 43-page row projected
> **5m37s over 8,944 cells**; the real 43 pages are **10,062 cells** (§11.9 widened them)
> and cost **278.0s** — so the projection read **17.5% high while counting 12.5% fewer
> cells**, which puts the per-cell constant **37% above** the measured mean of 27.6ms and
> **75% above** the median page. It erred in the safe direction, and it erred for a
> reason worth carrying forward: a mean taken over two pages, one of which was an outlier
> in the sample, cannot describe a right-skewed population. What *did* survive is the
> shape of the argument rather than its arithmetic — the CPU column was the right column
> to decide against, the ratio really was a property of the selection, and §11.10 and
> §11.12 both reach their conclusions the same way. The decision below also survived
> being taken on wrong numbers, which is the more interesting outcome: see §11.12's
> closing note on why.

**So: the two pilot pages graduate into the PR gate, and pages do not graduate as a
class.** That decision does not depend on which bound is right, which is why it is
safe to take now: wholesale graduation costs **5m37s of CPU — more than twice the entire
gate's current wall clock** — to buy coverage of surfaces most of which are not at
zero yet anyway, and it lands somewhere between 1.7× and 3.1× on the clock. Per page
it is cheap under every model, and the graduation rule already forces the queue to be
walked one surface at a time.

**The budget is therefore a rate, not a total: 7.8s of pump CPU per page**, to be
re-read at each graduation rather than spent against a headroom number. Two thresholds
worth knowing, both from the CPU column since it is the measured one:

- The other four sweeps together pump ~28s (card 17.1s, chrome 7.6s, popup ~2.8s,
  forced-form ~0.6s). The pilot's file is already 19.3s of it — 15.7s of cells plus the
  readability guard's 3.6s — so the page suite passes *every other sweep combined* at
  **four pages**, two more than today, and comes within a second of it at three. An
  earlier revision of this section said "~8 pages is the outer edge before the page
  sweep costs more than every other sweep combined"; that number was read off the
  +36% wall column and the criterion it names is reached at four. Stated here as the
  correction, because it is the kind of number this document exists to keep honest.
- Past that the axes come under pressure, and neither is free to argue down: locale is
  what found both `ar` instances above, and the width list is what found the 601px one.

Two things to re-read when the third page lands, rather than deciding now:

1. **Which widths earn their 26 cells.** On these two pages, 480, 905, 1241, 1280,
   1441 and 1681 found nothing. That is one page pair, not evidence about a class —
   #1302's own worst desktop case was the 1241px pinch — so the list stays whole. But
   it is the first data point, and a third page is the second.
2. **Whether a page's cost tracks its widget count**, as §11.2's inversion suggests.
   Two points do not fit a line.

### 11.4 What the framework needed, which is the verdict on the abstraction

The AC asks for every change the third family required, because that list is what
says whether §3's abstraction was real or was two families in a trench coat.

**The runner needed no *behavioural* change.** Not one line of logic in
`test/layout_gate/sweep.dart`, `collector.dart`, `surface.dart`, `incident.dart`,
`ratchet.dart` or `locale_tag.dart` moved. A family with a new host shape, a
non-monotone axis and a premise kind neither existing family has (a page's *content*
rather than a card's form) declared through `runOverflowSweep` unmodified. The two
hooks it needed — `onCellSettled` for the premise, the default `judgeCell` for a
zero-tolerance verdict with no allowlist — were already the shape it needed.

The qualifier is load-bearing, and item 5 below is why: **twelve files under the
framework were edited, all of them in comments**. An earlier revision of this section
claimed "no edit to `test/layout_gate/sweep.dart`" flatly, which was false — the file
is edited at lines 246–252. The claim worth making is the narrower one.

What *did* change, in full:

1. **`tool/overflow_baseline.sh`: two lines** — `page` in `SWEEPS`, and its file in
   `suite_for`. A registry, not the framework; the extractor needed nothing, because
   it already splits a record's `page.dhcp` on the first dot exactly as it splits
   `card.width`. The new baseline is **416 rows**, taking the committed dataset to
   **4,032**.
2. **Two fixture files moved out of `test/golden_test/`** —
   `mock_wifi_settings.dart` → `test/mocks/provider_overrides/`, and
   `wifi_settings_test_data.dart` → `test/mocks/test_data/scenes/`, plus the one
   import line in the golden suite that referenced them. Not a framework change:
   it is #1361's rule (no test outside `test/golden_test/` imports anything inside
   it) meeting its first new consumer. `page.dhcp` needed no move, its fixtures
   having already been relocated by #1361 itself.
3. **`test/util/detail_view_probe.dart` lost its copy of the host tree** and now
   calls `pageSurfaceHost`. Not required by the family — required by that file's own
   header, which warns in one paragraph that two copies of this scaffolding would
   drift and would have had two copies of it in the next. Verified
   behaviour-preserving by re-running both #1302 suites, including their mutation
   ledgers: 45 of 45 green.
4. **One production fix**, `usp_dhcp_reservations_detail_card.dart` — see §11.3. Not
   a framework change either, but it is the reason the sweep is green rather than
   allowlisted, and it is what the pilot was for. It came with **one readability
   guard** in the sweep file, because the fix trades an overflow for a *wrap* and
   every cell in this family is blind to a wrap (skill rule 4; the family's
   `onCellSettled` doc records why the decline is per-cell only). 52 pumps, no cell
   named, so the `page` baseline stays 416 rows — `check page` identical.
5. **Twelve files of comment and count bookkeeping, and zero lines of logic.** The
   count this document tracks — how many suites carry `layout-gate`, how many tests
   the `overflow` tag selects, how many cells the baselines hold — is written down in
   twelve places, so a fifth sweep edits all twelve:
   `test/layout_gate/sweep.dart` (246–252), `sweep_test.dart`, `ratchet_test.dart`,
   `families/dashboard_card_gate.dart`, `families/dashboard_card_gate_test.dart`,
   `families/popup_card_family.dart`, `test/util/overflow_baseline.dart`,
   `test/util/overflow_baseline_test.dart`, `test_scripts/overflow_baseline.dart`,
   `dart_test.yaml`, `tool/run_overflow_test.sh` and this gate's skill doc. Verified
   mechanically rather than asserted: filtering each diff to non-comment lines leaves
   **0** in all of them except the extractor, whose two lines are the words "four
   sweeps" inside its own `usage:` help text. It is the cheapest kind of edit and the
   easiest to leave undone, which is the argument for keeping the counts — but it is
   also a real cost of a fifth family, and pretending the framework files were
   untouched would have been the third false claim in this section.

So the ledger is: **one two-line registry entry**, one rule's consequence, one
de-duplication the abstraction made unavoidable, one bug with its readability guard,
and a twelve-file comment sweep that carries no behaviour. Nothing in the runner's
logic — and the reason that sentence can be trusted is that the previous version of
it said something stronger and was wrong.

### 11.5 The roster and its oracle (#1382, landed 2026-08-25)

**What it is.** `test/fixtures/page_roster.tsv` — one row per page view,
`path <TAB> disposition <TAB> ms_per_cell`, where disposition is `swept`, `queued`
or `excluded:<reason>`. It is read by `test/layout_gate/page_roster.dart` and
asserted by `test/layout_gate/page_roster_test.dart`, which carries `layout-gate`
and not `overflow`.

**Why it exists, in one sentence.** The five baselines record *what was measured*, so
a page never onboarded appears in none of them and **"not yet onboarded" reads
exactly like "does not exist"** — the mirror of the risk #1371 names, and the gap
under which a page view added after #1369 closes would escape the gate silently and
permanently. `families/page_surface_family_test.dart:60` pins `['dhcp',
'wifi_settings']`, which is a *change* guard and not a progress record; a queue
posted as an issue comment rots and is not readable from the repo.

**Initial state, and it is deliberately mostly empty.** 45 rows: **2 `swept`**
carrying §11.2's per-page figures (`usp_dhcp_detail_view` 44.8ms,
`usp_wifi_settings_view` 29.2ms — *not* the 37.7ms mean, which describes neither
page because the bracket inverted) and **43 `queued`** with `-` for ms/cell. `-`
parses to null, meaning **not measured**: #1370 fills them, and an interpolated
figure here would be a fabricated measurement in the epic's own record. `excluded`
is a valid disposition from day one with nothing using it — the five candidates
(`usp_sliver_dashboard_view`, `usp_dashboard_view`, `usp_test_console_view`,
`router_assistant_view`, `pnp_complete_view`) get written verdicts in their own
waves.

> **Superseded by #1370 (2026-08-25):** the register now reads **2 swept / 41 queued
> / 2 excluded**, with 25 queued rows carrying a measured ms/cell and 16 carrying `-`.
> The rule that *only* a `swept` row may carry a number went with it — see §11.6's
> "What the record had to change to hold this". §11.5's initial state is kept above
> as history; the file is the current state.

#### The three assertions

1. **Every page view has a roster row**, where a page view is **a file named
   `*_view.dart` sitting directly inside a `views/` directory, at any depth under
   `lib/page/`**. That is **45**, and the count is *pinned* on top of the set
   comparison because the rule has three spellings that give three answers
   (re-measured on `6f8ce5ed`):

   | Spelling | Count | Verdict |
   |---|---:|---|
   | `lib/page/*/views/*_view.dart` (one level) | 44 | **too narrow** — misses `lib/page/login/auto_parent/views/auto_parent_first_login_view.dart` |
   | directly inside a `views/` dir, any depth | **45** | correct; what `discoverPageViews` implements |
   | `find -path '*/views/*_view.dart'` | 49 | **too wide** — `*` crosses `/` in `find` |

   **Since #1511 P0 the first two rows find the same set**: that PR deleted
   `auto_parent_first_login_view.dart` as dead code, and it was the only page view
   deeper than `lib/page/<feature>/views/`. The rule keeps its any-depth clause, so
   the next nested page view is counted rather than missed; the oracle's test for
   the nested page was deleted, not rewritten, because with no nested page left any
   rewrite passes under the correct rule and a narrowed one alike.

   The four false positives are all composed widgets in
   `lib/page/unified_diagnostics/views/widgets/` (`diagnostic_start_view`,
   `diagnostic_running_view`, `diagnostic_results_view`,
   `diagnostic_manual_tools_view`); none of the four classes appears anywhere under
   `lib/route/`, so demanding rows for them would make the roster claim 49 pages
   exist and permanently block "45 of 45". The rule is enforced twice: the walk
   compares the parent directory's name to `views` outright, so `views/widgets/`
   fails it structurally, and the reader rejects a *row* whose path fails the same
   predicate.
2. **Every roster row names a file that exists.** A deleted or renamed view
   otherwise leaves a row claiming coverage of nothing — and a `swept` row claiming
   coverage of nothing still counts toward "45 of 45".
3. **`swept` ⟺ present in `kPageSurfaceCases`, both directions.** This is what stops
   the roster becoming decorative, and it is the failure #1380's AC guards against
   at 45 of 45 made checkable at 2.

**The join for assertion 3 is resolved from the source, and the obvious spelling is
wrong.** A case's `id` is a sweep group name, not a file — `instant_setup` alone
holds ten views. Snake-casing the pumped widget's type name reads like this repo's
convention and is already false: `lib/page/instant_safety/views/instant_safety_view.dart`
declares **`UspInstantSafetyView`**, so a name-derived join would look for
`usp_instant_safety_view.dart`, find nothing, and — because the empty set is a
subset of everything — **satisfy the ⟺ assertion vacuously** in whichever direction
was written as a subset check. `pageViewPathsDeclaring` therefore greps the 45
sources for the class declaration, and the oracle asserts each case resolves to
**exactly one** file *before* it checks either direction.

#### Red before green, and it was watched

All three were observed red against the committed fixture, one mutation at a time,
then green on restore with the fixture byte-identical to pre-mutation:

| Mutation | Fires | Message names |
|---|---|---|
| delete the `dhcp` row (header corrected to 44) | assertion 1 | `lib/page/dhcp/views/usp_dhcp_detail_view.dart` |
| add a row for `lib/page/aaa_ghost/views/aaa_ghost_view.dart` | assertion 2 | the phantom path |
| mark `usp_admin_view` `swept` | assertion 3 | `lib/page/admin/views/usp_admin_view.dart` |

The permanent half is the `each assertion can fail` group, which drives the same
three checks over rosters built from `PageRosterRow.line` and broken in exactly one
way — so the assertions cannot decay into tautologies the way three emptied
`requires` lists did in #1364/#1366. A hand check that happened once in August is
not a guard.

Two structural notes came out of watching it, both worth keeping:

- The oracle reads the fixture in **`setUpAll`, not at declaration time**. The first
  draft did the latter, and a malformed roster then failed the suite to *load* —
  `Failed to load page_roster_test.dart` against no test name — which is the same
  unreadable red this gate keeps rediscovering. From `setUpAll` the exception is
  attributed to every test with its message intact.
- The reader **refuses** rather than tolerates: a two-field row, an empty ms/cell
  (a trailing tab is invisible in a diff and any hook that strips trailing
  whitespace turns it into a two-field row), a `swept` row with no measurement, an
  **`excluded` row *with* one** (#1370 narrowed this from "any non-swept row", §11.6),
  an `excluded` with no reason, a duplicate path, rows out of path order, and any
  `# pages` / `# swept` / `# queued` / `# measured` / `# needs_fixture` / `# excluded`
  header that disagrees with the rows. Each is a way the record could claim something
  untrue while parsing cleanly, which is the only failure mode a coverage record has.

#### Cost, and why #1371 could not move it

**+33 tests, and no measurable wall time**: one directory walk, 45 small reads and
one parse, at 00:00 on `flutter test`'s own clock. Measured on both rows of §1.2's
table — the gate 1,443 → **1,476** and the PR gate 5,430 → **5,463**, the same +33 in
each because a `layout-gate` carrier is not excluded from `./run_tests.sh` — while the
wall clock moved *down* (2m20s → 2m07s), which is machine load, not a speedup, and is
the paragraph in §1.2 that says not to read this row's clock. So none of #1371's reasoning about
where the page cells run applied here — it kept them in one file (§11.10), and a
split would have left this row untouched — and the file must stay tagged `layout-gate`
and inside `./run_tests.sh` — **an oracle that runs on a schedule cannot stop a page
added this afternoon from escaping this afternoon.** The same is true of #1371's own
register, which is why §11.10 puts it in the same place under the same rule.

Nothing in `test/fixtures/overflow_baselines/` moved; all five are byte-identical.
This ticket adds a record, not a measurement.

### 11.6 The pages inventory and the onboarding queue (#1370, run 2026-08-25)

**What was run, and what was deliberately not kept.** All 45 page views were declared
as `PageSurfaceCase`s on a scratch branch and swept once at the page family's own
geometry — `kPageSweepWidths` × all 26 locales, 208 cells each, **9,360 cells**. The
harness recorded instead of asserting: a failed premise, a build exception and an
overflow were all data. **The branch and its two files are deleted**; nothing was
tagged `overflow` or `layout-gate`, no baseline record was emitted (every
`runWithOverflowCollection` passed `cell: null`), and **no page was flipped to
`swept`**. What survives is this section and the roster diff.

The point of running it rather than reasoning about it: #1369 inferred "2 swept · 6
ready-and-unswept · 37 needing a fixture" from which `List<Override>` builders exist
in `test/mocks/provider_overrides/`. **Every part of that split was wrong**, in both
directions.

| Question | #1369 inferred | #1370 measured |
|---|---|---|
| Pages | 44 | **45** (the roster's rule; §11.5) |
| Routed | 37 of 44 | **42 of 45** |
| Render under the shared mock | 8 | **28** |
| Need a fixture written | 37 | **16** |
| Ready builders that work | 6 | **5** — `statisticsOverrides` does not |
| Cost per cell | 37.7ms (or the 33–38ms band) | **7.6ms – 315.4ms**, median 27.4 |

#### The queue

Ordered by **at zero? · fixture ready? · routed? · measured cost**, which is the
order in which a page is cheapest to put in the gate. `ms/cell` is on §11.2's basis
(an isolated `--plain-name` run's wall clock minus the no-pump control, over 208
cells); the instrument reproduces §11.2 within ±7% on the two swept controls —
`dhcp` 43.4 against the committed 44.8 (−3.1%), `wifi_settings` 31.3 against 29.2
(+7.2%). Widgets is `tester.allWidgets.length` at 1280px in `en`.

| # | Page | At zero? | Fixture | Routed | ms/cell | Widgets | Wave |
|--:|---|---|---|---|--:|--:|--:|
| 1 | `topology/views/usp_topology_view.dart` | at zero | ready | yes | 28.7 | 918 | #1377 |
| 2 | `topology/views/usp_node_detail_view.dart` | at zero | ready | yes | 33.5 | 971 | #1377 |
| 3 | `devices/views/usp_device_detail_view.dart` | at zero | ready | yes | 33.7 | 959 | #1377 |
| 4 | `devices/views/usp_device_list_view.dart` | at zero | ready | yes | 49.5 | 2394 | #1377 |
| 5 | `instant_setup/views/pnp_no_internet_view.dart` | at zero | — | yes | 12.5 | 505 | #1378 |
| 6 | `instant_setup/views/pnp_modem_lights_off_view.dart` | at zero | — | yes | 13.2 | 400 | #1378 |
| 7 | `remote_assistance/views/remote_assistance_confirm_view.dart` | at zero | — | yes | 13.3 | 372 | #1380 |
| 8 | `instant_setup/views/pnp_isp_settings_view.dart` | at zero | — | yes | 13.7 | 468 | #1378 |
| 9 | `landing/views/home_view.dart` | at zero | — | yes | 13.8 | 367 | #1379 |
| 10 | `instant_setup/views/pnp_pppoe_view.dart` | at zero | — | yes | 16.3 | 522 | #1378 |
| 11 | `instant_setup/views/pnp_unplug_modem_view.dart` | at zero | — | yes | 18.1 | 400 | #1378 |
| 12 | `login/views/local_router_recovery_view.dart` | at zero | — | yes | 21.6 | 650 | #1379 |
| 13 | `login/views/login_local_view.dart` | at zero | — | yes | 23.3 | 649 | #1379 |
| 14 | `login/views/local_reset_router_password_view.dart` | at zero | — | yes | 26.2 | 904 | #1379 |
| 15 | `instant_setup/views/pnp_static_ip_view.dart` | at zero | — | yes | 36.5 | 1327 | #1378 |
| 16 | `instant_setup/views/pnp_entry_view.dart` | at zero | — | yes | 38.6 | 352 | #1378 |
| 17 | `menu/views/usp_menu_view.dart` | at zero | — | yes | 40.1 | 882 | #1379 |
| 18 | `support/views/usp_support_view.dart` | at zero | — | yes | 41.0 | 640 | #1380 |
| 19 | `dashboard/views/usp_sliver_dashboard_view.dart` | at zero | — | **no** | 315.4 | 1632 | #1380 |
| 20 | `port_forwarding/views/usp_port_forwarding_detail_view.dart` | 9 cells | ready | yes | 22.5 | 1017 | #1377 |
| 21 | `advanced_settings/views/usp_advanced_settings_view.dart` | 4 cells | — | yes | 16.9 | 626 | #1380 |
| 22 | `unified_diagnostics/views/unified_diagnostics_view.dart` | 9 cells | — | yes | 17.8 | 647 | #1380 |
| 23 | `ai_assistant/views/router_assistant_view.dart` | 7 cells | — | yes | 31.9 | 495 | #1380 |
| 24 | `firmware_update/views/firmware_update_view.dart` | 2 cells | — | yes | 46.4 | 594 | #1380 |
| 25 | `test_console/views/usp_test_console_view.dart` | 52 cells | — | yes | 53.4 | 2438 | #1380 |
| 26 | `statistics/views/usp_statistics_view.dart` | **needs a fixture** | ready | yes | _—_ | 854 | #1380 |
| 27 | `instant_setup/views/pnp_waiting_modem_view.dart` | **needs a fixture** | — | yes | _—_ | 346 | #1378 |
| 28 | `internet_settings/views/usp_internet_settings_view.dart` | **needs a fixture** | — | yes | _—_ | 481 | #1380 |
| 29 | `dashboard/views/usp_dashboard_view.dart` | **needs a fixture** | — | yes | _—_ | 338 | #1380 |
| 30 | `instant_setup/views/pnp_setup_view.dart` | **needs a fixture** | — | yes | _—_ | 294 | #1378 |
| 31 | `login/auto_parent/views/auto_parent_first_login_view.dart` | **needs a fixture** | — | yes | _—_ | 345 | #1379 |
| 32 | `local_network/views/usp_local_network_view.dart` | **needs a fixture** | — | yes | _—_ | 514 | #1380 |
| 33 | `instant_safety/views/instant_safety_view.dart` | **needs a fixture** | — | yes | _—_ | 482 | #1380 |
| 34 | `apps/views/usp_apps_view.dart` | **needs a fixture** | — | yes | _—_ | 475 | #1380 |
| 35 | `system_log/views/usp_system_log_view.dart` | **needs a fixture** | — | yes | _—_ | 476 | #1380 |
| 36 | `static_routing/views/usp_static_routing_view.dart` | **needs a fixture** | — | yes | _—_ | 430 | #1380 |
| 37 | `dmz/views/usp_dmz_view.dart` | **needs a fixture** | — | yes | _—_ | 462 | #1380 |
| 38 | `instant_privacy/views/instant_privacy_view.dart` | **needs a fixture** | — | yes | _—_ | 476 | #1380 |
| 39 | `ipv6_port_service/views/usp_ipv6_port_service_view.dart` | **needs a fixture** | — | yes | _—_ | 430 | #1380 |
| 40 | `admin/views/usp_admin_view.dart` | **needs a fixture** | — | yes | _—_ | 482 | #1380 |
| 41 | `firewall/views/usp_firewall_view.dart` | **needs a fixture** | — | yes | _—_ | 482 | #1380 |

Plus **2 excluded**, which is the ticket's one disposition flip and rests on the
routed check rather than on judgement:

| Page | Reason |
|---|---|
| `instant_setup/views/pnp_complete_view.dart` | not reachable; no route builds it and **nothing under `lib/` constructs it**. It renders fine (7.6ms, at zero) — it is simply dead. #1378's AC asked for exactly this verdict, naming this check. |
| `unified_diagnostics/views/speed_test_view.dart` | not reachable; its only route is **commented out** at `lib/route/route_usp_dashboard.dart:223`, and the only other mention of `SpeedTestView` in the repo is a doc comment at `usp_speed_test_card.dart:15`. |

**`usp_sliver_dashboard_view.dart` is the third non-routed page and is *not*
excludable**, which is the distinction worth carrying: `usp_dashboard_view.dart:64`
constructs it, so a user reaches it every time the dashboard loads. Routed and
reachable are different questions, and only the second one licenses an exclusion.
It is also the most expensive page in the app.

#### The routed count, and the lane it kills

**42 of 45**, from a two-step check and not a grep: a balanced-paren parse of every
`LinksysRoute(` under `lib/route/` — comments blanked first, since
`// Reset bars visibility (including pop back)` derails a paren walker — attributing
each `builder:` to the route that owns it with nested `routes:` children cut out of
the parent's body, then reachability of each top-level route final from `appRoutes`,
the list `routerProvider` hands its `GoRouter`. A view is routed iff some reachable
route's own builder constructs it. The join is on **class declaration, not file
name** (`router_assistant_view.dart`'s first class is `BedrockModel`), so all
top-level classes per file are collected.

A loose `grep -c LinksysRoute lib/route/` returns 44. The three-way difference is
worth recording because each is a real thing: **42** routes, **+1** the constructor's
own declaration at `route_model.dart:47`, **+1** the commented-out `SpeedTestView`
route. §11.3's table now carries the corrected counts, and the conclusion is that
**#1369's "not routed" exclusion lane is empty** — it saves one page.

#### Six pages render and are not at zero, so §8 blocks them

These are finds, not blockers. Every one is a real overflow at a real coordinate on a
page nothing has ever swept, and per §8 each must be **fixed before its page is
declared** — not allowlisted.

| Page | Site | Cells | Worst | Widths | Locales |
|---|---|--:|--:|---|---|
| `test_console` | `usp_test_console_view.dart:1147` | 52 | +109px | 320, 480 | **all 26** |
| `port_forwarding` | `components/usp_single_port_tab.dart:30` | 9 | +70px | 320 | da, de, fi, fr, nb, pl, pt, pt_PT, ru |
| `unified_diagnostics` | `views/widgets/diagnostic_start_view.dart:125` | 9 | +74px | 320 | es, es_AR, fr, fr_CA, id, pl, pt, pt_PT, ru |
| `ai_assistant` | `router_assistant_view.dart:409` | 7 | +89px | 320 | ar, es, es_AR, pt, pt_PT, ru, tr |
| `advanced_settings` | `usp_advanced_settings_view.dart:110` | 4 | +43px | 320, **601** | fr_CA, pt_PT, ru |
| `firmware_update` | `firmware_update_view.dart:546` | 2 | +15px | 320 | fr, fr_CA |

Two things to read off it. **`test_console` is the only site that breaks in `en`** —
every other one of the five is invisible without the locale axis, which is §11.1's
argument arriving for the sixth time. And `advanced_settings` breaks at **601px**,
the first margin step-up, which is the non-monotonicity argument arriving again: a
width list derived from "narrowest screen" finds four of its cells and misses two.

`port_forwarding` is the notable one: it is a **wave 1** page with a ready builder,
so #1377 is not the pure declaration exercise it was scoped as. Its own AC already
says the fix is that wave's work.

#### The 16 that need a fixture, and what each one is missing

The count that matters most, because it is #1369's binding cost. **16, not 37** — the
shared `commonOverrides()` alone carries **21 unfixtured pages** past their loader
(28 render; 7 of those have a dedicated builder, and 8 builders exist), which is why
the ticket insisted a builder that exists is not a builder that gets *this* view past
`if (status.isLoading) return AppLoader()`. Exactly **one** of the 16 is a page whose
builder does exist: `statistics`.

Their ms/cell is deliberately **absent from the roster and from the table above**. The
harness did time them, and the numbers are meaningless in a way worth naming: they
time an error or loader path, not a page. That is why the unfixtured USP pages read
*highest* of all — `firewall` 78.5, `admin` 69.8, `ipv6_port_service` 67.1 — a
`ServiceErrorView` after a failed provider fetch costs more than most real pages. An
ms/cell column filled from those runs would have ranked the queue almost exactly
backwards.

| Page | What the premise found |
|---|---|
| `statistics/views/usp_statistics_view.dart` | no `StatsHealthScoreSection`. `statisticsOverrides()` exists but its populated state lives in `test/golden_test/`, which **#1361 forbids importing**; the all-defaulted builder is the golden `network_empty` state. |
| `dmz`, `ipv6_port_service`, `static_routing`, `pnp_setup`, `auto_parent_first_login` | leak **`AppLoader`** — the exact failure mode #1364/#1366 named: a centred spinner cannot overflow at any width in any locale, so 208 cells would have gone green over nothing. |
| `admin`, `apps`, `dashboard`, `firewall`, `instant_privacy`, `instant_safety`, `internet_settings`, `local_network`, `system_log` | leak **`ServiceErrorView`** — the provider fetch failed rather than pending. |
| `pnp_waiting_modem` | no `CircularCountdownWidget`; needs a PnP step state. |

`dashboard` is a special case worth flagging to #1380: it misses
`UspSliverDashboardView`, i.e. its `.data` branch never ran — so **the page-level
probe #1380 has to decide on is measuring the wrapper's error state, not the
dashboard**. The sliver view underneath it renders fine at 208 cells, at zero, and
costs 315.4ms.

#### Does cost track widget count?

**Monotonically but too loosely to plan with: Spearman ρ = 0.67 across the 28 pages
that render (0.65 excluding the outlier), Pearson r = 0.39 (0.69 excluding it), and
per-widget cost varies 12× — 16.4 to 193.3 ms per 1,000 widgets, median 32.6.** So
widget count *orders* pages roughly and predicts no individual page's cost.
`wifi_settings` lays out 1,910 widgets for 31.3ms while `firmware_update` lays out
594 for 46.4ms; `sliver_dashboard`'s 1,632 cost 315.4ms.

That is the same lesson §11.2 drew from a bracket of two, now at N=28: **the cost has
to be recorded per page**, which is what the roster's third column is for.

**The 28 points, so the correlation is re-derivable from this document.** 25 of them are
the queue table's `ms/cell` × `Widgets` columns. The other three are off that table
because the table lists only queued pages: `dhcp` 43.4ms / 1,383 widgets and
`wifi_settings` 31.3ms / 1,910 (the two swept controls, at this run's timings rather than
the roster's committed 44.8 and 29.2), and `pnp_complete` 7.6ms / 236 — measured before it
was excluded, and the cheapest page in the app.

The distribution also retires 37.7ms as a planning constant. Only **3 of 28** pages
fall inside the 33–38ms band; 17 are below 33 and 8 above 38. Min 7.6, **median
27.4**, mean 37.9, max 315.4. The mean agrees with 37.7 and describes nothing:
`sliver_dashboard` alone is 66s of the measured 3m23s, a third of it in one page.

> **SUPERSEDED by §11.12's 43-page distribution, and this one's own basis is why.** The
> 28 figures above are one-shot wall-clock readings; the roster's committed column is
> three-run medians with a pump-free control subtracted, and the two do not mix. #1380
> re-measured the seven rows that had reached the roster still carrying figures from this
> run and **five of the seven moved by more than the ±7% floor, every one of them
> downward** (support −63.2%, `firmware_update` −58.2%, `router_assistant` −32.3%,
> `advanced_settings` −19.5%, `unified_diagnostics` −14.6%; `test_console` +1.5% and
> `remote_assistance` +0.8% agreed). Support took **no widget fix at all**, which is what
> isolates the cause as the basis rather than the fixes, and the two that agreed are one
> cheap page and one expensive one, so it is not simply the sub-20ms band. The headline
> casualty is the sentence above: `sliver_dashboard`'s **315.4 reads 58.6**, so it is the
> 4th most expensive page and 4.9% of the sweep rather than a third of it in one page.
> Nothing had to absorb 66s of pump CPU and #1371 did not need re-opening. **Read this
> section for the inventory — which pages exist, which need a fixture, what is excluded —
> and §11.12 for what any of them costs.**

#### Reconciling against the four waves

Total unchanged at 43; two pages become exclusions and one moves wave.

| Wave | Filed | Now | At zero | Overflows | Needs a fixture | Coverage after |
|---|--:|--:|--:|--:|--:|---|
| #1377 ready builders | 6 | **5** | 4 | 1 | 0 | 7 of 45 |
| #1378 `instant_setup` | 10 | **9** | 7 | 0 | 2 | 16 of 45 |
| #1379 entry surfaces | 6 | 6 | 5 | 0 | 1 | 22 of 45 |
| #1380 the rest | 21 | 21 | 3 | 5 | 13 | **43 of 45** + 2 excluded |
| #1380 **as it landed** | 21 | 21 | **10** | **11** | **18** | **43 of 45** + 2 excluded |

**The last two rows are the same wave, before and after, and the three columns that
moved are the ones a planner would have used.** #1370 could reach 8 of the 21 pages
without a fixture and read 3 clean against 5 overflowing there; run with fixtures, 11 of
the 21 overflowed and 10 were clean. Fixture debt went the same way, 13 → 18, for the
reason `page_roster_test.dart` records: the column counted pages nothing could measure,
and four pages with an unusable builder plus one unpinned cost artefact are not in that
set. So an inventory taken without fixtures **under-reads defects and under-reads the
work**, in the same direction and by a similar factor, and it under-reads them because
the same missing fixture causes both. §11.12 is the measured wave.

Three moves, each with its reason:

- **`statistics` leaves #1377 for #1380.** #1377's premise is "zero new fixtures" and
  this page needs one — either #1361's move of the golden fixture out of
  `test/golden_test/`, or a new scene. Its own AC anticipated this: a page that drops
  out is "re-queued with a fixture scope attached". Wave 1 becomes 5 pages, and its
  work is 4 declarations plus one fix (`port_forwarding`), not 6 declarations.
- **`pnp_complete` leaves #1378 as an exclusion**, which its AC asked for by name.
- **`speed_test` leaves #1380 as an exclusion.**

**#1378's premise is wrong in the cheap direction and should be re-scoped, not
re-planned.** It was filed on "one fixture shape reused with different step states"
for ten pages. In fact **7 of the 10 need no fixture at all** — they render at zero
under `commonOverrides()` alone — one is excluded, and the fixture work is exactly
two pages (`pnp_setup`, `pnp_waiting_modem`). Its cost estimate is also high by a
factor of two: those seven measure **31s** of pumps in total against the filed
1m09s–1m18s for ten, because five of them are under 20ms/cell. The PnP flow is the
cheapest area in the app on both axes.

#### What the record had to change to hold this

The roster's parser rejected a number on any non-`swept` row, on the argument that
nothing had measured it and an interpolated figure would be a fabricated measurement.
#1370 falsified the premise rather than the argument: 25 queued pages now carry
figures that were really measured, on the same basis as the two swept rows. So the
rule was **narrowed, not dropped** —

- `swept` **must** carry a number (unchanged).
- `queued` **may**; a `-` there is now the finding "no fixture renders this yet", and
  `PageRoster.needsFixture` exposes the 16 as a list.
- `excluded` **must not**. `pnp_complete` really costs 7.6ms/cell and nothing will
  ever pump it, so carrying the figure would inflate the remaining-work total by a
  page per exclusion.

The parser cannot tell a measured figure from an invented one, so the file's `# basis`
header states what a figure here had to come from, and the **five** counted headers
besides `# pages` (`# swept`, `# queued`, `# excluded`, `# measured`, `# needs_fixture`)
are now checked against the rows for the same reason `# pages` always was — #1370 moved
two of them and added two in one diff, which is the edit that leaves a count stale.

One asymmetry is deliberate and one is a hole that had to be plugged. `# pages` is
**required**; the five are checked **only when present**, because the oracle's synthetic
rosters are two lines long and demanding six headers of each would make every mutation
fail at the parser instead of at the assertion under test. That tolerance is a fail-open —
delete `# swept 2` and its check goes quiet rather than red — so it is closed at the only
place it matters: `PageRoster.countedHeaderKeys` is derived from the same map the parser
counts, and the oracle asserts the *committed* file declares all six. The parser's rule is
about arbitrary rosters; the oracle's is about ours.

#### Four harness findings the waves will hit, one of them a production defect

The run's exceptions are not noise; nine pages threw while their cell data recorded,
in four classes:

1. **A real defect in `pnp_setup_view.dart`.** Four `late final TextEditingController`
   fields (`:32-35`) are assigned only inside `_initControllers(WizardConfiguring)`
   (`:137`), while `dispose()` (`:111-115`) disposes all four unconditionally — so
   leaving the page before the wizard reaches `WizardConfiguring` throws
   `LateInitializationError` **in production**, not just under test. It also leaks
   into the next test in file order, which is why `pnp_static_ip` shows the same
   stack. This is #1378's first find and it is not an overflow.
2. **Async provider throw after test completion** — `Null check operator used on a
   null value` from `_svc` in `usp_dmz_notifier.dart:38`,
   `usp_ipv6_port_service_notifier.dart:39`, `usp_static_routing_notifier.dart:39`,
   and `FirmwareBanksDataNotifier._fetch` at `firmware_banks_data_provider.dart:61`.
   These are the same pages that leak `AppLoader`; a fixture that satisfies the
   premise will likely also silence this.
3. **`unknown route name: dashboardHome`** for `auto_parent_first_login`, because the
   page navigates on load and `pageSurfaceHost` mounts a single `test_root` route.
   #1379 needs either a second route in the host or a state that does not navigate.
   `login_local` throws differently — `ServiceNotInitializedError` from
   `SessionService._fetchUspDeviceInfo` (`session_service.dart:65`) — while still
   rendering at zero.
4. **Pending timers** for `ai_assistant`: a 10s and a 5s `Future.timeout` from
   `AwsCredentialsStore._serialize` and `readWithin`
   (`aws_credentials_store.dart:118`, `:181`), reached from
   `RouterAssistantView.initState` (`:94`) — it calls `_restoreSavedCredentials()`
   at `:102`, which awaits `store.readWithin(_restoreTimeout)` at
   `router_assistant_view.dart:180`. A page that starts wall-clock timers in
   `initState` cannot be swept 208 times without either a fake clock or an injected
   store.

One more, from the premise discipline itself: `device_list`'s first premise named
`UspDeviceFilterChipBar` and **failed at exactly half the widths** — present at
320/480/601/905, absent at 1241/1280/1441/1681. The component is responsive, and a
`requires` list is per *case*, not per *cell*. The premise was cut to
`UspDeviceListTile`. #1377 should expect the same trap on any page whose chrome
changes at a breakpoint.

### 11.7 Wave 1: five pages onboarded (#1377, landed 2026-08-26)

The first wave of the follow-up epic (#1369), and the cheapest one it can run: the five
page views #1370 found with a `List<Override>` builder **already written**, so the wave's
fixture cost is zero and what it validates is the wave *process* rather than any page's
fixture. It took the gate to **seven** pages, `page` to **1,456** cells and the committed
dataset to **5,072** rows — all three superseded by §11.8 the same day.

What landed, in the order §8 requires:

| Page | Arrived at | Work |
|---|---|---|
| `device_list` | zero | one case, one declaration |
| `device_detail` | zero | one case, one declaration |
| `topology` | zero | one case, one declaration |
| `node_detail` | zero | one case, one declaration — and one wrong premise, below |
| `port_forwarding` | **9 cells over, up to +70px** | the widget fixed first, then the case |

**§8's order was paid in sequence this time, which #1349 could not claim.** The pilot
fixed `usp_dhcp_reservations_detail_card.dart` *while* its case landed and recorded that
the rule was met "in substance and not in sequence" (§11.1). Here the order was: reproduce
the 9 cells → wrap the title in an `Expanded` in `usp_single_port_tab.dart` → re-run to
all-green → *then* add `kPortForwardingPageCase` → *then* `capture`. No
`known_overflows.json` entry was opened at any point, so that file is still
`{"tracking": {}, "allowlist": {}}` — which is the whole substance of the graduation rule:
a page that enters the gate carrying debt forces a second allowlist into existence.

Rule 4 of the skill then applies to the fix, not to the sweep: an overflow traded for a
wrap is a defect moved into a dimension the collector cannot see. So the nine cells got a
**readability guard** beside the pilot's — 52 pumps at 320px and 601px, `isTextClipped`
and `hasSplitToken` per coordinate, and a five-line ceiling one line above the deepest
measured wrap (`ru`, four lines at 320px). 26 of the 52 coordinates wrap today, and the
guard asserts that as a *floor*: if none wrapped, every assertion in it would be passing
against a title that fitted, and the trade would be unmeasured.

**Two sibling tabs were given the same constraint by inspection**, and that is wider than
this ticket's AC: `usp_port_range_tab.dart` and `usp_port_triggering_tab.dart` carry the
byte-identical unconstrained header, and both sit behind the `TabController` this sweep
does not tap. Their `Expanded` is therefore justified by reading the code, not by a red
cell — each is a two-line revert, and each carries a comment saying so.

#### The cost re-measured, and a basis this section changes

`# basis` in the roster is §11.2's: an isolated `--plain-name` run over one page's 208
cells. #1377 kept the *quantity* and changed *how it is read* — `--reporter json`'s
per-test durations, summed over the page's eight coordinate tests, instead of
wall-clock-minus-a-control-run. The reason is arithmetic: the control is a ~6s startup
carrying ~1s of variance, and subtracting it from a ~9s total has an error band wider
than the drift being measured. On `device_detail` it gave an impossible answer — the test
bodies alone reported 6.94s where wall(10.81s) − control(6.10s) left 4.71s.

| Page | #1370 | #1377, isolated | Drift | As the gate runs it |
|---|--:|--:|--:|--:|
| `device_list` | 49.5 | **44.0** | −11.1% | 39.6 |
| `device_detail` | 33.7 | **33.4** | −0.9% | 26.3 |
| `topology` | 28.7 | **28.0** | −2.4% | 22.8 |
| `node_detail` | 33.5 | **31.6** | −5.7% | 24.1 |
| `port_forwarding` | 22.5 | **21.6** | −4.0% | 14.0 |

Four of five agree with #1370 inside the ±7% noise floor. `device_list`'s −11.1% is
outside it and is **cheaper**, so it is not a scope risk and #1370's "no cost ceiling on
this wave" finding stands. The fourth column is the number to plan the *gate* with and the
third is the number to plan a *page* with: warmup amortises across seven sweeps in one
process, so every page costs 20–30% less in the file than it does alone. The whole page
file is **40s of test clock for 1,456 cells — 27.5ms per cell**, which is now the honest
mean for this family and sits below §11.2's 33–38ms band because five cheaper pages joined
the pilot's two.

#### The premise caught a wrong assumption, which is what it is for

`kNodeDetailPageCase` was first written requiring `DetailSpeedCard`, by analogy with
`device_detail`. It failed at all 26 locales of the first width, with the message the
premise exists to produce: *"rendered no DetailSpeedCard, so this cell measured something
other than the loaded page"*. The throughput row on that page is gated on
`uplinkRate != null || downlinkRate != null` (`usp_node_detail_view.dart:400`) — not on
`phyRate` — and **no existing `UspNodeDetailState` carries either rate**. So that row is
unreachable from every fixture in the repo, #1377 may not write one (zero new fixtures is
its own premise), and the gap is now recorded twice: in the case's doc, and as a negative
pin in the oracle (`isNot(contains(DetailSpeedCard))`) so a later wave that writes the
fixture has to delete a test that names the scope. `device_list` got the second negative
pin, for the responsive trap §11.6 closes with: `UspDeviceFilterPanel` cannot be a premise
because it holds at four of the eight widths that existed then — four of nine since
#1372, which does not change the argument: a `requires` entry has to hold at *every*
swept width, and adding a wide one cannot rescue an entry that fails at 320px.

#### Counts, and a correction to §11.6's per-file row

Measured on 2026-08-26, both rows +61: the gate **1,482 → 1,543** and the suite
**5,469 → 5,530**. Both moving by the same amount is the expected shape — both changed
test files carry `layout-gate` and neither is under `test/test_scripts/`.

| File | Tests | `layout-gate` | Suite |
|---|---|--:|--:|
| `test/page/_shared/page_surface_overflow_test.dart` | 19 → **65**: 5 pages × (8 coordinates + 1 cell-count pin) = 45, plus 1 readability guard | **+46** | **+46** |
| `test/layout_gate/families/page_surface_family_test.dart` | 16 → **31**: +5 per-page premise pins written out, +10 generated by the two per-case tests now looping seven cases instead of two | **+15** | **+15** |
| `test/layout_gate/page_roster_test.dart` | 39 → **39**: four tests updated in place, none added | +0 | +0 |
| | | **+61** | **+61** |

**§11.6's table says that oracle was 12 tests, and it was 16.** The aggregate it appears
in was measured and is right; the per-file figure is not, because two of that file's tests
are generated per case in a loop over `kPageSurfaceCases` — 14 written declarations run as
16 with two cases and as 31 with seven. The reconciliation above only closes on 16, which
is how the error surfaced: +46 +19 would have predicted 1,547 against a measured 1,543.
Same lesson as the +3 / +25 drift in §1.2, in a third form: **a count taken from reading a
file is not a count, and a per-file figure has to reconcile against the measured
aggregate.**

#### What this wave deliberately leaves unmeasured

- **The other tabs.** `port_forwarding` measures tab 0 only, as `wifi_settings` does —
  a tap per cell is a second axis, and the two sibling tabs are covered by inspection
  instead (above). **This is the bullet #1489 falsified**, and it is left standing because
  the falsification is the interesting part: there was no second axis. Neither view took a
  tab argument, four lines each, and once both did the three sibling tabs entered as
  ordinary cases and swept 702 clean cells (§1.1, §11.13). "Covered by inspection" was the
  substitute for a measurement that cost less than the sentence explaining its absence.
- **`node_detail`'s throughput row**, for want of a fixture that carries a rate.
- **`usp_statistics_view`**, which #1370 moved to #1380: its builder exists and does not
  get the view past its loader, which is exactly the distinction `requires` draws.
- **38 page views**, in waves #1378 / #1379 / #1380. `test/fixtures/page_roster.tsv` read
  7 swept, 36 queued, 2 excluded when this wave landed, and it is the file to read before
  assuming a page outside `kPageSurfaceCases` is a page with nothing wrong with it.

### 11.8 Wave 2: nine pages onboarded, the ninth a day behind the other eight (#1378, landed 2026-08-26)

The nine reachable `instant_setup` pages — and the first wave that did not land what it
was filed for *on the day it landed*: **eight were declared and the ninth was measured and
left `queued`**, because its only overflow belonged to `ui_kit_library`. That page joined a
day later, on the bump that carried the upstream fix, so wave 2 closed at **nine of nine**.
The gate sweeps **sixteen** pages, `page` holds **3,744** cells and the committed dataset
is **7,360** rows. The filed figure was 9 × 208 = 1,872 cells and a 3,328-row dataset; what
eight pages delivered was 1,664 and 3,120, and the ninth added 234 after §11.9 had widened
every page. (§11.9 widened all fifteen pages swept at the time later on the same day, so
every count in this section is the 208-cell page it was measured on unless it says
otherwise.)

| Page | Arrived at | Phase pinned | Work |
|---|---|---|---|
| `pnp_entry` | zero | `pnpAdminReadFailureState` | one case, one declaration |
| `pnp_no_internet` | zero | `pnpNoInternetState` | one case, one declaration |
| `pnp_isp_settings` | zero | — | one case, one declaration |
| `pnp_pppoe` | zero | `pnpNoInternetState` | one case, one declaration |
| `pnp_static_ip` | zero | `pnpNoInternetState` | one case, one declaration |
| `pnp_unplug_modem` | zero | — | one case, one declaration |
| `pnp_modem_lights_off` | zero | — | one case, one declaration |
| `pnp_waiting_modem` | zero | `pnpNoInternetState` | a fixture #1370 said it needed, then the case |
| `pnp_setup` | **208 of 208 over, +12.0px** — then zero on ui_kit v2.40.2 | `pnpWizardConfiguringState` | the widget fixed, the fixture written, the page declared a day later at **234** cells |

**All eight arrived at zero, which is the one #1370 prediction that held exactly**, and
the ninth arrived at zero too once the defect under it was fixed upstream. No widget in
*this* repo was touched for an overflow in this wave, `known_overflows.json` is still
`{"tracking": {}, "allowlist": {}}`, and the `page` baseline grew by 1,664 rows and then
234 more, every one of them `clean` with none removed and none changed at either step.

#### The production defect, fixed in the widget and not in the fixture

§11.6 finding 1 was a real crash: `pnp_setup_view.dart`'s four unified-mode
`TextEditingController`s were `late final` fields assigned only inside
`_initControllers(WizardConfiguring)`, while `dispose()` disposed all four
unconditionally. Every other phase renders through `_ => const Center(child: AppLoader())`
and never calls `_initControllers`, so **any user who left the page before the wizard
finished initialising — back button, a `WizardError`, a `WizardSaving` that navigated
away — tore the widget down into a `LateInitializationError` in production**. The
controllers are now created with the field and `_initControllers` assigns `.text`.

Its regression test is **untagged on purpose**. `run_tests.sh` excludes `golden||loc||ui`
and the sibling `pnp_no_internet_view_test.dart` carries `@Tags(['ui'])`, so a lifecycle
test placed beside it by convention would not have been in the set a PR cannot merge
past. Seven tests: one per loader-rendering phase including `WizardError` (the case where
the page was visibly useful and still could not be torn down), one from
`WizardConfiguring` so the fix cannot become "make `dispose` conditional and dispose
nothing", one on the prefill the eager initialisation must not lose, and the tripwire
below — which was deleted when the second finding was fixed upstream, leaving six.

#### The second finding: the ninth page was blocked in ui_kit, and that is why it stayed out for a day

`pnp_setup` renders `AppStepper`, and `AppStepper`'s bar variant overflowed **at every
width in every locale**. `_buildBarStepper` sizes its bars by dividing the width it was
given — `barWidth = (totalWidth - totalGaps) / stepCount` — while each bar is wrapped in
`AppInteractionSensor` → `AppFocusIndicator`, which pads `EdgeInsets.all(ringOffset)`
**unconditionally**: `needsOffset` is `!useGlow && ringOffset > 0`, with no reference to
whether anything is focused (`app_focus_indicator.dart:148`). `ringOffset` defaults to
`2.0` and this app never overrides `focusStyle`, so every bar is 4px wider than the
arithmetic allows and the `Row` overflows by **`stepCount × 4`** — in production as much
as under the sweep.

Measured, not inferred: a scratch declaration of this page over
`pnpWizardConfiguringState` failed **all 8 coordinates, 208 of 208 cells, at +12.0px
right at `app_stepper.dart:239`** — 3 steps, because that state carries split-band Wi-Fi
and two mesh nodes.

Three consequences, and they are why the page stayed `queued` for a day rather than being
declared with the other eight:

1. **It could not be fixed here.** `AppStepper` has exactly one call site in this app
   (`pnp_setup_view.dart:257`) and `ui_kit_library` is a tag-pinned git dependency
   (`ref: v2.40.1` at the time), so the fix was a PR there plus a bump here — outside this
   ticket's scope and outside this repo.
2. **It could not be fixed in the fixture.** The one wizard shape that lays out clean is a
   single-step one, because `_buildStepperForm` renders no `AppStepper` at all when
   `totalSteps == 1` — i.e. the fixture that hides the widget under test. #1378's own
   order of work forbids exactly that move: *fix the widget, then the fixture, then the
   page; do not work around it in the fixture.*
3. **So §8's graduation rule decided it.** Declaring the page would have put 208 cells of
   known debt into the gate and forced a second allowlist into existence, which is the
   whole substance of that rule. Wave 1 paid the rule by fixing `port_forwarding` first;
   wave 2 paid it by declining to declare, and then by declaring once the defect was zero.

The claim was pinned rather than described. A tripwire test at the bottom of
`test/page/instant_setup/views/pnp_setup_view_test.dart` asserted the arithmetic at two
steps — `incidents.map((i) => i.pixels)` equals `[steps * 4.0]` and
`incidents.single.file` contains `app_stepper.dart`, so an overflow of the same size from
one of our own `Row`s could not pass as this known one. **When ui_kit was fixed that test
went red**, which is the signal it was written to give, and the shape of the redness is the
part worth keeping: the incident list came back **empty**, not a different pixel count. An
empty list is the only failure that says the overflow is gone rather than moved, and the
test told its reader to require exactly that before acting.

#### How it closed

`linksys/privacyGUI-UI-kit#70` was fixed by `936c1da6` — the bar row is divided with
`Expanded` instead of a measured width, so the focus ring's unconditional 4px no longer
competes with arithmetic — and released as **v2.40.2**. Downstream that was:

1. **Bump both refs, and check the breaking change first.** `ui_kit_library` and
   `generative_ui` are pinned to the same tag, so both moved to `v2.40.2`. That release
   also carries ui-kit **#71**, which adds seven `required` parameters to `StepperStyle` —
   source-breaking in general and unexercised here, confirmed by `dart analyze` at 0 errors
   and 0 warnings before any test file was touched.
2. **Run the tripwire and read *how* it fails.** Empty incident list, as above.
3. **Then the prescribed order**: declare `kPnpSetupPageCase` over
   `pnpOverrides(pnpWizardConfiguringState)` requiring `AppStepper`, `AppTextField` and
   `AppPasswordInput` and forbidding `AppLoader`; add its `runOverflowSweep` call at 234
   cells; flip the roster row from `queued` to `swept` with its measured 34.3ms/cell; then
   delete the tripwire. The three oracles caught every bookkeeping consequence — the
   family's exact case list, the roster's swept set, its measured-`queued` count and the
   register's 16/27/2 — which is the design working: five red tests, none of them a page.
4. **Capture, and read the diff.** `page` 3,510 → **3,744**, +234 additive `clean` rows and
   nothing removed or changed (`overflow_baselines.md` §5).

Golden baselines shift with any ui_kit bump, and that drift is only visible in the private
`golden-ci` repo; it is accepted here rather than chased.

#### The fixture story #1370 got right for the wrong question

§11.6 answered **2 of 9** — `pnp_setup` and `pnp_waiting_modem`, the two rows carrying a
`-`. That answer is correct for the question the inventory asked: *does any existing
fixture get this view past its loader?* It is not the question the implementation had to
answer, which is *does any existing fixture get it to the shape worth measuring?* — and
there the count is **6 of 9**: five of the eight declared cases pin a phase, plus
`pnp_setup`'s own. The three that pin nothing are `pnp_isp_settings`, `pnp_unplug_modem`
and `pnp_modem_lights_off`, and the family oracle partitions the eight and asserts exactly
that split, so a later edit that quietly pins a sixth has to say so.

The *cost* of that, though, is closer to #1370's estimate than to six pages of work: one
override builder and three composed states, in two files, consumed six times. Per the
constitution's test-data split — builders in `test/mocks/test_data/`, whole composed
states in `test/mocks/test_data/scenes/`, overrides in
`test/mocks/provider_overrides/` — that is `pnp_scene_data.dart` (the three states plus
the Wi-Fi configs, mesh nodes and WAN settings they are built from) and `mock_pnp.dart`
(a `FixedPnpNotifier` that overrides `build()` and neuters the six transition methods, so
a pinned phase stays pinned across 208 pumps).

Two states are deliberately *fatter* than the page needs, because a thin fixture is a
green cell that measured nothing: `pnpCurrentWanSettings` sets `vlanEnabled` and both DNS
servers so the ISP forms render fully expanded, and `pnpSplitWifiConfig` carries three
bands and two guest bands. `pnp_static_ip`'s per-cell cost is the visible price of that,
below.

The counted headers move accordingly, and this is the first wave to move both: `swept`
7 → **15**, `queued` 36 → **28**, `measured` 25 → **29**, `needs_fixture` 16 → **14**.
`needs_fixture` falls by two for two different reasons — `pnp_waiting_modem` got a fixture
and is swept, and `pnp_setup` got a fixture and is *not*. Its row therefore carries a
figure rather than a `-`, because a `-` on a queued row is the finding "no fixture renders
this yet" and that is no longer true of it: all 208 cells rendered, and what they reported
was overflow, not a failed premise.

#### The measurement basis, and a rule this section adds

`# basis` stays §11.2's and §11.7's — an isolated `--plain-name` run over one page's 208
coordinate tests, read from `--reporter json` durations. #1378 adds a rule to it:
**three runs, median committed.** Four passes over `pnp_entry` read **21.2, 18.5, 11.6
and 10.9** ms/cell, because the first coordinate test of a run absorbs the font load and
the first pump, and on a page this cheap that fixed cost is most of the total.

| Page | #1370 | #1378 median | Drift |
|---|--:|--:|--:|
| `pnp_entry` | 38.6 | **11.6** | −69.9% |
| `pnp_unplug_modem` | 18.1 | **13.5** | −25.4% |
| `pnp_isp_settings` | 13.7 | **12.7** | −7.3% |
| `pnp_modem_lights_off` | 13.2 | **12.9** | **−2.3%** |
| `pnp_no_internet` | 12.5 | **14.7** | +17.6% |
| `pnp_pppoe` | 16.3 | **20.8** | +27.6% |
| `pnp_static_ip` | 36.5 | **59.6** | +63.3% |
| `pnp_waiting_modem` | — | **11.7** | new fixture |
| `pnp_setup` | — | **34.3** | new fixture |

**Only one of the seven comparable pages landed inside #1377's ±7% noise floor**, against
four of five in wave 1 — so that floor is a claim about pages costing 20–50ms/cell, not
about this family. Two causes, and they are worth separating:

- Below ~20ms/cell the two readings disagree by more than they agree, for the reason the
  `pnp_entry` series shows: the same fixed startup cost is a rounding error on a 50ms page
  and the majority of an 11ms one. Read any figure under ~20ms/cell as **±40%**, and
  re-measure before planning against it.
- `pnp_static_ip`'s +63% is **not** noise and should not be filed as such: this wave's
  fixture expands the DNS rows, so five `AppIpv4TextField`s render where #1370's default
  state rendered three. A cost that moves because the fixture got richer is a cost that
  moved for a reason, and the roster's `# basis-note` block says which.

The aggregate **fell**, and the median rule is why that is trustworthy: three runs of the
whole page file read 1m26s, 1m08s and 1m12s, so **1m12s of test clock for 3,120 cells —
23.1ms per cell**, against wave 1's 27.5ms over 1,456. Eight pages averaging under 20ms
pulled the family mean down, and 23.1ms is the number to plan the *gate* with. The first
of those three readings is worth keeping visible: taken alone it would have said 27.6ms
and reported the mean as flat, which is the same error the `pnp_entry` series shows one
level up.

One consequence for the operator's guide: the page file now **is** the inner loop.
Naming all five sweep files measures 1m10s against this file's 1m12s alone — the other
four overlap with it under `flutter test`'s per-suite concurrency, so the cheapest way to
make the pre-commit run faster is to make a page cell cheaper, not to name fewer files.

#### Counts

Measured 2026-08-26: the gate **1,543 → 1,636** (+93) and the suite **5,530 → 5,630**
(+100). The +7 gap is the lifecycle file, which is untagged by design (above) — every
other wave in this epic has moved both rows by the same amount, so a gap here is the
thing to check rather than to assume.

| File | Tests | `layout-gate` | Suite |
|---|---|--:|--:|
| `test/page/_shared/page_surface_overflow_test.dart` | 65 → **137**: 8 pages × (8 coordinates + 1 cell-count pin) | **+72** | **+72** |
| `test/layout_gate/families/page_surface_family_test.dart` | 31 → **51**: +4 wave-2 premise pins written out, +16 generated by the two per-case tests now looping fifteen cases | **+20** | **+20** |
| `test/layout_gate/page_roster_test.dart` | 39 → **40**: +1 re-checking `pnp_complete`'s exclusion against `lib/` | **+1** | **+1** |
| `test/page/instant_setup/views/pnp_setup_view_test.dart` | 0 → **7**, untagged | +0 | **+7** |
| | | **+93** | **+100** |

The roster oracle's one new test is the AC that asks whether an exclusion reason is *still*
accurate: it walks `lib/` for `RegExp(r'\bPnpCompleteView\s*\(')` and asserts the only
hit is the view's own file. An exclusion is a claim about the whole repo, and the only way
it stays true is for something to re-read the repo.

#### What this wave deliberately leaves unmeasured

- **`pnp_setup`'s 208 cells** — for one day, until ui_kit's `AppStepper` was fixed. The
  fixture existed, the tripwire was written and the roster carried the figure, so the work
  left was a dependency bump and not an investigation; v2.40.2 landed it and the page is
  swept at **234** cells.
- **The other phases of the pages that pin one.** Each declared case pins exactly one
  phase; the PnP flow's other branches are a second axis, the same decision
  `port_forwarding` took on tabs (§11.7).
- **`pnp_complete`**, still an exclusion, now re-checked by a test rather than by a
  reading.
- **29 page views**, in waves #1379 / #1380. The roster reads 16 swept, 27 queued,
  2 excluded. (#1379 took six of them the next day — §11.11 — leaving 21 queued.)

---

### 11.9 The width list, closed (#1372, decided 2026-08-26)

**1080 joins `kPageSweepWidths`; nothing is cut.** Nine widths, so a page is 234 cells
and the fifteen pages swept when this landed were 3,510 (sixteen and 3,744 the next day,
when `pnp_setup` joined — §11.8). The ticket existed because the list had been
assembled three times by three tickets (#1349 chose it, #1302 supplied the pinch, #1370
corrected what "golden CI's coordinates" meant) and nobody had ever asked it the two
questions a coverage list has to answer: **is anything missing, and is anything not
paying for itself.**

#### The argument that was rejected, and it is the obvious one

#1368 records golden CI flagging **53 screens at `screen1080`** the day that width was
added there, so "1080 finds things" reads as settled and "add it" reads as a formality.
It is not the reason 1080 is in the list, and the reason it is not is in this repo:
`test/fixtures/golden_overflow_warnings.json` is a **committed** capture of exactly such
a run (`--dart-define=screens=1080`, four locales, 2026-08-25, frozen by §3.5), and its
16 records land on precisely two sites —

| Site | Records | Worst | What it is |
|---|--:|--:|---|
| `firmware_update_card.dart:77` | 12 | +72px (`pl`) | the **loading** skeleton — `AppLoader` + `AppGap.md()` + one label in a `Row`, reached through `usp_admin_view.dart` |
| `usp_sliver_dashboard_view.dart:414` | 4 | +70px | the delete drop target that exists only in **edit mode** |

Neither appears in any of the five committed baselines, at any width, and neither *can*:
one is a state no fixture in this repo puts a page into, the other is a mode no sweep
enters. **What those two want is page and state coverage — #1369's job and #1380's — and
adding a width does not reach them.** Filing 1080 against #1368's 53 would have recorded
a false expectation: the next reader would go looking for the finds the new width bought
and conclude the gate was broken when it found none.

Read the caveat with the table, too: that capture is `screens=1080` **alone**, so it
cannot say whether those two sites also break at 320 or 480. The "all 53 were at
`screen1080`" shape of the claim is #1368's, from a multi-width CI run, and it is
cross-repo and uncommitted here.

#### The argument that carries it: the wide side was blind by construction

§11.1's table, extended. Every width the list held had been chosen for a **narrow**-side
reason — the 320px product floor, the four margin step-ups where the content box gets
*narrower as the screen gets wider*, the last width before the 906px step down — or for
the golden join. So:

| | content box |
|---|--:|
| widest box the eight-width list ever rendered (1681) | **977px** |
| widest box **1080** renders | **1032px** |
| widest box the app grants below the pinch (1240) | **1192px** |
| widest box the app grants at all (2560; ui_kit stops growing the margin at 1681) | **1856px** |

A defect that needs a **wide** box to appear — a fixed-count grid gaining a column, a
legend that grows with its chart, a `Row` of fixed-width children that only stops
wrapping when there is room for all of them — was outside this sweep **by construction**,
at every width, in every locale. 1080 is the cheapest close available: it is wider than
all eight, and it is a coordinate golden CI already runs, so it also closes §8's last
`file:line` comparability gap in the same 26 cells per page.

**The band is narrowed, not closed**, and that is stated rather than implied:
`page_surface_family_test.dart`'s new oracle pins 1032, 1192 and 1856 together, so the
residual gap is a number in a test rather than a thing nobody wrote down. It fails if
someone removes 1080 (the widest swept box falls back to 977) *and* if ui_kit changes
the margin table under either of the other two.

#### What was measured before deciding, and what it found: nothing

The wide side was swept before it was argued for. A scratch probe (deleted; `ui`-tagged,
`cell: null`, so no baseline row could be emitted) ran the **fifteen declared pages ×
1080 / 1240 / 1920 / 2560 × 26 locales = 1,560 cells** and found **zero** overflows.

That result is reported as-is, and it is why the section above argues coverage rather
than yield: **no find is claimed for 1080.** The probe carried a **positive control** —
`dhcp` pumped at 200px, below the 320px product floor — which returned 9 incidents, so
the host, the settle and the collector were proved to work before any "clean" verdict
from it was trusted. A print-only probe whose failure mode is silence needs one.

#### The cut side, which is the half the ticket expected to act on

Five widths have never produced a find: 905, 1241, 1280, 1441, 1681. Across #1370's
45-page inventory every overflow the page family has ever seen was at **320** (7 pages),
**480** (1) and **601** (2). The ticket's implied action was to cut the dead ones.

Nothing is cut, and the reason is what the widths are *for*:

- **1241, 1441, 1681 are margin step-ups.** They are not samples of a smooth axis; they
  are the three widths where the content box discontinuously narrows. The oracle test
  `'no step-up is missing from the list'` walks 321–2560px and would fail on their
  removal — correctly, because the list's stated construction is "every step-up", and a
  step-up with no find is a step-up that has not been broken *yet*.
- **1280 is a committed golden coordinate** (`GoldenDevice.desktop1280`), which is what
  makes §8's cross-pipeline join possible at all.
- **905 is the last width of the 32px margin**, the width the 906px step *down* is
  measured against.
- And the zero itself is weaker than it looks: #1370 swept 43 pages, but only **27** had
  a fixture that reached a loaded page. The other 16 rendered `AppLoader`, and a spinner
  is clean at every width — so "these five found nothing" rests on a smaller denominator
  than the headline count suggests.

1080 is the one width in the list that is **not** a step-up and **not** a floor, which is
why it needed its own structural pin: the step-up oracle cannot hold it, and without the
widest-box test above, a later cleanup that read the list as "step-ups plus golden
coordinates" would drop it as redundant with 1280.

#### Counts, and what moved

| | before | after |
|---|--:|--:|
| widths | 8 | **9** |
| cells per page | 208 | **234** |
| `page` baseline rows | 3,120 | **3,510** |
| committed dataset | 6,736 | **7,126** |
| `layout-gate` | 1,636 | **1,652** (+16) |
| `./run_tests.sh` | 5,630 | **5,646** (+16) |

The +16 is 15 (one coordinate group per swept page in
`page_surface_overflow_test.dart`) + 1 (the new oracle). Both rows move by the same
amount, which is the expected shape — nothing new is untagged.

`capture page` was re-run and the diff read row by row before it was accepted:
**390 rows added, 0 removed, 0 changed, every one of them `screen_px=1080`, every one
`clean`.** A purely additive diff is what "a width was added and nothing else moved"
looks like in the dataset; a single `no longer measured` row would have meant a coordinate
was traded rather than gained. The other four baselines are byte-identical.

Cost: the page file's median wall clock moves inside its own noise band — 1m27s, median
of {1m18s, 1m27s, 2m03s}, against #1378's 1m12s over 3,120 cells. **The spread between
those three readings is wider than this ticket's whole delta**, so the honest statement
is 24.8ms per cell and "not measurably slower", not a +12% regression. §1.2's rows are
re-measured accordingly.

#### One AC that could not be met, and it was unmeetable when filed

The ticket asked to land **before #1378 captured its baseline**, so that wave 2's 3,120
rows would never exist at 208 cells. #1378 landed earlier the same day; by the time this
ticket was picked up, that ordering was already gone. The remedy is the one this ticket
performs anyway — a re-capture — so the cost of the missed ordering is one extra
`capture page`, and it is recorded here rather than silently satisfied. The ticket's own
figures had expired the same way (seven pinned literals and 1,456 rows when filed;
fifteen and 3,120 when implemented) — a ticket's counts are a measurement with a date on
it, which is why every number above carries one.

---

### 11.10 Where the page cells run (#1371, measured 2026-08-26)

**Decision: every page stays in the PR gate, the page sweep stays one file, and the
split has a measured trigger instead of a plan.** No page is moved to a nightly lane,
no selection is narrowed, and nothing about wave 3 or wave 4 changes. What is new is a
ceiling — a page suite projected heavier than the gate takes *without* any page cells
in it has become the run's long pole — and a test that computes it every run, so the
file splits against a measurement and not against someone's intuition.

> **Amended 2026-08-26 (same day, Austin's call): the ceiling is reported, not
> enforced.** As shipped, `page_sweep_suites_test.dart` failed the build once a suite
> outgrew the floor. It now prints the projection and the headroom and fails on
> neither, and the split decision is taken **once, at the end of #1380**, with all 45
> pages measured. The reasoning is in [The ceiling is reported, not
> enforced](#the-ceiling-is-reported-not-enforced-amended-2026-08-26) below;
> everything else in this section — the arms, the rule, the crossover, the weighting,
> the membership register — stands as measured.

#### The premise the ticket was filed on, and it did not survive contact

The ticket's reasoning was sound and is worth stating because it is the reasoning
anyone would use: **a suite runs its own tests in sequence** (§3.4's Invariant 1 is
about fresh trees, not about parallelism, and `flutter test` parallelises across
*suites* only). Fifteen pages in one file is therefore a serial 90s block in the middle
of a run with cores to spare, and splitting it four ways should convert that into ~23s
of wall clock on four cores.

It does the opposite, and the reason is the part the premise leaves out: **a serial
block only costs wall clock once it is longer than everything it runs beside.** Under
`--tags layout-gate` there are 1,500 other tests and the whole test tree to compile
first — 149.79s of work that the page suite's 90s runs *inside*, not after. Splitting
does not remove 90s from the critical path because the 90s was never on it. What it
does add is four copies of a per-suite fixed cost: a new isolate, a fresh JIT warm-up,
and `loadAppFonts()` again.

#### The three arms

One session, one idle box, warm caches, every arm reconstructed from the same commit.
The `no page cells` arm holds the page suite and its oracle aside — it is not a
historical figure, it was measured for this ticket, because §11.3's "free at today's
size" bullet was two pages old and correcting it needs a same-session baseline.

| Measured | no page cells | **one file (today)** | four cost-balanced shards |
|---|--:|--:|--:|
| the page work by itself | — | 152 tests, **89.66s** | 152 tests, **94.48s** |
| …its user CPU / sys | — | 87.69s / 17.15s | **206.59s / 70.71s** |
| `--tags layout-gate` | 1,500 in **149.79s** | 1,652 in **195.41s**, then 197.69s | 1,661 in **216.74s**, then 205.73s |
| …its user CPU | 213.47s | 356.78s / 362.81s | 463.18s / 444.26s |
| `./run_tests.sh` | 5,494 in **196.89s** | 5,646 in **196.82s** | 5,655 in **257.61s** |
| …its user CPU | 238.16s | 371.87s | 472.34s |

The gate was run **twice per arm** because §11.6's cost figures drift ±40% and one run
each could not carry this conclusion. Every multiple below names the clock it is against.

**What the page work costs.** Against the **149.79s no-page gate**, the fifteen pages
are **+46.8s / +31%** (mean of 195.41 and 197.69). Against the **196.89s no-page
`./run_tests.sh`**, they are **−0.07s** — free to within the noise, at seven times the
page count that produced §11.3's "−1s of wall". So the two ratios that section
predicted have both held: near-zero where there are 320-odd other suites to hide
inside, near-serial where there are not.

**What sharding costs.** Against the **196.55s one-file gate** (mean of the same two
runs), four shards are **+14.7s / +7.5%** (mean 211.24s). Against the **196.82s
one-file `./run_tests.sh`**, they are **+60.8s / +31%**. Against the page file's own
**89.66s**, the four shards are **+4.8s** of wall — and **×2.36 the user CPU**
(87.69s → 206.59s) and **×4.12 the system time** (17.15s → 70.71s). That last pair is
the whole finding in two numbers: the work did not get faster, four copies of the
fixed cost got added, and on a box whose cores are already committed the CPU has to
come out of somewhere.

**Read the sign, not the size, on the gate.** The two one-file runs differ by 2.3s and
the two sharded runs by 11.0s, so a +14.7s delta is comfortably signed and softly
sized. The `./run_tests.sh` delta is one run each — but +60.8s is far outside any
spread either arm has ever shown here, and it points the same way.

#### The rule: a ceiling on the critical path, not a shard count

    a page suite's projected serial time  ≤  the gate's clock with no page cells

Today: **134.8s ≤ 149.8s**, so one file — 106.4s until #1379 added six pages (§11.11),
and 98.4s before `pnp_setup` became the sixteenth swept page (§11.8). The figure is not
this paragraph's arithmetic — `page_sweep_suites_test.dart` computes it from the roster
every run and prints it, which is why the ceiling is a test and not a note. (It reads
~14% above the 118s the twenty-two-page file measured, ~30% above the 82s at sixteen, and
read 10% above the 89.66s #1371 measured at fifteen, because it weighs every page at its
own measured `ms_per_cell` and those were measured one page at a time; a conservative
model is the right direction for a ceiling. **The headroom is now 15.0s — about two more
pages** — so wave 4 is where the projection crosses, and by then the crossing is a print
rather than a red.)

> **Superseded 2026-08-27 (#1380). The parenthesis above is the part that did not
> survive.** At 43 pages the model reads 336.1s and the file measures 558.25s — the
> "conservative … right direction for a ceiling" claim reverses, by 66%, and the three
> readings it was based on (+14%, +30%, +10%) were the whole margin it ever had. The
> inequality and the *rule* stand and are what §11.12 decides the split on; what a
> projection is worth does not. §11.12, "A page's cost is not additive", has the
> per-page measurement and the nine pages that carry the reversal.

The ceiling is the right criterion because it is the point where the trade changes
sign. Below it, splitting spends CPU and buys nothing, since the serial block is
hidden inside the rest of the run. Above it, the suite *is* the long pole and every
second removed from it is a second off the gate — and the +26% CPU becomes a price
worth paying rather than a pure loss.

**The crossover is about 27 pages** — `(149,790ms − 2 guards × 3,570ms) ÷ 234 cells ÷
22.4ms` — or five more than today's twenty-two. Two cruder estimates taken while the arms
were running said 19 and 25; they used the page work's own clock and the roster's raw
median rather than the ceiling, and are superseded by the line above. Nobody needs to
re-derive any of them: the oracle recomputes it and names the number of suites to
split into.

**It read 23 pages when #1371 measured it, and #1379 moved it *out* to 27** — not because
anything got faster, but because the roster's median `ms_per_cell` fell 26.2 → 22.4 when
six cheap entry surfaces joined 24 heavier pages (§11.11). The crossover is a statement
about the *median* page and the median is a moving quantity, so the useful figure is
never this arithmetic: it is check 5's print, which weighs each page at its own number.
Today that reads **134.8s against the 149.79s floor, 15.0s of headroom** — one wave of
pages, not four abstract ones.

> **Amended 2026-08-27 (#1380).** Wave 4 added 21 pages, the median fell again (22.4 →
> **21.5**, the roster's `usp_apps_view`), and the *modelled* crossover moved out once
> more, to **30 pages** — which the file had already passed. The measured crossover was
> behind it: the 43-page file measures 558.25s against a re-measured 145.20s floor, so
> the trade changed sign somewhere in the low twenties and the model did not see it. The
> ladder 23 → 27 → 30 is the model chasing a median while the real cost ran ahead; read
> it as a demonstration that the crossover cannot be estimated from per-page figures, not
> as three successive corrections of one number. §11.12 takes the decision on the
> measurement instead.

#### At 43 pages, which is where #1369 ends

> **Superseded 2026-08-27 (#1380): 43 pages is no longer a projection.** Everything in
> this subsection was written at 22 pages, about a future. That future is the current
> state of the tree, so read the subsection as the forecast it was and §11.12 for what
> arrived. Three of its numbers were wrong in ways worth naming: **321.3s** became a
> 336.1s model and a **558.25s** measurement; **"at least three suites"** became four;
> and **13 unmeasured rows** became zero — the medians those rows were weighed at were
> upper bounds, and one of them (`usp_sliver_dashboard_view`, the paragraph below) was
> over by 5.4×. What survives is the criterion: the ceiling is the point where the trade
> changes sign, and the split is decided against the floor.

The roster projects the full end state at **321.3s** — 43 in-scope rows, **30** of them
measured, the other **13** weighed at the measured **22.4ms/cell** median. That is
**2.14× the 149.79s floor**, so the sweep will need **at least three suites**, and this
is stated now so wave 4 can check one number instead of reopening the question. (It read
339.8s and 2.27× at #1371, on 29 measured rows and a 26.2ms median; the estimate moves
every wave, in both directions, which is why it lives in a test rather than only here.)

**A note on the median, because #1379 got it wrong once.** 30 measured rows is an even
count, so the median is the mean of the 15th and 16th — 21.8 and 23.0, giving **22.4**.
Taking the upper middle instead reads 23.0, and 23.0 is also `usp_menu_view`'s own new
figure, so the wrong number looks like a cross-check when it is a coincidence. #1371's
26.2 was an exact middle element on an odd 29 and so carried no convention with it.
Every figure on this page that ends in "at the median" is `statistics.median` over the
non-`-` rows of `page_roster.tsv`, and `page_sweep_suites_test.dart`'s crossover drive
pins the arithmetic against it.

**The ticket's own headline number expired while it waited.** #1371 is titled "where
8,944 cells run" — 43 pages × the 208 cells a page had when it was filed. #1372's ninth
width (§11.9) makes the end state **43 × 234 = 10,062**, and every figure above is
against 234. The projection is what the oracle computes from the roster, so it moves
with the width list and the measured column and never needs this paragraph re-derived;
the 8,944 in §11.3's table keeps its number because it is a dated measurement, not a
current claim.

**One page cannot be split, and it is the expensive one.** `usp_sliver_dashboard_view`
measures **315.4ms/cell** — 234 cells is **73.8s alone**, a third of the whole
projection (§11.6). 234 cells of one page are a single `runOverflowSweep` call, so the
smallest possible suite containing it is 73.8s. That fits under the 149.8s ceiling with
room to spare, which is the reassuring answer: at 43 pages three suites of ~113s each
are achievable *and* the heavy page fits in one of them. If a future measurement ever
pushed a single page past the ceiling, no bin could satisfy it and the answer would
have to be a cheaper fixture, not a smaller bin — `page_sweep_suites_test.dart` exempts
a solo page above the mean from the balance check for exactly this reason, and
deliberately does **not** exempt it from the projection it reports.

> **Corrected 2026-08-27 (#1380). The expensive page was not expensive, and the
> reassuring answer was reassuring about the wrong page.** `usp_sliver_dashboard_view`
> had no fixture when #1370 timed it, so its **315.4ms** was the cost of failing 234
> cells through an `AsyncError`, not of rendering the dashboard. With a fixture it
> measures **58.6ms** — 5.4× cheaper, 13.7s rather than 73.8s, and no longer a third of
> anything. The heaviest single page in the finished roster is `usp_local_network_view`
> at **104.7ms** = 24.5s modelled, which is 29% of a quarter-suite and still fits; in
> situ it runs at **417.7ms/cell** = 97.7s, which is 70% of a quarter-suite and only just
> fits (§11.12's ratio table). So the paragraph's
> conclusion holds — every page fits in a bin — and its arithmetic does not, and the
> reason it does not is the one #1380 was told to check first: **a queued figure is an
> upper bound, not a prediction.**

#### The ceiling is reported, not enforced (amended 2026-08-26)

The ceiling shipped as an assertion: `page_sweep_suites_test.dart` failed once a
suite's projection passed 149.8s. Austin reversed that the same day, and the objection
was that the assertion is an alarm set for a time that can already be read off this
page. Three facts, all of them already in this section:

- **The end state is known, not discovered.** 43 pages project to 321.3s, 2.14× the
  floor, so the ceiling will certainly be crossed at wave 4. (It read 339.8s and 2.27×
  when this was written; #1379's six cheap pages moved the median under it. The
  argument does not turn on the ratio, which is why the figure could go stale here
  without the reasoning noticing — and why it is now derived in one place.) A test that goes red then
  reports something this section already states, at the cost of blocking whichever PR
  happens to add the 23rd page.
- **A red would contradict its own evidence.** The three arms measured splitting as a
  **net loss** at today's size (+14.7s on the gate, +60.8s on `./run_tests.sh`, ×2.36
  user CPU). The remedy the assertion would demand is the one the same ticket measured
  as the wrong trade until the crossover — and the crossover is a projection, not an
  observation.
- **The bound loosens with age.** 149.8s is a laptop figure whose divisor is *the rest
  of the test tree*: it is what the page suite hides inside. That tree grows every
  wave, so the floor rises, so the honest reading of a red is "re-measure the floor"
  at least as often as "split the file" — which is a poor thing to put on a PR gate.

So the projection is printed on every run, today as

    [page sweep] page_surface_overflow_test.dart: 16 pages project to 106.4s of serial
    pumping against a 149.8s floor — 43.3s of headroom. Reported only; #1380 decides.

and over the floor it prints the overshoot and how many suites of similar weight that
implies. The split decision is taken **once, at the end of #1380**, when all 45 pages
carry a measured figure and the three arms can be re-run against the real thing instead
of against a median.

> **Amended 2026-08-27 (#1380): the decision was taken, the reporting stayed.** All 45
> rows carry a figure, the arms were re-run at 43 pages, and the answer is **four
> suites** (§11.12) — *reversed to one suite later the same day once the gate was measured
> on the 4-vCPU runner instead of the 10-core laptop; §11.12, "The lane count, not the page
> count".* The print now reads
>
>     [page sweep] page_surface_overflow_test.dart: 43 pages project to 336.1s of serial
>     pumping against a 149.8s floor — over by 186.3s, which is at least 3 suites of
>     similar weight. A projection is a floor on the cost, not an estimate: it sums
>     measured per-page figures, and #1380 measured this file at 558s where the sum reads
>     336.1s. Reported only, and no split follows from it: this floor is a five-lane laptop
>     figure, and on the 4-vCPU PR runner the whole gate is 508s with this suite alone for
>     just its last 53s, so sharding buys ~50s and costs ~87s (§11.12).
>
> **"At least 3" and "no split follows" are not in conflict**, and the sentence between
> them is why: 3 is `ceil(336.1 / 149.79)` over the *model*, on a floor measured with five
> test lanes. The print keeps computing the model's floor because that is the only figure a
> test can derive from the committed roster; what the roster cannot hold is the machine the
> gate runs on, so the decision is recorded in prose because it rests on a measurement no
> test can take. Its first form was "four suites", from the same laptop the floor came
> from; the runner reversed it hours later.
>
> Two of the three bullets above have to be re-read in light of that. The first still
> holds and is now unarguable — the crossing is history, not a forecast, so a red would
> report a fact this page states. The second **reversed, and then reversed back**:
> splitting looked worth ~400s of gate wall clock for ~+120s of CPU on cores that are
> idle, which is true of a 10-core laptop and false of the runner, where the cores are not
> idle and the recoverable wall clock is ~50s. The third holds, and was checked rather than
> assumed: the floor was re-measured at **145.20s** with 73 more tests in it, 3% *below*
> #1371's figure, so it did not rise — but the same measurement on two lanes rather than
> five reads ~455s, so the concern was right that the constant is fragile and wrong about
> which way it moves. What keeps the ceiling reported rather
> than enforced is now a fourth reason, and a stronger one: the red would be **correct**,
> and no PR author can act on it, because the remedy is a four-file refactor with its
> own A/B — so an assertion would block whoever happens to touch the roster next until
> that ticket lands.

**What stays enforced is membership.** A page that silently loses its
`runOverflowSweep` call is a coverage loss no other PR-gate test can see (the three
records above all stay green, and `page.tsv` would show it but nothing in the gate runs
that diff). That is a different class of fact from a suite being slow: a slow suite is
visible in the run it slows, a missing page is visible nowhere. The balance check, the
guard pairing, the suite-count pin and the discovery-by-content all keep their teeth;
only the wall-clock projection was downgraded.

#### The weighting rule, and what a `-` row does when it gains a figure

A suite's weight is the sum of its pages' **measured** `ms_per_cell` from
`test/fixtures/page_roster.tsv`, × 234 cells, + 3.57s per readability guard it holds
(§11.2's measurement: 52 pumps, 68.7ms each). Two properties make that honest:

> **Amended 2026-08-27 (#1380): the guard term is now 4.465s.** Wave 4 added eleven
> guard groups, so the term stopped being a rounding error and got re-derived from the
> whole set rather than from #1349's one group: **13 groups, 18 tests, 845 pumps** across
> the sweep file, 58.0s in the same json run, ÷ 13 = 4,465ms per group. It is charged per
> *group* because a group is what a suite holds — `kReadabilityGuardPages` maps a page to
> its guards, and a guard cannot be moved to another shard without its page. The old
> figure was 25% low, and at four suites that difference is which shard 58.0s lands in
> rather than a decimal on a printed total.

> **Amended 2026-09-14 (#1549): the guard term is now 6.939s**, re-derived twice in one
> ticket — 4,465 → 5,702 when the OTA card's reflow gained a guard, then 5,702 → 6,939
> when the manual card's did. Same unit, same rule, and the group count did not move:
> **13 groups, 20 tests, 1,313 pumps**, ÷ 13 = 101 pumps a group × 68.7ms. Two things this
> pair of steps settles about the term itself. First, a guard is not a fixed cost: each of
> these two tests watches a reflow reached by different widths in different *locales*, so
> neither can be a 320px column and both sweep the full 9 × 26 = 234, moving the mean by
> 1,237ms where a 34-pump guard would move it by 180. Second, the mean is now visibly not
> a bound — `admin` holds five guards and **601 of the 1,313 pumps**, so a shard taking
> that page would take 41.3s of real work while being billed 6.9s. That gap is the price
> of a mean with no per-group verifier, and §11.12's reason for choosing one stands: a
> hand-copied pump count per group drifts, arithmetic anyone can redo from the loops does
> not. The live figure is `kReadabilityGuardWeightMs`; the two paragraphs above are the
> record of how it got there, not the current value.

- **No page is ever weighed by a guess.** `page_roster.dart` rejects a `swept` row with
  no figure, so a page is measured before it can be declared, and it carries its own
  measurement from its first green run. `pageSweepSuiteWeightMs` throws rather than
  counting a missing figure as zero — a reported number that understates itself is
  worse than one that is absent.
- **A `-` row gaining a figure moves the projection, never a suite's weight.** The 13
  unmeasured rows are queued, not swept; they contribute to the 321.3s end-state
  estimate at the median and to nothing else. When #1380 measures one and onboards it,
  the page arrives with its own number and the *projection's* guess for it disappears.
  #1379 did that six times, and it moved the projection *down* — six pages arriving
  with real figures cheaper than the median they had been guessed at (§11.11).
  So a queued page that turns out to be expensive can bring the crossover closer — and
  it does that by moving the date the ceiling is crossed, not by silently making a
  suite heavier than it reads.

> **Closed 2026-08-27 (#1380): there is no `-` row left.** All 43 swept pages carry a
> measured figure and the two excluded ones carry a reason, so the second property above
> is now history rather than a rule in force — it will apply again only if a page is
> declared before it is measured, which `page_roster.dart` still refuses. The direction
> held for all 13: not one came in *above* its queued figure. The extreme was
> `usp_sliver_dashboard_view`, 315.4 → 58.6.

The ±25% balance tolerance is a decision rather than a measurement: loose enough that
§11.6's ±40% per-page noise cannot trip it alone, tight enough that no suite can grow
into the long pole while the others idle. It is vacuous at one suite, and it is written
now so the split needs no new assertion on the day it happens.

> **Amended 2026-08-27 (#1380): it is still vacuous, and it is now also unusable as
> written.** The four suites §11.12 first decided on — since reversed to one on the
> runner's numbers, but the objection outlives the count and applies to any split — cannot
> be balanced on this rule, because
> the rule balances on the roster column and that column is not a share of the file's
> wall clock (§11.12's ratio table: 0.45× to 4.47× per page). The tolerance and the
> exemption stay in the oracle — they are correct machinery over the wrong input — and
> the successor that moves the calls has to compute the bins from in-situ per-test
> durations. That is one of the three reasons #1380 declined to perform the split itself.

#### The property that was given up, and it is not the one the split would have cost

Sharding would have cost the property that the swept inventory is one file a reviewer
reads top to bottom. Keeping one file keeps that — and measuring the alternative turned
up something better worth knowing: **that property was never machine-checked.** Delete
one of the twenty-two `runOverflowSweep` calls today — sixteen when this was written —
and

- `page_surface_family_test.dart` stays green (`kPageSurfaceCases` is intact),
- `page_roster_test.dart` stays green (its `swept` rows still match that same list),
- `page.tsv` would show it, as 234 rows reading `no longer measured`, and **nothing in
  the PR gate runs that diff**.

So the register was kept when the shards were not:
[test/layout_gate/page_sweep_suites.dart](../../test/layout_gate/page_sweep_suites.dart)
and its oracle, **+20 tests and no measurable time** — the pair took the gate to
**1,672 tests in 2m49s at 354.70s of user CPU**, against 1,652 in 195.41s/197.69s at
356.78s/362.81s for the same selection an hour earlier, so the register is cheaper than
the session noise on the wall clock and flat on CPU (§1.2) — discovering page sweep suites by
*content* (any `*_test.dart` under `test/page` calling `PageSurfaceFamily`) so a second
suite cannot arrive unregistered. Each of its five assertions was watched red against
the real tree before it was green — dropped tag, count pinned wrong, a page swept
twice, a page swept by nothing, a guard's group title reworded, and (while it was still
an assertion) the ceiling crossed — and the `each assertion can fail` group keeps
driving the same checks over synthetic registers, because a hand check that happened
this afternoon is not a guard. The ceiling's red-drive outlived the assertion it drove
and is kept as the crossover's own test: it is what says the number is 27 pages.

**What was given up is one thing, and it is stated in the usage doc too**
([overflow_gate_usage.md](overflow_gate_usage.md) §1): that oracle carries
`layout-gate` and **not** `overflow`, because it pumps no cell. So `--tags overflow`,
the pre-commit selector, does not check membership — delete a sweep call and the
pre-commit run goes *greener*. `./run_tests.sh` and the PR gate are what turn red.
This is the same line #1382's roster oracle sits on, and both stay inside
`./run_tests.sh` for the reason recorded there: an oracle that runs on a schedule
cannot stop a page from escaping this afternoon.

#### What did not move

`kPageSweepWidths` (nine, §11.9), `kPageSurfaceCases` (fifteen at the time, sixteen since
§11.8), the 3,510 `page` baseline rows, `--tags overflow`'s 429 tests, every fixture, and
the wave ladder. `tool/overflow_baseline.sh`'s `suite_for page` still names the one file,
and `check page` still diffed 3,510 rows against 3,510 rows. The four shards were built,
measured, green, and deleted; what survives of that design is what a future split will
want anyway — cost-balanced bins, guards travelling with their pages, and the two
constants that encode both. (Both constants moved once, at #1379: the suite count did
not, the case count and the register's own literals did — §11.11.)

---

### 11.11 Wave 3: the six entry surfaces onboarded (#1379, landed 2026-08-26)

The pages a user meets **before there is a session** — the landing page, the three
local-login pages, the menu the dashboard hands off to, and the first-login firmware
screen. On the day it landed the gate swept **twenty-two** pages, `page` held **5,148**
cells and the committed dataset was **8,764** rows. (#1380 closed the axis a day later:
43, 10,062 and 13,677 — §11.12.)

**The wave's main finding is that the prediction it was filed on was wrong.** #1379's own
body said to expect overflow finds here, on the reasonable grounds that login pages are
narrow-column forms rendered in 26 locales. #1370 had already falsified that for the five
measurable ones — all five at zero across 208 cells — and this wave re-confirmed it at
nine widths: **no widget in this repo was touched for an overflow.** So wave 3 is five
declarations and one fixture, and the useful generalisation is the negative one: **a
wave's cost is not readable off how form-like its pages look.** Wave 2's state-machine
screens, which look nothing like forms, needed six fixtures; wave 3's forms needed one.

| Page | Arrived at | Fixture | Work |
|---|---|---|---|
| `home` | zero | — (watches nothing) | one case, one declaration |
| `login_local` | zero | `localLoginWithHintState` + a `sessionProvider` stub | the wave's only *blocking* fixture |
| `local_router_recovery` | zero | `routerRecoveryTwoAttemptsLeftState` | one case, one declaration |
| `local_reset_router_password` | zero | `routerPasswordValidState` | one case, one declaration |
| `menu` | zero | `lanDataProvider` + `uspInstantPrivacyProvider` | a fixture for what is *measured*, not whether |
| `auto_parent_first_login` | zero | `autoParentFirstLoginOverrides` | the roster's 45th file; the wave's only new behavioural fixture |

`known_overflows.json` is still `{"tracking": {}, "allowlist": {}}` — three waves and a
pilot in, the file has never held an entry — and the `page` baseline grew by **1,404**
rows, every one `clean`, with none removed and none changed.

#### The filed arithmetic had already expired, in the direction §11.9 caused

The ticket asked for `page` to go **3,328 → 4,576**, which is 6 × 208. It went
**3,744 → 5,148**, which is 6 × 234. Both figures were right when written: the ticket was
filed before §11.9 added `1080` to `kPageSweepWidths`, and every page in the family
widened by 26 cells on the day that landed. This is the third ticket in the epic whose
cell arithmetic expired between filing and implementation (§11.7's seven literals, §11.9's
own re-pinning), and the standing instruction it argues for is the one already in the
roster's `# basis-note` block: **re-derive a ticket's counts from the code before
implementing it, and report the drift rather than quietly meeting the new number.**

#### Five of the six have no loading state, so `forbids` is inert on them

This is the wave's structural finding, and it is #1366's lesson arriving as five pages at
once. `PageSurfaceCase.forbids` naming `AppLoader` is the cheap half of a premise: it
catches the single most likely thing a broken fixture measures. On these six it catches
almost nothing.

| Page | Its loader |
|---|---|
| `local_router_recovery`, `local_reset_router_password`, `menu` | no loader anywhere in the file |
| `home` | `AppFullScreenLoader` behind `final bool _isLoading = false` — dead code |
| `auto_parent_first_login` | the loader **is** the content |
| `login_local` | the only live one: `loading:`, and `data:` while `_p != null` |

So `requires` carries the whole premise here, and two of the six pin something a widget
type cannot express at all — `remainingErrorAttempts != null` puts a two-line localized
paragraph under the pin field, and `localPasswordHint` puts an `AppExpansionPanel` row in
the login card. Both are asserted in `page_surface_family_test.dart` against the *scene*
rather than the case, which is the honest shape for a premise `requires` cannot hold.

#### The one loader-is-content exemption, and why it is a set rather than an omission

`auto_parent_first_login_view.dart` exists to say "we are installing firmware, do not
unplug the router". Its `AppLoader` is the subject of the screen, so it is the one case in
the family that cannot forbid one. The exemption is declared as
`kPagesWhoseLoaderIsContent`, a pinned set, and **not** by leaving `AppLoader` out of that
case's `forbids` list — because the second is indistinguishable from the silent narrowing
#1364/#1366 found three times. The oracle drives both branches off the one value: an
exempt case must *require* `AppLoader`, and the set's membership is pinned by name. A page
that "always shows a spinner" is usually a page whose fixture has not been written yet,
which is what a `-` in the roster is for.

It was also the one page #1370 could not measure, for a reason its `-` recorded exactly:
the real `checkAndAutoInstallFirmware()` returns **false**, and false makes the view
`finishFirstTimeLogin()` and then `goNamed(RouteNamed.dashboardHome)` — a route the
family's single-route host does not have. `firmwareAvailable: true` is what keeps the page
mounted, and it is the honest branch rather than the convenient one: the screen only
exists when there is firmware to install.

#### The measurement basis, and the drift a fixture explains

`# basis` and the three-runs-median rule stay §11.2/§11.7/§11.8's.

| Page | #1370 | #1379 median | Drift |
|---|--:|--:|--:|
| `local_reset_router_password` | 26.2 | **26.4** | **+0.8%** |
| `login_local` | 23.3 | **21.8** | **−6.4%** |
| `local_router_recovery` | 21.6 | **19.1** | −11.6% |
| `home` | 13.8 | **11.0** | −20.3% |
| `usp_menu_view` | 40.1 | **23.0** | **−42.6%** |
| `auto_parent_first_login` | — | **19.9** | new fixture |

**Two of five inside #1377's ±7% floor**, and all three misses moved *down*. Two of those
are inside the ±40% band §11.8 established for sub-20ms figures. The menu's is not — 40.1
is well above that band — and it has the same class of cause as `pnp_static_ip`'s +63%,
running the other way: **#1370 measured this page with no overrides**, where
`lanDataProvider` and `uspInstantPrivacyProvider` both reach a USP service and land in
`AsyncError`. An error path costs a throw, a stack capture and a log line, and #1370 paid
for two of them in each of 208 cells. Wave 3's fixture returns both values, so the page
got cheaper by being made *more* complete.

The rule that falls out, and it is a rule for #1380 rather than a footnote: **a queued
figure taken without a fixture is not a prediction of the swept figure, and where the two
differ it reads high.** Treat the queued column as an *upper* bound for every row whose
fixture does not exist yet — which is 13 of the 21 remaining.

#### Counts

Measured 2026-08-26: the gate **1,685 → 1,764** (+79) and the suite **5,678 → 5,757**
(+79). **The same amount on both rows**, which is the check every wave in this epic runs
and wave 2 failed by +7 — a gap means a file that is in one selection and not the other,
and wave 3 added no untagged test because it fixed no widget.

| File | Tests | `layout-gate` | Suite |
|---|---|--:|--:|
| `test/page/_shared/page_surface_overflow_test.dart` | 162 → **222**: 6 pages × (9 coordinates + 1 cell-count pin) | **+60** | **+60** |
| `test/layout_gate/families/page_surface_family_test.dart` | 55 → **74**: +12 generated by the two per-case tests now looping twenty-two cases, +6 wave-3 premise pins written out, +1 pinning the loader exemption set by name | **+19** | **+19** |
| `test/layout_gate/page_roster_test.dart` | 40 → **40**: three pins moved and one exclusion assertion widened, no test added | +0 | +0 |
| `test/layout_gate/page_sweep_suites_test.dart` | 20 → **20**: two literals and the crossover drive moved, no test added | +0 | +0 |
| | | **+79** | **+79** |

The two registers adding no test is the shape to expect from here: they are parameterised
over the roster and the case list, so a wave moves their *literals* and not their count.
Both were watched red on those literals before being made green — the roster's three
(`8 queued … 13 still need a fixture`, `22 swept, 21 queued, 2 excluded`, and the clean-22
paragraph) and the register's two — which is the only reason a moved pin is different from
a deleted one.

**The wall clock, and a heuristic that stopped working.** The page file alone reads
**1m53s / 1m58s** at 5,148 cells, which is **21.9ms per cell** — the same rate as wave 2
measured at 3,744, so six more pages bought no economy of scale and cost none either. The
five named sweeps read 2m11s / 2m17s and `--tags overflow` 3m14s / 3m32s, both 499 tests.
And the pair below them is now **inverted**: `--tags layout-gate` reads 3m45s / 3m54s
against `./run_tests.sh`'s 3m27s / 3m32s, so the gate's wall clock exceeds that of the
whole suite containing it. §1.2 has called that "impossible on a quiet box" since #1371 and
used it as its contention check; it is neither impossible nor contention. The page file's
~113s of serial pumping is the long pole, the tag leaves the other workers idle behind it,
and the untagged run fills them with the other 4,000 tests. The user CPU still shows the
containment (392.96s against 400.18s), so **that is the column a contention check has to
read from now on** — and the inversion is itself the ceiling §11.10 reports, showing up on
a clock instead of in a print.

#### What this wave deliberately leaves unmeasured

- **Every branch of these six but one.** Each case pins one state, and on these pages the
  unpinned states are where the layout risk actually is: `local_router_recovery` has a
  `remainingErrorAttempts == null` branch with no paragraph under the pin field,
  `login_local` has a no-hint branch with no `AppExpansionPanel`, `menu` has
  `privacyEnabled: false` where an `AppBadge` disappears, and `auto_parent_first_login` has
  the `firmwareAvailable: false` branch that navigates away. Same decision `port_forwarding`
  took on tabs (§11.7) and the PnP flow took on phases (§11.8), and the same second axis
  #1380 will have to price.
- **`login_local`'s seven `AppPasswordRule` rows**, which render only while the password
  field has focus. They are the one piece of content on these six pages that a sweep cannot
  reach without driving the page, and they are the narrowest column in the wave — 26 locales
  of rule text inside a login card. Recorded in `login_scene_data.dart` beside the fixture
  rather than here, because that is where whoever writes the focused variant will look.
- **21 page views**, all of them #1380's. The roster reads 22 swept, 21 queued, 2 excluded,
  and 13 of the 21 still have no fixture — which is exactly the set this wave's drift
  finding says to read as an *upper* bound.

### 11.12 Wave 4: the last twenty-one pages, and the epic's final distribution (#1380, landed 2026-08-27)

Everything left. On the day it landed the gate swept **43** pages, `page` held **10,062**
cells and the committed dataset was **13,677** rows. With the two exclusions that is **45 of
45 page views under `lib/page/` accounted for**, which is what #1369 was opened to reach.
(Those three numbers moved twice more without a page being added: #1489 re-cut the same 43
pages as **48 cases**, 11,232 and 14,847 — §11.13, and the last bullet of this section is
the claim it falsified. Two later moves are recorded above: #1549's split added the 44th page
as the 49th case, and #1554 §4 added a 50th case to a page already swept — the first one whose
second case is a *fixture state* rather than a tab — for **44 pages as 51 cases**, 11,934 and
15,549.)
(13,677 and not 13,678 because the `dev-2.7.0` merge landed on this branch the same day
and #1367 retired one forced-form coordinate on the way in — §1.1's note on the first cell
this gate ever lost. Nothing in this section's page arithmetic moves: the subtraction is
entirely on the `forced_form` side.)

**This wave has a different shape from the three before it, and the difference is the
finding.** Waves 1–3 were *chosen*: the pilot took a cost bracket, wave 1 took the pages
whose fixture already existed, wave 2 took a flow, wave 3 took the entry surfaces. Wave 4
is a **remainder**, and a remainder is where a wave stops being able to pick the clean
ones. The three chosen waves needed **one** widget fix between the twenty pages they
added. This one needed **fourteen**, on eleven of its twenty-one pages. Those are not
different populations of page; they are different populations of *choice* — so the
generalisation to carry forward is that **an epic's per-page fix rate is an artefact of
its ordering, and the last wave pays what the earlier ones deferred.** §8's graduation
rule was paid fourteen times over rather than repealed once, and
`known_overflows.json` is still `{"tracking": {}, "allowlist": {}}`: four waves and a
pilot in, across 10,062 cells, the file has never held an entry. (#1489 later took it to
11,232 without an entry either — but only because #1488 fixed 35 red cells in `lib/` first,
which is §11.13's whole point. Its other three tabs needed no fix at all.)

**Fourteen is a count of *coordinates*, and it is the count worth quoting.** A coordinate
is a `file:line` the collector reported — the same key `known_overflows.json` would have
taken had any of these been allowlisted — and the line numbers below are therefore the
**pre-fix** ones, as everywhere else in this document. Fixing those fourteen took **sixteen
edits in 13 files** (+566/−222, `git show --numstat f5d35f00`): two coordinates needed two
edits each, because
`usp_timezone_card.dart:71` and `firmware_update_card.dart:77` each had a sibling in the
same row that had to give up width before flex could do anything. Both counts are exact;
they answer different questions, and neither is "how many pages" (eleven).

| Page | ms/cell | Arrived at | Fixture | Coordinates fixed |
|---|--:|---|---|---|
| `advanced_settings` | 13.6 | 4 of 234, +43px `fr_CA`, and at **601px** | — (watches nothing) | `usp_advanced_settings_view.dart:110` |
| `remote_assistance` | 13.4 | zero | `gateSessionPendingInfo` | — |
| `support` | 15.1 | zero | `deviceCredentialsOverrides` | — |
| `unified_diagnostics` | 15.2 | 9 of 234, `fr` short by 74px | — | `diagnostic_start_view.dart:125` |
| `firmware_update` | 19.4 | 50 of 234, worst +357px `ru`, +160px `en` | `firmwareUpdateOverrides` | `firmware_update_view.dart:546` |
| `router_assistant` | 21.6 | 7 of 234, worst +89px `tr` | `routerAssistantOverrides` | `router_assistant_view.dart:409` |
| `test_console` | 54.2 | 52 of 234, +109px in **every** locale | — | `usp_test_console_view.dart:1147` |
| `sliver_dashboard` | 58.6 | zero | `dashboardPageOverrides` | — |
| `usp_dashboard` | 63.5 | zero | reuses `sliver_dashboard`'s | — |
| `admin` | 22.2 | 30 of 234 + 234 of 234 | `adminPageOverrides` | `usp_timezone_card.dart:71` (two edits), `firmware_update_card.dart:77` (two edits) |
| `apps` | 21.5 | 16 at 320px, 234, 11 at 601px | `appsOverrides` | `usp_apps_view.dart:90`, `:155`, `:159` |
| `dmz` | 32.3 | zero | `dmzOverrides` | — |
| `firewall` | 18.5 | zero | `firewallOverrides` | — |
| `instant_privacy` | 19.3 | +110px at 320px in 14 of 26 locales | `instantPrivacyOverrides` | `instant_privacy_view.dart:172` |
| `instant_safety` | 14.5 | zero | `instantSafetyOverrides` | — |
| `internet_settings` | 36.1 | 5.5px in all 26, at 601px alone | `internetSettingsOverrides` | `usp_ipv6_section.dart:170` |
| `ipv6_port_service` | 19.6 | zero | `ipv6PortServiceOverrides` | — |
| `local_network` | **104.7** | +12.0px `ru` at 320px | `localNetworkOverrides` | `usp_local_network_view.dart:399` |
| `static_routing` | 17.8 | zero | `staticRoutingOverrides` | — |
| `statistics` | 45.3 | zero | `gateStatisticsOverrides` (authored) | — |
| `system_log` | 16.2 | +20.0px to +85.0px, all 26 locales, **both** cards | `gateSystemLogState` (authored) | `usp_system_log_view.dart:100` |

`admin`'s two coordinates are worth reading twice: neither is in `lib/page/admin/views/`
alone. One is a component (`usp_timezone_card`) and one is a card owned by another feature
(`firmware_update_card`), so a per-directory reading of this table would attribute two of
the wave's finds to the wrong pages. What the sweep tests is a **page**, and a page is
whatever it composes.

#### The fixture bill, and why #1370's count of it was low by five

**Eighteen of the twenty-one pages needed a fixture; #1370's `needs_fixture` column said
thirteen.** The three that need none are `advanced_settings`, `unified_diagnostics` and
`test_console`, which render under `commonOverrides()` alone. The eighteen were served by
**sixteen files**, because two files each serve two pages:

- **Nine override builders moved verbatim** out of `test/golden_test/golden_framework/mocks/`
  under #1361's import ban, with their fixtures moved to `test/mocks/test_data/scenes/` and
  the golden suite repointed by a two-line import change. Eight are 1:1 — same two
  declarations in, same two out. `admin` is the exception and grew from 2 declarations to
  6, because the gate pins four providers the golden suite left live.
- **Ten fixture files moved**, one more than the builders: `statistics`'s fixtures came out
  of `test/golden_test/` while its builder already lived in `test/mocks/`.
- **Six authored from nothing** — `apps`, `system_log`, `router_assistant`,
  `remote_assistance`+`support` (one file, two pages), `sliver_dashboard`+`usp_dashboard`
  (one file, two pages), and `firmware_update`.
- **One superset wrapper authored beside a builder that already worked**:
  `gateStatisticsOverrides()`. The golden fixtures exist, but **split across three tab
  states**, and the gate pumps tab 0 and cannot tap — so a fourth composed state had to
  populate every provider at once. Expect this one again: a golden suite's fixtures are
  arranged per interaction, and a sweep has no interactions.

**The gap between 13 and 18 is a finding, not an error in either number.** #1370's column
counted the pages it *could not measure*, which is not the same set as the pages that owe a
fixture, and the five it missed are five pages whose fixture-less render was good enough to
time:

- `firmware_update` — a builder existed, in `test/golden_test/`, which #1361 forbids the
  gate from importing. A builder in a banned location is fixture debt even though `grep`
  finds it. This one is also the wave's only fixture that was **not** moved: the golden
  mock overrides nine methods and takes three required parameters, so it was left where it
  is and a leaner gate-side builder written beside it. That leaves `firmwareUpdateOverrides`
  and two `Fixed…Notifier` classes defined twice in the tree, which #1361 still owes; the
  signatures differ enough that importing the wrong one fails to compile rather than
  rendering the wrong page.
- `support`, `router_assistant`, `remote_assistance` — no builder anywhere. Reachable at a
  page level, so `#1370` timed them; nothing pinned their state, so the cell would have
  been whatever the service returned.
- `sliver_dashboard` — the 315.4ms/cell artefact. A page that is expensive *because* it is
  unpinned reads as measured and is not.

The generalisation for the next family: **a page is fixture debt unless a builder that the
sweep is allowed to import gets it past its loader.** Location and reachability are both
part of that, and a cost figure is evidence of neither.

#### Six kinds of defect, and only two of them are locale defects

The fourteen coordinates are worth reading as a taxonomy, because the epic's stated premise
was that a page-level sweep finds *locale* overflows and the finding is that it mostly does
not. Counted by **edit** rather than by coordinate, so the six classes sum to sixteen:

1. **The responsive band nobody declared** (2 edits) — `usp_apps_view.dart:159` and
   `usp_timezone_card.dart:71` at 601px. `AppResponsiveLayout`
   defaults its tablet arm to `desktop`, so a 601px screen took a multi-column layout
   whose columns are **narrower than the single column a 320px phone gives the same
   card** (253px vs 288px on `admin`; 152px vs 240px on `apps`). Both pages' worst
   coordinate was 601px, not their floor, and no amount of flex inside the card can fix a
   box narrower than the phone's. This is the class §11.9's 1080 width was added for,
   found at the other end of the list.
2. **The row of inflexible children under `spaceBetween`** (6 edits) — `usp_apps_view:90`,
   `instant_privacy_view:172`, `usp_system_log_view:100`,
   `usp_advanced_settings_view:110`, `usp_timezone_card:71` at 320px, and
   `usp_local_network_view:399`.
   Six instances of one
   idiom — the wave's largest class, and the reason the fix is nearly always the same two
   words. `system_log` shows what it costs at its worst: all 26
   locales on both cards, +20.0px to +85.0px. A `Spacer` takes free space when there is
   some and contributes nothing when there is not. The class splits on what the row can do
   about it: four of the six could drop the trailing child below the label, and two —
   `local_network` and `advanced_settings`, whose trailing child is a 20px chevron — have
   nothing worth reflowing, so the label takes the whole row and wraps.
3. **No narrow layout at all** (3 edits) — `usp_test_console_view:1147`,
   `firmware_update_view:546`,
   `diagnostic_start_view:125`. Two `Expanded(flex: 1)` panes either side of a divider
   give a 320px screen 159px each; the fix is a threshold, not a flex.
4. **A hard-coded box that was never its content's size** (2 edits) — `usp_apps_view:155` (a
   `mainAxisExtent` of 112 against 118px of content, 6px short in every locale on every
   card) and `usp_ipv6_section:170` (a `SizedBox(width: 160)` label against a 253px row,
   5.5px short in every locale at 601px alone). Locale-independent by construction.
5. **A title that cannot be a title at 320px** (1 edit) — `router_assistant_view:409`. `tr`'s
   `titleLarge` asks 345px inside a Material `AppBar`'s `width - 32`, so it needs a 420px
   screen and no font size puts it on one line at 320px while leaving it a title.
6. **A skeleton nothing pumps deliberately** (2 edits) — `firmware_update_card:77`, plus
   hiding the `Update` button beside it while the fetch is in flight, which is what leaves
   the caption room to wrap into. An
   `AsyncNotifier`'s `build` is a `Future` even when the fixture already holds the value,
   so **every cell renders one loading frame before its data frame** and the collector is
   installed for both. The state is real in the app — a router that answers slowly holds
   it for seconds — and nothing else in the gate reaches it. Found by luck, and worth
   knowing about as a capability: the page sweep measures a page's skeleton for free.

Only 2 and 5 are locale defects. **At least seven of the fourteen coordinates break in
`en`** — five of them in *every* locale (`usp_apps_view:155`, `firmware_update_view:546`,
`usp_ipv6_section:170`, `usp_system_log_view:100`, `usp_test_console_view:1147`), plus
`firmware_update_card:77` in all 234 cells, plus `usp_timezone_card:71` at 601px, where
`en`'s one-word `Timezone` heading was granted 75.4px for a 77.5px word. Four provably do
*not* break in `en` — §11.6's find table lists their locales — and three
(`usp_apps_view:90` at 16 of 26, `:159` at `el` and 10 others, `instant_privacy_view:172`
at 14 of 26) recorded a breadth without naming whether `en` was in it, so "at least" is the
honest quantifier rather than a hedge.

**That is the reversal worth carrying forward.** §11.6 measured five of these same pages
without fixtures and wrote "`test_console` is the only site that breaks in `en` — every
other one is invisible without the locale axis". Run with fixtures, half of the finds are
visible in `en`, because a fixture is what puts real strings and real trailing controls
into the row: an empty state has nothing to compete for the width. So a fixture-less sweep
does not merely under-count defects (§11.6's 3-clean-of-8 against 10-of-21) — it
**systematically over-attributes them to the locale axis**, which is the one axis the epic
was built to defend. `test_console` is the clearest single case: it breaks in `en` by
exactly as much as in every other locale, because the five `Notification Type` items are
hard-coded English and `DropdownButtonFormField` sizes itself to the widest of them. That
is the epic's largest single find — 52 cells, +109px — and it is a defect every engineer and
every QA build hits at 320px in English.

#### The final distribution across all 43 swept pages

This replaces §11.2's 33–38ms band, §11.3's `37.7ms × cells` projections and §11.6's
28-page distribution. It is the last measurement the epic produces, and it is on one
basis throughout: `--plain-name`, `--reporter json` per-test durations summed and divided
by cells, **three runs, median committed**, per `page_roster.tsv`'s `# basis-note`.

| | §11.2 (n=2) | §11.6 (n=28) | **§11.12 (n=43)** |
|---|--:|--:|--:|
| Min | 29.2 | 7.6 | **11.0** (`home`) |
| Q1 | — | — | **15.1** |
| **Median** | 37.7 (mean of 2) | 27.4 | **21.5** (`usp_apps_view`) |
| Q3 | — | — | **33.4** |
| Mean | 37.7 | 37.9 | **27.6** |
| Max | 44.8 | 315.4 | **104.7** (`local_network`) |
| Total pump time | 15.7s / 416 cells | 3m23s / 5,200 | **278.0s / 10,062** |

**It is right-skewed, and that is the shape every projection in this document got wrong.**
The mean sits 28% above the median; **28 of 43 pages are below the mean** and 20 are below
20ms/cell; the five most expensive pages (104.7, 63.5, 59.6, 58.6, 54.2) are **28.7% of the
total cost on 11.6% of the pages**. A median-based projection therefore under-reads and a
mean-based one over-reads, and both were tried in this document: #1379 projected 43 pages
at **321.3s** from a 22.4 median and the answer is 278.0s (**13.5% high** — the median it
used carried thirteen unmeasured rows weighed at it); §11.3 projected **5m37s over 8,944
cells** at a 37.7ms mean, and the real 43 pages cost 278.0s over **10,062** cells, which is
**17.5% low on time while counting 12.5% more cells**.

**Cost does not track anything cheap to know in advance.** §11.2's inversion (the page
picked as cheap being 1.5× the page picked as expensive) generalises: at 43 points the only
predictor that holds at all is laid-out widget count, and §11.6 measured *that* varying 12×
per widget. `local_network` at 104.7 is a form page; `home` at 11.0 is a page with a
picture on it; `usp_dashboard` at 63.5 is forty lines of frame around `sliver_dashboard`'s
58.6, which is the one pair in the family where the arithmetic is legible. **Measure the
page.**

#### A page's cost is not additive, and it is not additive in both directions

The distribution above is a sum of **per-page** measurements, each taken with that page's
tests running alone. §11.10's weighting rule adds them up and compares the total to the
floor, and that comparison has been the epic's cost model since #1371. **At 43 pages it
under-reads by 66%.**

| Pages in the file | model (`Σ ms/cell × cells` + guards) | the file measured | model ÷ measured |
|--:|--:|--:|--:|
| 15 (#1371) | 98.6s | **89.66s** | 1.10 |
| 16 (§11.8) | 106.4s | **82s** | 1.30 |
| 22 (§11.11) | 134.8s | **118s** | 1.14 |
| **43 (#1380)** | **336.1s** | **558.25s** (three runs: 533.93 / 558.25 / 615.16) | **0.60** |

The first three rows are the reason §11.10 called the projection "conservative … the right
direction for a ceiling": measured one page at a time and summed, the figures read *high*.
The fourth row is that claim failing, and failing by three times the margin it ever had in
hand. Nothing in the arithmetic changed — 278.0s of cell time plus 58.0s of guards is the
same rule over the same roster — so the gap is in what the rule does not model.

**Where the 222s goes, measured rather than reasoned.** A fourth run of the file with
`--reporter json` (533.93s wall, so the cheap end of the three) attributes it:

| | measured in the assembled file | the model's term for it |
|---|--:|--:|
| the 43 pages' 430 coordinate and cell-count tests | **450.6s** | 278.0s |
| the 18 readability tests in 13 groups | **75.2s** | 58.0s |
| the suite's own `loading …` test | 4.3s | — |
| `setUpAll` + `tearDownAll` | 0.13s | — |
| **sum of per-test durations** | **530.2s** | — |
| the run's clock | **531.2s** | 336.1s |

**Only 1.0s of 531.2 is outside a test.** That kills the first explanation anyone reaches
for — that the roster's basis (per-test durations from the JSON reporter, summed) misses
harness time between tests. There is no harness time between tests worth naming. The cost
is inside the test bodies, and the same tests are simply dearer here than they were alone.

**But not uniformly, and not in one direction.** Per page, in-situ ms/cell against the
committed isolated figure:

| | pages | ratio |
|---|--:|--:|
| **cheaper in company** | **30 of 43** | 0.45 – 0.98, median **0.70** |
| dearer, mildly | 4 | 1.12 – 1.38 |
| **dearer, severely** | **9** | 1.80 – **4.47** |

The median page costs **70%** of its isolated figure in the assembled file — an isolated run
amortises font loading, l10n and first-frame JIT over ten tests instead of 448, so most
pages *look* worse alone. The whole 1.62× on the page term is carried by nine pages:
`firmware_update` **4.47** (19.4 → 86.7 in-situ ms/cell), `local_network` **3.99**
(104.7 → 417.7), `test_console` **3.25**, `sliver_dashboard` **3.04**, `dmz` **2.69**,
`login_local` **2.60**, `usp_dashboard` **2.45**, `pnp_static_ip` **2.18**,
`local_reset_router_password` **1.80**.

**And it is not position in the run.** Pearson correlation between a page's position and
its ratio is **0.29** — the mean ratio is 0.91 over the first half and 1.48 over the second,
which is the whole of what a "later tests are slower" story would predict, and the nine
severe pages are spread from position 12 to position 40. Nor does the isolated figure
predict it: the two worst offenders sit at opposite ends of that column (19.4 and 104.7).
**Why those nine and not the other 34 is unexplained, and #1380 does not explain it.** What
it does is name it, measure it, and stop treating the sum as a prediction.

**Three consequences.**

1. A page's `ms_per_cell` is a reproducible measurement on a stated basis and **not** a
   share of any file's wall clock. It is right for the job it has — a wave can take it
   before the page is onboarded, and it is the same number twice — and wrong for the job it
   was being given.
2. Every projection this document has published is a **floor**, including the ones it called
   conservative. §11.3's 5m37s, #1379's 321.3s and this wave's 336.1s are all less than the
   file costs.
3. A cost-balanced split cannot be computed from the roster column. Bins balanced on
   isolated figures put `firmware_update` in a bin at 19.4 and get 86.7 — so the shard
   arithmetic in the next section is deliberately done on **wall clock and the floor**, and
   the successor ticket owes an in-situ re-measurement before it chooses which page goes
   where.

#### The split decision #1371 deferred: **four suites on the laptop — reversed to one, read the note**

> **AMENDED the same day, and the decision is reversed: one suite stays.** Every arm
> below was run on the 10-core laptop, where `flutter test` gets five test lanes. The
> runner that actually blocks the PR gets **two**, and on two lanes the ratio that chose
> four reads **1.12** instead of 3.84. "The lane count, not the page count" at the end of
> this subsection has the runner's numbers. The arms are left exactly as measured — they
> are not wrong, they are answers about a machine nobody merges on.

#1371 measured splitting as a net loss and #1380 was named as the ticket that would decide
it "once, at the end, with all 45 pages measured and the three arms re-run against the real
thing instead of against a median". All 45 are accounted for, 43 are swept, and the arms
were re-run on 2026-08-27 — an idle 10-core box, warm caches, one commit, the shell's
`/usr/bin/time -p real` for every figure (`flutter test`'s own clock reads 5–8s lower and
is quoted where it matters):

| Measured | page suite held aside | **one file, 43 pages** | ×|
|---|--:|--:|--:|
| the page work by itself | — | 448 tests, **558.25s** — median of 533.93 / 558.25 / 615.16 | — |
| …its user CPU / sys | — | 320.51s / 277.24s | — |
| `--tags layout-gate` | 1,573 in **145.20s** | 2,041 in **583.00s** | **×4.01** |
| …its user CPU / sys | 213.73s / 53.78s | 553.68s / 323.01s | ×2.59 |
| `./run_tests.sh` | 5,566 in **194.95s** | 6,034 in **586.15s** | **×3.01** |
| …its user CPU / sys | 228.91s / 59.67s | 580.48s / 343.30s | ×2.54 |

**Read the two gate rows first: this one file, run by itself, is 95% of the whole PR
gate's wall clock** — 558.25 of 586.15 — and taking it out leaves 194.95s, so it adds
391.2s to a 195s baseline. And 583.00 is only 24.8s more than the file's own 558.25 — so the other 1,573 tests, the whole
test tree's compile included, now run *inside* the page sweep. §11.10's model has arrived
exactly as written and inverted: at fifteen pages the page suite hid inside the floor, and
at 43 the floor hides inside the page suite.

**What splitting costs is CPU, and the CPU is idle.** The suite alone draws
(320.51 + 277.24) / 558.25 = **1.07 cores of ten**. The gate with it in place draws 1.50 —
*lower* than the 1.84 the same gate draws without it, because a long serial tail is a
period with nothing to run beside it. So eight and a half cores watch one chain for nine
and a half minutes. #1371 measured four shards at **+118.9s user / +53.6s sys** (87.69 →
206.59, 17.15 → 70.71), and that cost is **per shard** — a fresh isolate, a JIT warm-up and
`loadAppFonts()` again — not per page, so it is the same ~+120s at 43 pages, where it buys
back ~400s of wall clock instead of losing 14.7s. **The same measurement, taken twice at
different sizes, reverses.** That is why #1371 rolled the split back and why #1380 takes it.

**Four, and not five.** The floor is what a shard may hide inside, so the arithmetic is
wall clock over the floor and nothing finer: 558.25 / 145.20 = **3.84**. Four shards put
~140s of the measured work in each, at the floor, and the gate goes back to being
floor-bound near 150–200s. A fifth would divide work that has stopped costing wall clock
and pay another isolate for the privilege. The section above is why this is not computed
from the model instead: the model reads 336.1s, which would say three, and it is the number
that just failed.

**Balance is achievable and is no longer computable in advance.** Two halves to that.
§11.10's "one page cannot be split, and it is the expensive one" was about
`usp_sliver_dashboard_view` at #1370's 315.4ms/cell — 73.8s, a third of the projection, and
the reason that section could not promise balance at 43 pages. #1380 re-measured it at
**58.6**, and the heaviest page in the final roster is `usp_local_network_view` at 104.7:
**24.5s** modelled, 4.4% of the file. No single page is anywhere near a quarter of the work,
so four bins exist. But that page measures **97.7s in situ**, so which bins they are cannot
be read off the roster — the successor ticket has to balance on figures taken inside a real
shard. `kPageSweepBalanceTolerance` (±25%) and `kReadabilityGuardPages` (each guard's 4.5s
travels with its page) are the two mechanisms that already exist for it; what they need is
an input the roster cannot give them.

**What #1380 does not do is perform the split**, and the reason is not scope-hoarding. It
is a structural change to where every page cell runs; it owes its own measured four-arm A/B
at 43 pages, because the only sharded measurement in this document is at fifteen; and it
moves the suite count, the carrier count and the test counts in four documents that this
wave has just finished correcting. `kPageSweepSuiteCount` therefore still reads **1** —
that constant describes the tree, not the plan, and editing it before the calls move turns
assertion 1 red and moves no cell. The header of `page_sweep_suites.dart` carries the
decision, the arms and the shard count for whoever picks it up.

**The ceiling stays reported, not enforced**, and for a new reason. #1371's three arguments
were that the end state was already readable, that a red would contradict its own evidence,
and that the floor loosens with age. The first two are now spent — the end state was
readable and *wrong by 66%*, and the evidence has changed sign — and the third did not
happen: re-measured at 1,573 tests the floor reads **145.20s**, 4.6s *below* #1371's
149.79s, so it has not risen while the suite grew and the constant keeps the older,
conservative figure rather than being rebased onto a 3% noise band. What replaces them is
simpler: the red would now be correct, and there is still nothing the author of an
unrelated PR could do about it, because the remedy is one restructuring ticket and not a
change to the page they touched.

**One thing the arms measured by accident, and it is worth keeping.** Holding the page
suite aside removes **468** tests from `--tags layout-gate` — its own 448, plus the 20 in
`page_sweep_suites_test.dart`, whose `setUpAll` throws when nothing under `test/page`
sweeps a page — and produces exactly **one** red, which is that register's. Every other
record stays green: `kPageSurfaceCases` still lists 43 pages, the roster still calls them
`swept`, `page.tsv` still holds their 10,062 rows and nothing in the gate diffs it. (Every
number in this paragraph is as of that measurement. #1489 moved three of them, so: the page
suite now declares **498** of its own, the total removed becomes **518**, and the two records
read 48 cases and 11,232 rows. The demonstration is unaffected: it is about which records notice, not how many
rows they hold.) That is
§11.10's membership claim demonstrated end to end rather than argued, and it is the reason
this register was kept when the split it was written for was not.

##### The lane count, not the page count (measured on the runner, same day)

The four-suite arithmetic above divides one number by another: 558.25s of serial page
pumping over a 145.20s floor, 3.84, so four shards of ~140s each. Both are laptop
numbers, and the divisor is the one that moves. `flutter test` takes its concurrency from
`defaultConcurrency = math.max(1, Platform.numberOfProcessors ~/ 2)`
(`test_core-0.6.18/lib/src/runner/configuration/values.dart:14`) — **five lanes on the
10-core box, two on a 4-vCPU hosted runner.**

`🛡️ Layout Gate` in run 33034114305 is the first measurement of this gate on the machine
that blocks the PR. Its test step ran **508s** (02:43:34 → 02:52:02). `flutter test`
switches to the `github` reporter there, which stamps one line per test, so all **2,061**
tests and all **50** suites can be placed on a clock:

| On the runner | |
|---|--:|
| the whole step | **508s** |
| `page_surface_overflow_test.dart`, first to last of its 448 tests | **411s** |
| last test of any *other* suite | **02:51:09** — 455s in |
| the page suite alone, after every other suite is done | **53s** |
| most suites ever observed running at once | **2** |

**The gate is work-bound on the runner, not tail-bound, and that is the finding.** Of the
1,016 lane-seconds the step has to spend (2 × 508), the only idleness anywhere in the log
is those last **53s**, when one lane has finished and the page suite has not. Both lanes
therefore run at ~90%, so **a perfect rebalance of every test in the gate could recover
about 50s of 508**. Four shards cost #1371's measured **+119s user / +54s sys** — per
shard, not per page — which is ~**+87s** once it is spread over two lanes. It cannot pay
for itself out of 50s.

Which is §11.10's inequality with the divisor put back. A serial block costs wall clock
only once it exceeds what runs beside it, and on two lanes the other 48 suites take 455s —
longer than the page suite's 411s. At fifteen pages the sweep hid inside the floor; at 43
pages on five lanes the floor hid inside the sweep; **at 43 pages on two lanes it hides
inside the floor again.** Nothing about the pages changed in between.

So the condition for splitting is not a page count and never was:

    is there an idle lane for a shard to run in?

On the runner there is not, and adding pages does not create one — it lengthens the chain
in the lane that chain already owns. What creates one is a **matrix job**: one runner per
shard, each with its own two lanes. That is the form in which #1371's four shards become
worth building, and it is priced differently — five checkouts, five setups and five
compiles of the whole test tree, roughly 20 minutes of machine time to save roughly three
of wall clock (an estimate, not an arm) — so it waits until the gate is long enough to be
worth five required-check names instead of one.

**What was not measured, and why it does not move the answer.** The 455s is when the
non-page suites *finished*, not what they would cost with both lanes to themselves; some
of it is queueing behind a suite that owns one lane for the whole run. A held-aside arm on
the runner would separate the two. It was not run because the 53s of idleness is measured
directly and is what bounds the gain either way — the floor only affects how tidily the
ratio can be written, and 1.12 is already the wrong side of 1.

`kPageSweepSuiteCount` therefore stays **1**, and now for a measured reason rather than a
sequencing one.

> **AMENDED 2026-12-02: the matrix landed, and the suite count still reads 1.** By run
> 46780086844 the step was **1,324s**, and the page suite reported from **406s to 1,314s**
> while every other suite had finished by ~650s, so one lane sat idle for ~660s. That is the
> idle lane the condition above asks for. `🛡️ Layout Gate` is now four matrix legs running
> `flutter test --total-shards 4`, which slices each suite by test index, so the page file is
> spread across four runners *without being split into four files*. Each leg is given only the
> files that mention `layout-gate`, because `--tags` filters after a suite loads, so the
> undivided job had been compiling all ~700 test files to keep 51. A file that judges the run
> in `tearDownAll` is not sliced. That is the card sweep's dead-exemption check, which skips
> itself on a partial run, so it runs whole on one leg. The register, the roster
> and `kPageSweepSuiteCount` are untouched. The required name is kept by a one-step
> aggregator job, so it is still one required check, not five. The partition argument and the
> measured legs are in `.github/workflows/ci.yml`, at job 3.

#### A queued figure is an upper bound — confirmed, and the mechanism named

#1380 was opened partly to test the rule #1379 proposed: a figure measured on a page whose
fixture does not exist is not a prediction of its swept figure, and where it differs it
reads **high**. Thirteen rows carried one. **Not one came in above its queued figure.**

Two mechanisms, both seen, neither of them noise:

- **An error path is work.** `usp_menu_view` read 40.1 queued and 23.0 swept (−42.6%),
  because #1370 measured it with no overrides, where `lanDataProvider` and
  `uspInstantPrivacyProvider` both land in `AsyncError` — and a throw, a stack capture and
  a log line are charged to all 234 cells. **A fixture-less page is not a cheaper page; it
  is a page doing different and often more work.**
- **A fixture is content.** The one exception to the direction is `pnp_static_ip`, +63%
  (36.5 → 59.6), because wave 2's state expands the DNS rows and five IPv4 fields render
  where #1370's default state rendered three. That is the rule's boundary: an upper bound
  on the *same* content, and a fixture that adds content is not the same content.

And a third source of drift that is neither: **basis**. Seven rows reached the roster in
this wave's first slice still carrying #1370's one-shot wall-clock figures, and re-reading
them on the committed basis moved five by more than #1377's ±7% floor, **every one of them
downward** (`support` −63.2%, `firmware_update` −58.2%, `router_assistant` −32.3%,
`advanced_settings` −19.5%, `unified_diagnostics` −14.6%), while two agreed (`test_console`
+1.5%, `remote_assistance` +0.8%). `support` took **no widget fix at all**, which is what
isolates the cause as the basis rather than the fixes; and the two that agreed are one
cheap page and one expensive one, so it is not simply the sub-20ms band. The operational
rule, already in the roster's `# basis-note`: **re-measure before planning against a
figure, and never compare two figures taken on different bases.**

#### The four exclusion candidates: all four stay in

#1369 inherited four pages argued for exclusion on three different grounds, and #1380's AC
required a written verdict on each. All four are swept. The full arguments are in
`page_roster.tsv`'s `# verdict` block; the shape of the answer is that **unreachability is
the only reason this epic accepts for an exclusion, and none of the four is unreachable**:

- **`usp_sliver_dashboard_view`** — non-routed but constructed at
  `usp_dashboard_view.dart:64`; routed and reachable are different questions. Its *cost*
  objection is also gone: 315.4 was cross-basis, and 58.6 makes it 4.9% of the sweep.
- **`usp_dashboard_view`** — the open question was whether a page probe measures anything
  the chrome and card sweeps do not, and #1380's AC required the answer **on coordinates**.
  It does. **Coverage**: `kPageSweepWidths ∩ kChromeSweepWidths` is 5 widths, so 1080,
  1241, 1441 and 1681 — four of this page's nine, including #1302's 1241px desktop pinch —
  are visited by no chrome cell in any locale. **Tree**: at the five shared widths the
  chrome sweep pumps `ChromeTopBarFamily` / `ChromeHeaderFamily`, the bar and header
  alone, so a shared width is not a shared measurement; `page_chrome_family.dart:289`
  quotes this very page to explain why the header is a *sibling* of the content, which is
  an argument that the content is not in its tree. **Axis**: the card sweep's axis is card
  width at a computed grid realization, not screen width, so its cells are not coordinates
  in this space at all. What the sweep *found* is nothing — the page is at zero across 234
  cells — so this verdict rests on coverage of coordinates, which is the honest way to
  state it.
- **`usp_test_console_view`** — `route_usp_dashboard.dart:201` registers it under
  `if (kDebugMode || GlobalConfig.feature.enableTestConsole)`, so it is absent from a
  default release build and present in **every debug build**, which is how it is reached in
  practice. The AC asked what an exclusion would have cost: the epic's largest find, for
  **4.6% of the sweep's runtime**.
- **`router_assistant_view`** — the AC's question was conditional on the page being
  feature-gated off in shipping configurations, and `route_usp_dashboard.dart:225`
  registers it **unconditionally**. The premise is false, so the `test_console` reasoning
  never has to be reached.

#### What this wave deliberately leaves unmeasured

- **`statistics` is four sections of nine, on tab 0 of three.** The narrowest coverage
  claim in the family, and it is measured rather than estimated: `kPageSweepHeight` is
  1600px, the tab's sliver builds `Traffic Monitor`, `Traffic Comparison`, `Traffic
  Distribution` and `Traffic Trends` and stops, and the count is 4 at all nine widths and
  in `en`/`ru`/`zh` alike because the sliver's extent decides it and not the text. The
  other five sections never build. Raising `kPageSweepHeight` would measure more and would
  multiply **every** page in the family by the same factor; that trade belongs to whoever
  wants the coverage, and #1380 declined to take it silently. `stats_traffic_monitor_legend_test.dart`,
  `stats_wifi_channels_section_test.dart` and `test/util/statistics/stats_section_probe.dart`
  are what cover the rest, and `kStatisticsPageCase` says so.
  **Half of this bullet was wrong, and it is the half that was not measured** (#1489,
  §11.13). "Four sections of nine" is right and still is. "On tab 0 of three" was a limit,
  not a measurement: the reason recorded for it — the other tabs need a tap — was inherited
  from `kWifiSettingsPageCase`, where it did not hold either, and is false here because
  `UspStatisticsView` takes an `initialTab`. Two more cases now sweep tabs 1 and 2 with no
  interaction, and they found 35 red cells; the follow-up then gave `wifi_settings` and
  `port_forwarding` the same parameter and swept their three sibling tabs clean. The sliver
  depth limit survives unchanged and is the only limit this case still carries.
- **One state per page, on all twenty-one.** Same decision `port_forwarding` took on tabs
  (§11.7), the PnP flow took on phases (§11.8) and wave 3 took on branches (§11.11) — and
  now the whole roster carries it. **This is the epic's real remaining coverage gap**, and
  it is a second axis rather than more of this one: 43 pages × 234 cells says nothing about
  `firewall`'s disabled state, `dmz`'s second source type, `local_network`'s DHCP-off
  branch, or `system_log`'s empty list. It is not #1369's, and nothing in this document
  prices it.
- **Dialogs, bottom sheets and ui_kit-internal overflow**, all three out of scope by
  #1380's AC and all three still unmeasured by anything.

### 11.13 Five sibling tabs on three pages, and the limit nobody had measured (#1489, landed 2026-09-09)

**This was the first change to the page sweep's coverage that added no page**, and #1554 §4
is the second — see the `# second-state` block in `page_roster.tsv` for the one it added and
why its mechanism is not a tab. At #1489 the gate held **43 pages declared as 48 cases**,
`page` held **11,232** cells and the committed dataset was **14,847** rows; today those read
**44 pages as 51 cases**, **11,934** and **15,549**. `page_roster.tsv` holds **46** rows,
44 of them swept, and gained none from either second case, because its
key is the page view *file* and `PageRoster._rejectDuplicates` forbids a second row for one
path. Those two counts were one number from #1349 to #1380 and are now two, which is the
change worth carrying forward more than the coverage is.

It landed in two passes and the second one falsified the first's own explanation, so read the
subsections in order: the statistics tabs first, then "the same hole on two more pages" below.

**What was actually wrong.** `kStatisticsPageCase` swept tab 0 of a three-tab page, and its
doc gave a reason: the other two tabs live behind a `TabController`, so reaching them needs a
tap per cell and `pageSurfaceHost` does not model one. That sentence was pasted from
`kWifiSettingsPageCase`, and the first pass took it on trust as true *there* — the follow-up
below shows it was not. It is false of this page.
`UspStatisticsView` takes an `initialTab` (the field at `usp_statistics_view.dart:13`, the
constructor parameter at :15, clamped into the controller at :31) which the app itself
supplies from `?tab=N` (`route_usp_dashboard.dart:139`), so a cell can *construct* the page on
tab 1 or tab 2 and never interact with it. Two cases, `statistics_devices` and
`statistics_system`, do exactly that. **A limit inherited from another case is a measurement
nobody took**, and that is the transferable finding — not anything about tabs. The 234 cells
under the false sentence were honest the whole time; what the sentence hid was the 1,170 that
did not exist.

**What the two new cases found, and why they could land green.** #1489 laid out **eight** of
the page's twenty sections for the first time at any width in any locale — the four the sliver
reaches on tab 1 plus all four of tab 2 — taking the never-built count from **sixteen to
eight**. Those eight turned up four
legend `Row`s overflowing a 288px section — `StatsSignalQualitySection`,
`StatsResourceTrendsSection`, `StatsCpuDistributionSection` and
`StatsDeviceDistributionSection` — **35 red cells** in up to 26 locales. Those were fixed in
`lib/` under **#1488** (three `Row`s became `Wrap`s; the CPU one kept its `Row` and took a
`Flexible` two-line label), guarded by `stats_legend_rows_test.dart`, and #1489 then landed on
a clean tree. Stated in the order it happened: the cases did not *cause* 35 failures, they
*revealed* them, and the reveal is the entire value of the two cases.

**The tab is a premise, not a parameter — and that took a second pass.** The first draft of
these two cases declared the tab and asserted nothing about it, which is the same defect one
level down from the one being fixed: `initialTab` is an `int` behind a `clamp(0, 2)`, so every
wrong value is a *legal* one. A `1` copy-pasted twice, or `initialIndex:` quietly dropped from
`initState`, sweeps one tab three times and still reports 702 green cells. So each case now
requires the first section of the tab it opens — `StatsTrafficMonitorSection`,
`StatsDeviceDistributionSection`, `StatsSystemGaugesSection` — which works because
`TabBarView` builds only the selected page (`app_page_view.dart:671` in `ui_kit_library`,
`NeverScrollableScrollPhysics` at :672), so an unselected tab has no elements to find. All
three also require `StatsLegendDot`: a section renders its "waiting for device data"
placeholder *inside* its own card, so a scene thinned back to `const` defaults would keep the
top bar, the cards and the section types and change nothing — and the legend row is the exact
widget #1488's 35 red cells lived in. Measured both ways: mutating the Devices case to
`initialTab: 0` fails all 26 locales at every width *and* fails
`page_surface_family_test.dart` with `Actual: [0, 0, 2]`. Before the premise it passed.

**Coverage, measured and not projected.** Per tab, at all nine widths and in `en`/`ru`/`zh`
alike, since the sliver's extent decides the count and not the text:

| case | tab | sections built | of |
|---|---|---|---|
| `page.statistics` | 0 Network | 4 | 9 |
| `page.statistics_devices` | 1 Devices | 4 | 7 |
| `page.statistics_system` | 2 System | **4** | **4** |

So `statistics_system` is the family's only page-tab with **no depth limit left**, and the
`kPageSweepHeight` limit §11.12 recorded survives on the other two exactly as written. **Eight
sections are still never built by any cell** — tab 0's last five (`HealthScore`, `ErrorRates`,
`PacketLoss`, `FirewallRules`, `PortMapping`) and tab 1's last three (`WifiSignal`,
`WifiSpeed`, `WifiChannels`). Two tabs halved that count and then stopped, and a third tab
could not have done better: the limit is the sliver's extent, and every tab has one.
`WifiChannels` is the only one of the eight with its own section suite
(`stats_wifi_channels_section_test.dart`); the other seven have nothing below the sweep.

**Cost, and the figures that are inherited rather than measured.** The two statistics cases
really cost **13.2s** of pump time, against the ~21s a projection off tab 0's 45.3ms/cell
predicts — because Devices and System measure **28.2** and **28.0** ms/cell at the same four
sections built. Anchoring on a sibling tab read ~60% high, in the same direction and for the
same kind of reason as §11.11's queued-figure rule. All five tab figures live in
`page_roster.tsv`'s `# tabs` block rather than in a column, and the consequence is written down
there because two registers now inherit rather than measure:
`page_sweep_suites_test.dart`'s "no suite weight is guessed" resolves all eight cases through
the one path and hands every sibling tab its tab 0 figure, so its projection print reads
~10.5s high net. Neither can fail on it — the budget assertion sums roster *rows*, gains none
here, and asserts `greaterThan` a floor, so 1,170 uncounted cells can only make it more true.
**Whether one row per file is still the right key is a real question and #1489 did not answer
it**: the alternative is a per-case register, which is a redesign of that file and needs its own
ticket. Measuring and recording was the choice; redesigning was not.

**What else this changed, and nearly all of it is prose.** Five claims across five files stated the tab
limit as a fact, one of them (`page_surface_family_test.dart`'s wave-4 clause) not listed on
the ticket, and three files conflated *cases* with *pages* — a conflation that was invisible
while cases and pages were the same 43, and is easy to re-introduce because the *other* 45 in
this file is a different quantity: `page_roster.tsv` holds 45 rows because it accounts for
every page view file, swept or not, and 45 was also the case count for one commit before the
follow-up moved it to 48 — the coincidence that made the conflation invisible is gone, which is
the one good thing about a second pass. The
sweep's `expectedCellCount` literal is now written out 48 times, `tool/overflow_baseline.sh`
records its eighth move, and `page.tsv` was re-captured twice, not hand-edited: purely additive
both times, `# cells` 10,062 → 10,530 → **11,232**, five new `# groups`. The non-prose part is
the premise above and the **four** tests that pin it in `page_surface_family_test.dart` — one
per statistics case, plus a rewrite of the parity test, which used to assert an *identical*
`requires` across the three and would therefore have rejected the discriminators that make the
tab checkable, plus one generic oracle over every per-tab page (below). And `dart_test.yaml`'s
carrier count moves 49 → **50** for #1488's `stats_legend_rows_test.dart` — a number no test
asserts, which is why it is in a comment written to be noticed.

#### The same hole on two more pages, and no second axis after all

The paragraphs above say the pasted sentence was true where it was written. **It was not.**
The follow-up went to `kWifiSettingsPageCase` and `kPortForwardingPageCase` to confirm the
limit and found there was nothing behind it: `UspWifiSettingsView` and
`UspPortForwardingDetailView` simply took no tab argument. Adding one is four lines per view —
a `final int initialTab`, a defaulted constructor parameter, `initialIndex:
widget.initialTab.clamp(0, N-1)`, and the route reading `?tab=N` — after which their sibling
tabs are reachable by construction exactly as statistics' are. It is wired through the route
rather than left as a test-only field so that it is a real deep-link capability; `?tab=` on
those two pages now works in the app.

`wifi_settings` needed one line more than the mechanical four, and it is the kind of thing a
per-tab sweep is good at finding: its `initState` also seeds `_previousTabIndex`, which the
dirty guard compares against the tab being *left*. Seeded with a literal `0` while the
controller opened on 1, leaving the Advanced tab would have checked the WiFi tab's dirty
state. It now reads the index back off the controller.

Three cases entered — `wifi_settings_advanced`, `port_range`, `port_triggering` — and swept
**702 cells with zero incidents**. That is worth stating as a result rather than a non-event:
the honest answer to "what would sweeping these tabs cost a blocking gate" is *nothing*, and
it was unobtainable while the cells did not exist. Contrast the statistics tabs in the same
ticket, which cost 35 red cells and a `lib/` fix first.

Two things the three cases changed in kind rather than in count:

- **The premise cannot be shared here.** The statistics tabs render the same section grammar,
  so all three of those cases could carry `StatsLegendDot` plus one discriminating section
  type. `wifi_settings`' two tabs render *unrelated* trees — a list of network cards against a
  single card holding one switch — so there is no shared premise to assert. The enforceable
  rule that covers all three pages is therefore weaker and generic: **each per-tab case must
  require at least one type no sibling case requires.** That is one test over
  `kPageSurfaceCases`, not three hand-written parity tests, and it is what
  `page_surface_family_test.dart` now pins. It is deliberately not a `throw` on an unknown
  tabbed page: a fourth one arriving reads as tab 0 for all its cases, so the distinctness
  assertion is what fails, naming the page.
- **The inheritance error has no direction.** Measured on the roster's own basis:
  `wifi_settings_advanced` **17.6** ms/cell against its row's 29.2, `port_range` **23.3** and
  `port_triggering` **21.2** against 21.6. So a sibling tab can be 40% cheaper than tab 0 or
  8% dearer, and which one depends on how alike the trees are — near-identical for
  `port_forwarding`, unrelated for `wifi_settings`. The ~60% over-read §11.13 recorded for
  statistics is therefore not a bias to correct for; it is the size of a gap that a register
  keyed on the file cannot see at all. Same day, the three parent rows re-read within #1377's
  ±7% floor (45.3 → 47.5, 29.2 → 31.1, 21.6 → 22.1), so no row moved.
