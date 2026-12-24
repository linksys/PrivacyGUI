# 1.x mock E2E

Playwright tests that drive the PrivacyGUI 1.x release web build against a stateful JNAP mock router. No test talks to a router or to the internet: every request the app makes goes through one `page.route`, and anything the mock does not expect fails the test.

`SPEC.md` holds the principles every change follows. This file holds how to run and extend the suite, and the facts behind those principles; where the two disagree on a fact, this file and the code win.

## Requirements

- Node 24 and Google Chrome. Playwright runs the system Chrome (`channel: 'chrome'`), so its own browsers are never downloaded.
- `fvm`, with the Flutter version the app pins, to build the app.

```bash
cd e2e
npm ci
npm run build:app        # fvm flutter build web --release into ../build/web
```

`APP_DIR` points the build script, the identifier generator and the tests at another app checkout; it defaults to the directory above `e2e/`.

## Run the tests

```bash
npm test                 # generates the identifier types, type-checks, runs every test
npx playwright test --project=harness   # the harness's own tests, mostly without a browser
npx playwright test --project=pages     # one smoke test per page, against the base
npx playwright test --project=flows     # the app flows against the mock
```

`retries` is 0: a test that needs a retry is a failing test. `forbidOnly` is on, so a committed `test.only` fails the whole run; a committed `test.skip` or `test.fixme` is not allowed either.

A test fails when the app goes outside the mock, and the failure names what it asked for:

- `Unexpected request: GET https://…`: the app made a request that is neither a build file, `/JNAP/`, a recorded stub, nor a navigation the test expects.
- `JNAP mock has no data or rule for http://linksys.com/jnap/…`: the app sent an action the base does not hold and no `Set*` rule answers.
- `The page threw: …`: the app raised an uncaught error. Known noise goes in `KNOWN_PAGE_ERRORS` (`harness/fixtures.ts`) with its cause; there is none today.

A failed test carries the browser console as an attachment of its report, next to its trace and screenshot.

A test waits for a state, never for a fixed time: an identifier with `waitForId()`, the request log with `expect.poll()`, or a text on the page. A fixed wait inside a harness helper carries a comment that says what it waits out.

## The build and the run settings

`scripts/build-app.sh` builds the shipping flavour: `force=local` (the app talks to its own origin, as it does on the router), `cloud_env=prod`, `enable_env_picker=false`, `ca=false`, `enable_remote_assistance=false`, `remote_read_only=false` and `enable_router_ai=false`. The one difference is `refresh_time=10` (`E2E_REFRESH_TIME` changes it). The app derives three timings from it, from `BuildConfig.refreshTimeInterval`:

| | Shipping (`60`) | E2E build (`10`) |
|---|---|---|
| Polling interval | 60 s | 10 s |
| Read cache lifetime (`LinksysCacheManager`) | 50 s | 0 s: every read reaches the mock |
| Client signal refresh cooldown (`clientSignalRefreshCooldownInSec`) | 55 s | 5 s |

A UI problem that comes from the read cache is therefore out of the suite's reach.

`playwright.config.ts` holds the settings the suite depends on: `serviceWorkers: 'block'`, since a request a service worker answered would never reach the route; `retries: 0`; and `trace: 'retain-on-failure'` with `screenshot: 'only-on-failure'`, which a failure leaves so that its cause can be found.

The app is served at `https://router.test` (`APP_ORIGIN` in `harness/fixtures.ts`), a reserved name.

## How it fits together

