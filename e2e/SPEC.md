# 1.x mock E2E: specification

This is the rule book for the 1.x mock E2E suite in `e2e/`. Every change to the suite is reviewed against it, and the checklist at the end is what a review ticks. How to run, record and extend the suite is in `README.md`; this file says what must hold.

Rules carry an id (`E2E-A3`) so a review can cite one. A rule says MUST or MUST NOT; anything else is guidance.

The plan these rules serve is issue #2121; each flow is one of its sub-issues.

## How this file is used

- **E2E-G1** This file holds the rules; `README.md` and the code hold the facts. Where they disagree on a rule, this file wins and the code is fixed. Where they disagree on a fact (a path, a flag, a count), the code wins and this file is fixed.
- **E2E-G2** A rule changes only through a PR that changes this file and says why, and that also updates the docs vault's copy (`wiki/privacygui/testing/e2e-1x-mock-spec.md`). A review cites the rule it applies by its id.
- **E2E-G3** A rule id is never renumbered or reused. A rule that is dropped keeps its id, marked retired, with the reason.

## Scope

- **E2E-S1** The suite runs against a mock only. No spec talks to a router, a cloud service or the internet.
- **E2E-S2** A spec covers a user flow that spans pages, and the JNAP requests the app sends during it. Visual layout belongs to the golden tests; provider and service logic belongs to the unit tests. A spec MUST NOT exist only to check pixels, copy, or a single provider's logic.
- **E2E-S3** Out of scope, for every sub-issue: anything only a real device can prove. A reboot, a firmware update, a factory reset, adding nodes, a real speed test, and whether the network really changed (a WAN renegotiation, a LAN address that moved). A spec stops at the request the app sends and at what the app shows next, such as the address it redirects to.
- **E2E-S4** The suite MUST NOT change anything under `lib/`. When a flow cannot be driven without an app change, the work stops and the change is discussed first; it then gets an issue of its own.

## Architecture

### One route

- **E2E-A1** Every request the app makes goes through the one route installed by the `appRoutes` fixture: build files from the build directory, `/JNAP/` to the mock, recorded stubs for other GETs. A navigation the spec declared with `appRoutes.expectNavigation()` is logged in `appRoutes.navigations` and aborted, so the page stays where it is: the address is checked without following it (E2E-S3). The fixture is automatic; a spec MUST NOT install a route of its own or bypass this one.
- **E2E-A2** Any request the route does not expect fails the spec at teardown, and the failure names it (`Unexpected request: GET https://…`). A spec MUST NOT silence a violation; it adds the stub, the data or the rule that answers the request, or it reports the request as a finding.
- **E2E-A3** The app is served at `https://router.test` (`APP_ORIGIN`). A reserved name, so a route that fails to catch a request cannot reach a real router.

### The JNAP mock

- **E2E-A4** The mock is stateful. A read answers from the recorded data; a write runs its `Set*` rule, which changes what later reads return.
- **E2E-A5** An action with no data and no rule fails the spec and names the action. The mock MUST NOT answer an unknown action with a made-up `OK`.
- **E2E-A6** A transaction is answered item by item, in order, and stops at the first item that is not `OK`.
- **E2E-A7** Authorization follows the firmware. An action the firmware's JNAP spec marks `[noauth]` (the list `NO_AUTH_ACTIONS` in `harness/jnap-mock.ts`, from the docs vault's JNAP auth surface analysis) answers whatever `X-JNAP-Authorization` says. Every other action needs the admin password, `MOCK_ADMIN_PASSWORD`, and answers `_ErrorUnauthorized` without it. `CheckAdminPassword*` checks the password in its body.
- **E2E-A8** A seeded answer wins over everything the mock would answer by itself: the recorded data, a `Set*` rule and the password check. `reset()` returns to the recorded data.
- **E2E-A9** A request body that is not JSON, and a rule that throws, become violations that name the action. Nothing in a route may leave a request hanging.
- **E2E-A11** An uncaught page error fails the spec and names it, unless `KNOWN_PAGE_ERRORS` in `harness/fixtures.ts` lists it as known noise, with its cause. A failed spec carries the browser console in its report.
- **E2E-A13** No answer carries `sideEffects`. A `Set*` rule answers `{ "result": "OK", "output": {} }`, and a seed MUST NOT add `sideEffects`: the app answers one by waiting for a restart or a reconnect, which only a real device can prove (E2E-S3).

### What counts as a write

- **E2E-A10** A call is a read when its action is a `Get*`, `Is*` or `Check*`. Every other call is a write, except `UpdateFirmwareNow` with `onlyCheck: true`, the firmware check the app sends on every Dashboard load. `harness/requests.ts` is the only place that defines this; `writeCalls()` and the rules use it. The recorder uses its read check and forwards only reads (E2E-D1), so it blocks even this firmware check.

### Load-bearing settings

- **E2E-A12** These settings change only together with this file:
  - `serviceWorkers: 'block'`: a request a service worker answered would never reach the route of E2E-A1.
  - `retries: 0` (E2E-T12).
  - `trace: 'retain-on-failure'` and `screenshot: 'only-on-failure'`: what a failure leaves for E2E-V8.
  - The build's dart-defines in `scripts/build-app.sh`: `force=local` (the app talks to its own origin, as on the router); `cloud_env=prod`, `enable_env_picker=false`, `ca=false`, `enable_remote_assistance=false`, `remote_read_only=false` and `enable_router_ai=false` (the shipping flavour); and `refresh_time=10` (the app polls every 10 seconds instead of 60, so a spec that waits for the next poll waits less).

## Data

### Recording

- **E2E-D1** Data comes from recording a real router with `scripts/record.ts`, read-only: only reads reach the router, plus the router's GETs under `/assets/` and `/cloud/` and GETs to other hosts. Every other request is blocked. A change that widens what reaches the router MUST come with a test that shows what is still blocked.
- **E2E-D2** The recorder serves this build at the router's origin, so the requests recorded are this build's, not the ones of the app in the router's `/www`.
- **E2E-D3** The admin password is given through `E2E_ROUTER_PASSWORD` and is never written to a file. The capture never holds request headers, redacts secret fields of request bodies, is written outside the repo readable only by its owner, and is deleted once the sanitized data is committed.
- **E2E-D4** Focusing a password field in headless Chrome turns on macOS secure input, which blocks the user's input method. Every helper that types into the app MUST release it right after a password: `fillById()` does, by blurring the field and flashing a blank tab.

### Sanitizing

- **E2E-D5** Only sanitized data is committed: `data/jnap.json` and `data/stubs.json`. A raw capture MUST NOT be committed, pushed, or pasted anywhere.
- **E2E-D6** `scripts/sanitize.ts` replaces, consistently (one original, one replacement), serial numbers, SSIDs, passwords and other secrets, account names, device and host names, device IDs, MAC addresses, public IPv4 addresses, and every IPv6 address but `::` and `::1`, each held as a whole value. It MUST finish with no plaintext leak and no MAC address outside the replacement range; `npm run scan` MUST report no match.
- **E2E-D7** The sanitizer only knows the fields its rules name. Before a recording is committed, a person reads every string left in the data. A field the rules miss is fixed in the sanitizer, with a test, not by hand in the data.

### Changing the data

- **E2E-D8** The recorded data changes only by recording. A sub-issue that needs another page extends the flow in `scripts/record.ts` and records the whole flow again, so every replacement stays consistent across actions. A sub-issue may instead answer the page's actions by hand (E2E-D9, E2E-D12).
- **E2E-D9** An action or a scenario the recording does not hold (an action of a page never recorded, an error, an empty list, a device that leaves the poll, PnP-only answers) is a seed in the spec, not an edit of `data/`. Hand-written answers live in the spec that needs them, or in a module next to it.
- **E2E-D10** A spec MUST NOT hard-code a recorded or replacement value. It reads them from `recordedData`, because a new recording may number the replacements differently.
- **E2E-D11** When two branches both changed `data/`, the later one merges the integration branch and records again; the data files are never merged by hand.
- **E2E-D12** A hand-written answer, a seed or a value a `Set*` rule stores, starts from the recorded answer of the same action, or, for an action the recording does not hold, from the JNAP reference (`wiki/lswf/jnap-full.md` in the docs vault). It changes only what the scenario needs and keeps the keys, types and encodings. Its values are ones a real router could return: an example's placeholder, such as a DHCP lease range of 123 to 123, is replaced. An error answer uses a result the firmware returns, taken from a recording, the JNAP spec or a bench record. The spec names where each hand-written answer came from.

## Writing a spec

### Reaching controls

- **E2E-T1** A spec reaches a control only through its `identifier` (constitution Article XI): `byId(page, 'wifi-save-ok')` for a literal identifier, `byId(page, pattern('nav-menu'))` for one the app builds by interpolation, `byId(page, part('internet-ipv4-address', 'octet-0'))` for a part a component builds from the identifier it is given, `{identifier}-{part}` (constitution 11.3). No CSS selector, text, role or position; `.first()` is allowed only on a locator an identifier already pins.
- **E2E-T2** Identifiers are typed from the app's source by `npm run gen:ids`, so a literal one that the app no longer has fails `npm run typecheck`. A pattern is checked only by its prefix; renaming the interpolated part fails at run time. A part is checked only by its component's identifier; renaming the part fails at run time.
- **E2E-T3** A spec that needs an identifier the app does not have stops, as in E2E-S4: adding it is a change to `lib/`.
- **E2E-T4** A spec drives the app with the helpers in `harness/flutter.ts` (`fillById`, `clickById`, `waitForId`), which hold what CanvasKit needs: focus without a click, a retry when the engine drops the first key, a field read back before going on. A spec MUST NOT type with `fill()` or click a text field to focus it.
- **E2E-T5** A step several flows share (logging in, opening a page) is a helper in `harness/app.ts`, used by the specs and by the recorder alike.
- **E2E-T16** A control below the fold is reached through a helper that scrolls the page until its identifier exists. A spec MUST NOT count semantics nodes to measure a list: it asserts the request, the recorded data, or a count the app shows.
- **E2E-T18** A new identifier is seen in the built app before a spec depends on it. The source or a widget test proves only that the code sets it, and the 3.27.2 web engine drops it on a bare text field (constitution Article XI).