| Path | What it is |
|---|---|
| `harness/app-routes.ts` | The one `page.route`: build files, `/JNAP/` to the mock, recorded stubs, expected navigations, and a violation for anything else |
| `harness/jnap-mock.ts` | The stateful mock: single actions, `core/Transaction`, the request log (`mock.calls`), `seed` / `reset`, admin password check |
| `harness/set-rules.ts` | What each write does to the store, so a later read sees it |
| `harness/base/` | The base: the recording, the hand-written answers and the corrections, each answer with its source (`suiteBase`) |
| `harness/scenarios.ts` | The named starting states a test can boot the router in |
| `tests/pages/` | One smoke test per page: it opens the page, checks that it shows the base, and makes the app send each write the page's flows send |
| `harness/fixtures.ts`, `harness/app-test.ts` | The `mock` and `appRoutes` fixtures; `app-test.ts` hands the base to the mock |
| `harness/flutter.ts`, `harness/app.ts` | Driving CanvasKit through the semantics tree; the steps several flows share, such as logging in and opening a page; reading the write calls |
| `harness/requests.ts` | What a request is: `/JNAP/`, a build file, a read or a write action |
| `harness/identifiers.generated.ts` | Generated, not committed: every `identifier:` literal in the app's `lib/` and `plugins/widgets/lib/` as a type |
| `data/jnap.json`, `data/stubs.json` | The sanitized recording of an M63TS-EU on FW 1.2.5.26111117: one answer for each of 34 actions, keyed by its full versioned name, so a read sent with other parameters gets the same answer. The base starts from it, and it is never edited |
| `scripts/` | Build, identifier generator, recorder, sanitizer, scan |

## The base

`harness/base/` composes the one set of answers the mock starts from. It starts from the recording in `data/jnap.json`. An action the recording lacks is a hand-written answer, kept in a file per JNAP service under `harness/base/` (`router.ts`, `ddns.ts`, `firewall.ts`, `setup.ts`), and collected in `harness/base/answers.ts` (`handWritten`). A recorded answer that is wrong is replaced by a correction there (`corrections`), and `data/jnap.json` itself is never edited.

A hand-written answer or a correction is a `SourcedAnswer`: its `source` names where it comes from, such as the JNAP reference, the 1.x code or a bench record, and the type check refuses one without it. Building the base fails, naming the action, on an answer with an empty source, on a hand-written answer for a recorded action, and on a correction of an action the recording does not hold. `suiteBase.sources` names the source of every answer; a recorded one's is `recording`.

`baseOutput()` and `baseAnswer()` in `harness/app-test.ts` read an answer of the base by the action's name without its version, so a test compares with the base rather than with a value it writes down itself.

## Scenarios

A scenario is a named starting state of the router, kept in `harness/scenarios.ts`: a few changes to the base, and possibly another admin password, each scenario with its source. A test names its scenarios before the app boots, with `test.use({ scenarios: ['pnp', 'autoMasterDone'] })`. They apply in order, so a later one wins where two change the same answer. The write rules work on a scenario as on the base, and `reset()` returns to it. A scenario that changes an answer the data does not hold fails, naming both.

| Scenario | What it changes |
|---|---|
| `pnp` | The three values that send boot to PnP: auto configuration not acknowledged, and an admin password that is the default and was not set by the user |
| `factoryReset` | `pnp`, with device mode `Unconfigured` and the factory default admin password `admin` |
| `autoMasterDone` | Auto Master complete, device mode `Master`, and the admin password set to the Wi-Fi password of the primary radio |
| `noWanConnection` | No WAN connection: `NoWANConnection`, and a WAN status still connecting, without `wanConnection` |
| `guestWifiOn` | The guest network on |
| `customDnsAndWins` | Three DNS servers and a WINS server on the LAN |

A test of a scenario that changes the admin password logs in with that password.

## Driving the app

A test reaches a control only through its `identifier` (constitution Article XI) with `byId(page, 'wifi-save-ok')`. The id is typed, so an identifier the app no longer has fails `npm run typecheck`.

An identifier built with interpolation and a literal prefix, such as `'nav-${type.identifierKey}'`, is typed as the pattern `` `nav-${string}` `` and is written `pattern('nav-menu')`. The type check then covers only the prefix: renaming `NaviType.menu` in the app still type-checks, and the test fails at run time instead. An identifier written without `pattern()` must be one of the literals.