### Asserting

- **E2E-T6** A spec asserts the request the app sent, from `mock.calls` or `writeCalls()`: the action, and each value the flow changed.
- **E2E-T7** "Unchanged" is asserted against the recorded values, read from `recordedData`, field by field. A field the app computes from something else is not claimed as unchanged; the evidence comment says which fields are compared.
- **E2E-T8** A count is asserted after the flow has settled, not inside a poll that can pass between two calls: "exactly one write" is checked at the end.
- **E2E-T9** A read-back is asserted where the app shows data it read from the mock, such as the Dashboard fed by the poll, not on the page whose own state already holds the typed value.
- **E2E-T10** A check of what the page shows first waits on an identifier that exists only once the target page is in the target state. Never `page-title`, `page-back`, `page-save`, `page-cancel` or anything shown since load: 1.x shows those on every page. A check that something is absent (a dialog closed, an error gone, no write sent) first waits on such a present identifier.
- **E2E-T11** Every assertion in a flow spec carries a message that says what it checks, so a failure reads without the code.
- **E2E-T14** A spec MUST NOT wait a fixed time. It waits on an identifier, on `mock.calls`, or with `expect.poll`. A fixed wait inside a harness helper carries a comment that says what it waits out.
- **E2E-T15** A spec MUST NOT pass `force: true`, read a state with `getAttribute` where `toHaveAttribute` can wait for it, or use a field's DOM value as evidence. The read-back inside `fillById()` only paces the typing; the evidence is the request (E2E-T6).

### Running

- **E2E-T12** `retries` stays 0. A spec that needs a retry is a red spec.
- **E2E-T13** Each spec stands alone: a fresh browser context, the mock reset, no order between specs.
- **E2E-T17** No committed spec uses `test.only`, `test.skip` or `test.fixme`, and `forbidOnly` is on. A run counts only when its report lists every spec as passed and none as skipped. `test.fail()` is not a skip: it marks a test that proves a failure happens (E2E-A2, A5, A11) and stays.

## Mock rules

- **E2E-R1** A write the app sends needs a rule in `harness/set-rules.ts`, keyed by the action without its version suffix. It changes every version of the read it affects through `store.updateOutputs()`.
- **E2E-R2** A rule refuses what it cannot answer with `store.violation()`, never by answering `OK` to an unknown shape.
- **E2E-R3** Every rule has a test in `tests/harness/jnap-mock.spec.ts`: the write, and what a later read returns.

## Evidence for each sub-issue

- **E2E-V1** The new specs pass five headless runs of `npm test` in a row (identifier types, type check, every spec, retries 0).
- **E2E-V2** Each new assertion fails once against a deliberately wrong app. One change to `lib/` at a time: rebuild with `scripts/build-app.sh`, run the flows, revert with `git checkout`, and write down the change and the assertion that failed. A change that fails a different assertion, or none, is a finding about the spec, not a pass. The scripts that do this live outside the repo, and `lib/` is clean afterwards.
- **E2E-V3** A harness test is written before the code it tests, and is seen failing first.
- **E2E-V4** When the sub-issue recorded data, E2E-D6 and E2E-D7 hold, and the evidence comment says so.
- **E2E-V5** One evidence comment on the sub-issue, starting with `Code: PR #N.`: the recording if any, the specs, the five runs, what a test shows, each negative check (the change and the assertion that failed), and notes on what a check does and does not cover. The PR links to it. When a later fix changes a figure, the comment is updated, and says the runs were repeated.
- **E2E-V6** An acceptance item is ticked only when it fully holds. One that holds in part stays unticked, and the evidence comment says what is missing.
- **E2E-V7** After a fix that changes what a spec or the mock does, the runs of E2E-V1 and the negative checks of the assertions it touches are run again before the evidence is updated.
- **E2E-V8** Evidence cites app code by file and symbol, never by line number. A recording states its source: the app commit the build came from, the date, the router model and firmware. A fix for a failing or flaky spec names the mechanism its trace or log shows, never "it went green".

## Workflow

- **E2E-W1** `peter/2121-mock-e2e` is the integration branch. A sub-issue branches from its latest state as `peter/<issue>-<slug>` and comes back through a PR with `--base peter/2121-mock-e2e`, never a `dev-1.3.x` branch.
- **E2E-W2** Sub-issues 2/9 to 8/9 wait for 1/9 and not for each other. Sub-issue 9/9 moves `e2e/` to a private repo with its history, after the others are merged.
- **E2E-W3** The integration branch's app stays at the commit it was cut from. To test against a newer app, merge the newer `dev-1.3.x` in (never rebase), or point `APP_DIR` at a current checkout.
- **E2E-W4** Before a PR opens, the PR readiness review runs, and before review feedback is answered, it is triaged. Every commit message and every text posted to GitHub is approved before it goes out.

## Known limits

These are decided, not open; a review does not raise them again.

| Limit | Where it is stated |
|---|---|
| An interpolated identifier is checked by its prefix only | E2E-T2; issue #2122 acceptance stays unticked for it |
| A part is checked by its component's identifier only | E2E-T2 |
| The `[noauth]` list is a copy of the firmware's spec; a new firmware may need it updated | E2E-A7 |
| A wrong admin password always gets the first failure's answer; lockout is not modelled | `README.md`; a spec that needs it seeds it (E2E-A8) |
| One answer per action: a read sent with other parameters gets the same answer | `README.md`; a spec seeds another (E2E-D9) |
| An address, or a device or host name, inside a longer value is not replaced; the person who reads the data finds it | E2E-D6, E2E-D7 |
| A failed transaction does not roll back the writes before it | the firmware's behaviour is not known; no spec relies on it |

## Review checklist

Tick each item, or name the rule a change breaks.

**This file**
- [ ] Rules are cited by id; a rule that changed comes with a change to this file (E2E-G1–G3).

**Scope**
- [ ] The specs stay on the mock and inside the sub-issue's scope (E2E-S1–S3).
- [ ] Nothing under `lib/` changed (E2E-S4).

**Architecture**
- [ ] No route of its own, no silenced violation (E2E-A1, A2).
- [ ] New mock behaviour keeps unknown actions failing, follows the firmware's authorization, lets a seed win and carries no `sideEffects` (E2E-A5, A7, A8, A13).
- [ ] "Write" is still defined only in `harness/requests.ts` (E2E-A10).
- [ ] No uncaught page error outside `KNOWN_PAGE_ERRORS` (E2E-A11); the load-bearing settings are unchanged, or changed together with this file (E2E-A12).

**Data**
- [ ] Data changed only by recording the whole flow again (E2E-D8), or not at all.
- [ ] No raw capture in any commit; sanitize and scan pass; the data was read by a person (E2E-D5–D7).
- [ ] Scenarios are seeds in the spec (E2E-D9); no hard-coded recorded or replacement value (E2E-D10).
- [ ] Anything that widens what reaches the router has a test of what stays blocked (E2E-D1).
- [ ] Hand-written answers keep the recorded or reference shape, use values a real router could return, and name their source (E2E-D12).

**Specs**
- [ ] Controls reached only by typed identifier (E2E-T1); no new identifier needed from `lib/` (E2E-T3).
- [ ] Interaction through the shared helpers; shared steps in `harness/app.ts` (E2E-T4, T5).
- [ ] Each changed value asserted in the request; "unchanged" against recorded values; counts at the end; read-back where the app shows read data (E2E-T6–T9).
- [ ] Every assertion in a flow spec has a message (E2E-T11); `retries` is 0 (E2E-T12).
- [ ] Presence and absence checks wait on a target-state identifier (E2E-T10).
- [ ] No fixed wait, no `force: true`, no DOM value as evidence (E2E-T14, T15); below-fold controls through the scrolling helper, no counting of semantics nodes (E2E-T16).
- [ ] No `.only`, `.skip` or `.fixme`; the report shows every spec passed and none skipped (E2E-T17).
- [ ] Every new identifier was seen in the built app (E2E-T18).

**Rules**
- [ ] Every new write has a rule keyed by its base name, with a test (E2E-R1–R3).

**Evidence**
- [ ] Five runs in a row (E2E-V1).
- [ ] One negative check per new assertion, each failing the intended assertion; `lib/` clean afterwards (E2E-V2).
- [ ] The evidence comment starts with `Code: PR #N.` and holds every part of E2E-V5; acceptance ticked only where it fully holds (E2E-V6).
- [ ] Code cited by file and symbol; the recording's source stated; a fix for a flaky spec names its mechanism (E2E-V8).

**Workflow**
- [ ] Branched from and PR'd into `peter/2121-mock-e2e` (E2E-W1).