A component that builds parts names each one from the identifier it is given (constitution 11.3): the four octets of `AppIPFormField` are `{identifier}-octet-0` to `-octet-3`, and the items of `AppDropdownButton` are `{identifier}-item-{key}`. These are written `part('internet-ipv4-address', 'octet-0')`. The type check covers the component's literal identifier; a part the component no longer builds fails at run time. `identifierSlug()`, `wifiBandIdentifierKey()`, `macIdentifierKey()` and `dhcpReservationIdentifierKey()` in `harness/selectors.ts` key a text, a Wi-Fi band, a device's MAC address and a reservation's MAC address the way the app builds an identifier from them, as in `` pattern(`device-list-item-${macIdentifierKey(mac)}`) ``.

`fillById`, `clickById` and `waitForId` in `harness/flutter.ts` hold what CanvasKit needs: a field focused without a click, a retry when the engine drops the first key, and a field read back before going on. The value of a text field does not always reach the semantics tree, though the field shows it, so a test checks a value where the app shows it as text, such as the Dashboard after PnP. `fillById()` empties a field before it types, so a field that refills itself when emptied, such as the DHCP lease time with its minimum, cannot be filled with it. A control below the fold is reached with `scrollToId()`, which turns the mouse wheel until nothing covers the identifier's centre, the page's bottom bar included. A control whose semantics node sits inside a disabled one refuses a click, as the edit button of a DHCP reservation does inside its card's disabled checkbox; `pressById()` focuses it and presses Enter, as a keyboard user does.

`harness/app.ts` holds the steps several flows share: `openAndLogIn()` and `openApp()`; the page openers `openWifiSettings()`, `openInternetSettings()`, `openLocalNetworkSettings()`, `openAppsAndGaming()`, `openInstantDevices()` and `openInstantSafety()`; `chooseInternetConnectionType()` and `saveInternetSettings()`; `openDhcpReservations()` and `fillDhcpReservation()`; the Wi-Fi edits and `readWifiSave()`; the PnP steps; and the readers of the requests the app sent, `writeCalls()`, `findAction()`, `requestOf()` and `baseNames()`.

A test that expects the app to leave for another address declares it first, with `appRoutes.expectNavigation('https://…')`. The route logs that navigation in `appRoutes.navigations` and aborts it, so the page stays where it is and the test checks the address without following it. A navigation the test did not declare is an unexpected request.

Focusing a password field in headless Chrome turns on macOS secure input, which blocks third-party input methods. `fillById()` blurs a password field and flashes a blank tab right after typing, so it is held for about a second. A new helper that types a password does the same.

## How the mock answers an action

`harness/jnap-mock.ts` answers in this order, and the first step that applies decides:

1. The call is logged in `mock.calls`. A `core/Transaction` is answered item by item, in order, and stops at the first item that is not `OK`.
2. An action with no data, no rule and no password check is a violation, answered `_ErrorUnknownAction`.
3. An action outside `NO_AUTH_ACTIONS`, sent without the admin password, answers `_ErrorUnauthorized`.
4. A seeded action answers its seed.
5. `CheckAdminPassword*` checks the password in its body, and answers a wrong one with `ErrorInvalidAdminPassword`, `attemptsRemaining` 4 and `delayTimeRemaining` 5.
6. A write runs its rule and answers `OK`, with the output the rule returns, or `{}`, and the `sideEffects` named for its action.
7. A read answers the base, as the rules have changed it.

`reset()` returns to the base.

A write answers the `sideEffects` that `defaultSideEffects` in `harness/set-rules.ts` names for its action. Each entry is a `SideEffectRule` whose `source` names the bench record that shows the real router answering it; a write with no record answers none. A transaction answers the side effects of its items once each, at its top, as the app reads them, and a write its rule refuses answers none. Today a Wi-Fi save, `SetRadioSettings` with `SetGuestRadioSettings`, answers `WirelessInterruption`, and `SetLANSettings` answers `WiredInterruption` and `WirelessInterruption`, after `DHCPRestart` when it changes the DHCP reservations.

After a `SetLANSettings` that changes the LAN IP, the router has moved: the mock answers nothing at the old address. The route aborts each later JNAP request as a refused connection, which is no violation, so the app meets what it meets on a real router, and `reset()` brings the router back.

After a write that answers `sideEffects`, the app stops polling, waits 20 seconds, then checks that the router is back, by `GetDeviceInfo` with the serial number it knows and `GetWANStatus`, before it polls again and shows the save's result (`side_effect_provider.dart`). A test that makes such a save waits that long; `expectTextOnPage()` takes a longer timeout for it.

The test logs in with `MOCK_ADMIN_PASSWORD` from `harness/fixtures.ts`. An action the firmware's JNAP reference marks `[noauth]` (`GetDeviceInfo`, `IsAdminPasswordDefault`, `GetDeviceMode`, the PnP setup actions…; the list `NO_AUTH_ACTIONS` is taken from the docs vault's JNAP auth surface analysis) answers whatever `X-JNAP-Authorization` says. A seeded answer wins over the password check and over a `Set*` rule, so a test seeds a lockout or a refused write; it still goes through the authorization check first, and it skips the rule, so nothing the rule would store changes.

A `SetAdminPassword` write changes the password the mock accepts, as the firmware does. A test starts the mock on another password with `mock.setAdminPassword()`, such as a factory reset router's default; `reset()` returns to `MOCK_ADMIN_PASSWORD`.

A call is a read when its action is a `Get*`, `Is*` or `Check*`. Every other call is a write, except `UpdateFirmwareNow` with `onlyCheck: true`, the firmware check the app sends on every Dashboard load. `harness/requests.ts` is the only place that defines this; `writeCalls()` and the rules use it.

### Known limits

- One answer per action: a read sent with other parameters gets the same answer. A test that needs another seeds it.
- A wrong admin password always gets the first failure's answer; lockout is not modelled.
- A transaction stops at its first item that is not `OK`. This is an assumption: neither the JNAP reference nor a bench record shows how the firmware answers a failed transaction.
- A failed transaction does not roll back the writes before it; no test relies on that.
- `NO_AUTH_ACTIONS` is a copy of the firmware's JNAP reference; a new firmware may need it updated.
- Nothing answers at the new address of a router that moved; the app reaches it only through a navigation, which a test declares and does not follow.
- On the bench, the PnP save of a router back from a factory reset answered `WiredInterruption` as well as `WirelessInterruption`, for the transaction as a whole. Which of its writes brought `WiredInterruption` is not known, so the mock answers only the `WirelessInterruption` of its guest network save; the app takes the same path for both.
- After a write that answers `sideEffects`, the router is back at once: the interruption has no length, and a router that never comes back is not modelled.
- A DDNS save leaves `GetDDNSStatus2` as it was: a real router reports a status once it reaches the provider, which only a real device can show.

## Add a `Set*` rule

A write the app sends needs a rule, or the test fails naming the action. Add it to `harness/set-rules.ts`, keyed by the action without its version suffix:

```ts
const setLanSettings: SetRule = (store, request) => {
  store.updateOutputs('router/GetLANSettings', (output) => {
    Object.assign(output, request as Record<string, unknown>);
  });
};

export const defaultSetRules = {
  // …
  'router/SetLANSettings': setLanSettings,
};
```

`store.updateOutputs(baseName, update)` changes the output of every version of that read in the base, so the next poll returns the new value. `store.readOutput(baseName)` reads the current output of a read, and `store.setAdminPassword(password)` changes the password the mock accepts from then on. `store.violation(message)` fails the test for a write the rule refuses, as `UpdateFirmwareNow` does without `onlyCheck`. A rule that changes a read the base does not hold is a violation that names both, so a write that no page reads, such as `ui/SetRemoteSetting`, only checks its request. `RefreshNodesWirelessNetworkConnections` is answered and changes nothing: a real router measures again, and only a later read shows the measurement.

A rule answers `OK` with the output it returns, or `{}`. `SetWANSettings` returns the `redirection` of a switch to Bridge: the router's host name from `GetLANSettings`, in the `local` domain, as `linksys/JNAP`'s `router.lua` answers it (copied in the docs vault under `raw/1982-wins-2026-12-03`).

Add a harness test for a new rule in `tests/harness/`: against the base (`base-rules.test.ts`) for the write and the read that returns the new value, and on small data of its own (`jnap-mock.test.ts`) for the requests it refuses.

Some rules keep part of what they replace:

- The three rule lists of Apps & Gaming replace `rules` and keep `maxDescriptionLength` and `maxRules`, which only a read reports.
- `SetDDNSSettings` keeps the settings of the provider it is sent, and drops those of the others.

- `SetWANSettings` replaces `wanTaggingSettings` whole but keeps `vlanLowerLimit` and `vlanUpperLimit`. A write sends `SinglePortVLANTaggingSettings`, which has no limits; only a read reports them, as `SinglePortVLANTaggingSettings2`.
- `SetLANSettings` refuses a request without one of the inputs the JNAP reference marks required. It replaces the DHCP settings whole, because a DNS or WINS server the request leaves out is one the router no longer has (`DHCPSettings` in the JNAP reference: the primary DNS server "if any"), and it keeps what only `GetLANSettings` returns, such as the allowed prefix lengths.

## Recording (frozen)

The recorder and the sanitizer are frozen: they are not run or changed. This section records how `data/` was made, and what holds if recording ever resumes.

The recorder serves this build at the router's origin, so the app under test is this build, not the one in the router's `/www`. It passes `/JNAP/` reads to the router and records them, and passes the router's GETs under `/assets/` and `/cloud/` and every GET to another host through, recording them as stubs. Every JNAP action that is not a `Get*`, `Is*` or `Check*`, a transaction holding one, any other request to the router, and every non-GET request is blocked and never reaches the router, so recording changes nothing on the device.

```bash
E2E_ROUTER_PASSWORD='…' npm run record          # E2E_ROUTER_URL defaults to https://192.168.1.1
E2E_ROUTER_PASSWORD='…' npm run sanitize -- "$TMPDIR/privacygui-e2e-capture/capture-….jsonl"
npm run scan
```

- The router must be set up (not in PnP). The flow is login, the Dashboard, then Incredible Wi-Fi.
- The admin password is given through `E2E_ROUTER_PASSWORD` and is never written to a file.
- The capture is written outside the repo, readable only by you. It never holds request headers, and a password sent in a request body, such as the admin password `CheckAdminPassword` carries, is redacted. It does hold the router's real answers, SSIDs and Wi-Fi passwords included, so delete it once the sanitized data is committed. A raw capture is never committed, pushed or pasted anywhere.
- `sanitize` replaces serial numbers, SSIDs, passwords, tokens and keys, PINs and sessions, account names (a PPPoE username or service name, an e-mail address), device and host names, device IDs, MAC addresses (also URL-encoded, in stub URLs), public IPv4 addresses, and every IPv6 address but `::` and `::1`, each held as a whole value. An address inside a longer value, such as a URL or a list, is not replaced. One original value always becomes the same replacement, so records that refer to each other still agree.
- A serial number, SSID, secret or account name is also replaced wherever it appears inside another value. A device or host name is replaced only where its key says it is one, so a device named `Android` does not rewrite an `operatingSystem` of `Android`.
- It then scans the written values for every original: a secret anywhere inside a value, a name as a whole value. A match fails it. A device or host name inside a longer value, such as `<host>.local`, is neither replaced nor reported.
- `scan` repeats the check later from `.local/sensitive.sha256`, the SHA-256 of each original value (not committed). It compares whole values and the MAC and IPv4 addresses inside them, so unlike the plaintext scan it cannot see an original inside a longer string.
- Both scans also fail on any MAC address outside the replacement range `02:E2:E0:…`, which does not depend on the rules having found it.
- Both scans check only the values the sanitizer found. Read the sanitized data before committing it: the rules only catch the fields they know, and an address or a name inside a longer value is left for you to find.

## Working on the suite

- `peter/2121-mock-e2e` is the integration branch. A sub-issue branches from its latest state as `peter/<issue>-<slug>` and comes back through a PR against it, never against a `dev-1.3.x` branch.
- The integration branch's app stays at the commit it was cut from. To test against a newer app, merge the newer `dev-1.3.x` in (never rebase), or point `APP_DIR` at a current checkout.
