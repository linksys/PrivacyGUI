# 1.x mock E2E

Playwright specs that drive the PrivacyGUI 1.x release web build against a stateful JNAP mock. No spec talks to a router or to the internet: every request the app makes goes through one `page.route`, and anything the mock does not expect fails the spec.

The rules every change to the suite follows, and the checklist a review ticks, are in `SPEC.md`.

## Requirements

- Node 24 and Google Chrome. Playwright runs the system Chrome (`channel: 'chrome'`), so its own browsers are never downloaded.
- `fvm`, with the Flutter version the app pins, to build the app.

```bash
cd e2e
npm ci
npm run build:app        # fvm flutter build web --release into ../build/web
```

`APP_DIR` points the build script, the identifier generator and the specs at another app checkout; it defaults to the directory above `e2e/`. The build polls every 10 seconds instead of 60 (`E2E_REFRESH_TIME` changes it), so a spec that waits for the next poll waits less.

## Run the specs

```bash
npm test                 # generates the identifier types, type-checks, runs every spec
npx playwright test --project=harness   # the harness's own tests, mostly without a browser
npx playwright test --project=flows     # the app flows against the mock
```

`retries` is 0: a spec that needs a retry is a red spec. `forbidOnly` is on, so a committed `test.only` fails the whole run.

A spec fails when the app goes outside the mock, and the failure names what it asked for:

- `Unexpected request: GET https://…`: the app made a request that is neither a build file, `/JNAP/`, nor a recorded stub.
- `JNAP mock has no data or rule for http://linksys.com/jnap/…`: the app sent an action the recording does not hold and no `Set*` rule answers.
- `The page threw: …`: the app raised an uncaught error. Known noise goes in `KNOWN_PAGE_ERRORS` (`harness/fixtures.ts`) with its cause; there is none today.

A failed spec carries the browser console as an attachment of its report, next to its trace and screenshot.

## How it fits together

| Path | What it is |
|---|---|
| `harness/app-routes.ts` | The one `page.route`: build files, `/JNAP/` to the mock, recorded stubs, and a violation for anything else |
| `harness/jnap-mock.ts` | The stateful mock: single actions, `core/Transaction`, the request log (`mock.calls`), `seed` / `reset`, admin password check |
| `harness/set-rules.ts` | What each write does to the store, so a later read sees it |
| `harness/fixtures.ts`, `harness/app-test.ts` | The `mock` and `appRoutes` fixtures; `app-test.ts` loads the recorded data |
| `harness/flutter.ts`, `harness/app.ts` | Driving CanvasKit through the semantics tree, logging in, reading the write calls |
| `harness/requests.ts` | What a request is: `/JNAP/`, a build file, a read or a write action |
| `harness/identifiers.generated.ts` | Generated, not committed: every `identifier:` literal in the app's `lib/` and `plugins/widgets/lib/` as a type |
| `data/jnap.json`, `data/stubs.json` | The sanitized recording: one answer per action, keyed by its full versioned name, so a read sent with other parameters gets the same answer. A spec that needs another answer seeds it |
| `scripts/` | Build, identifier generator, recorder, sanitizer, scan |

A spec reaches a control only through its `identifier` (constitution Article XI) with `byId(page, 'wifi-save-ok')`. The id is typed, so an identifier the app no longer has fails `npm run typecheck`.

An identifier built with interpolation and a literal prefix, such as `'nav-${type.identifierKey}'`, is typed as the pattern `` `nav-${string}` `` and is written `pattern('nav-menu')`. The type check then covers only the prefix: renaming `NaviType.menu` in the app still type-checks, and the spec fails at run time instead. An identifier written without `pattern()` must be one of the literals.

A part a widget-library component builds from its own identifier with `partIdentifier()`, such as each octet of an `AppIPFormField`, is typed at every call that gives the component its identifier: `AppIPFormField(identifier: 'local-network-ip-address')` yields the pattern `` `local-network-ip-address-octet-${string}` ``, written `pattern('local-network-ip-address-octet-3')`. A component that builds a part another way, or a call that passes its identifier through a variable, gets no part type.

A control below the fold is reached with `scrollToId()`, which turns the mouse wheel until nothing covers the identifier's centre, the page's bottom bar included. A control whose semantics node sits inside a disabled one refuses a click, as the edit button of a DHCP reservation does inside its card's disabled checkbox; `pressById()` focuses it and presses Enter, as a keyboard user does.

The spec logs in with `MOCK_ADMIN_PASSWORD` from `harness/fixtures.ts`. The mock checks it the way the firmware does: an action the firmware's JNAP spec marks `[noauth]` (`GetDeviceInfo`, `IsAdminPasswordDefault`, `GetDeviceMode`, the PnP setup actions…; the list is in `harness/jnap-mock.ts`, taken from the docs vault's JNAP auth surface analysis) answers whatever `X-JNAP-Authorization` says; any other action without the password answers `_ErrorUnauthorized`. `CheckAdminPassword` checks the password in its body and answers `ErrorInvalidAdminPassword` to a wrong one, always as the first failure (`attemptsRemaining` 4, `delayTimeRemaining` 5). A seeded answer wins over that check and over a `Set*` rule, so a spec seeds a lockout or a refused write. It still goes through the authorization check first, and it skips the rule, so nothing the rule would store changes.

## Re-record

The recorder serves this build at the router's origin, so the app under test is this build, not the one in the router's `/www`. It passes `/JNAP/` reads to the router and records them, and passes the router's GETs under `/assets/` and `/cloud/` and every GET to another host through, recording them as stubs. Every JNAP action that is not a `Get*`, `Is*` or `Check*`, a transaction holding one, any other request to the router, and every non-GET request is blocked and never reaches the router, so recording changes nothing on the device.

```bash
E2E_ROUTER_PASSWORD='…' npm run record          # E2E_ROUTER_URL defaults to https://192.168.1.1
E2E_ROUTER_PASSWORD='…' npm run sanitize -- "$TMPDIR/privacygui-e2e-capture/capture-….jsonl"
npm run scan
```

- The router must be set up (not in PnP). The flow is login, the Dashboard, then Incredible Wi-Fi; extend `scripts/record.ts` when a spec needs another page.
- The capture is written outside the repo, readable only by you. It never holds request headers, and a password sent in a request body, such as the admin password `CheckAdminPassword` carries, is redacted. It does hold the router's real answers, SSIDs and Wi-Fi passwords included, so delete it once the sanitized data is committed.
- `sanitize` replaces serial numbers, SSIDs, passwords, tokens and keys, PINs and sessions, account names (a PPPoE username or service name, an e-mail address), device and host names, device IDs, MAC addresses (also URL-encoded, in stub URLs), public IPv4 addresses, and every IPv6 address but `::` and `::1`, each held as a whole value. An address inside a longer value, such as a URL or a list, is not replaced. One original value always becomes the same replacement, so records that refer to each other still agree.
- A serial number, SSID, secret or account name is also replaced wherever it appears inside another value. A device or host name is replaced only where its key says it is one, so a device named `Android` does not rewrite an `operatingSystem` of `Android`.
- It then scans the written values for every original: a secret anywhere inside a value, a name as a whole value. A match fails it. A device or host name inside a longer value, such as `<host>.local`, is neither replaced nor reported.
- `scan` repeats the check later from `.local/sensitive.sha256`, the SHA-256 of each original value (not committed). It compares whole values and the MAC and IPv4 addresses inside them, so unlike the plaintext scan it cannot see an original inside a longer string.
- Both scans also fail on any MAC address outside the replacement range `02:E2:E0:…`, which does not depend on the rules having found it.
- Both scans check only the values the sanitizer found. Read the sanitized data before committing it: the rules only catch the fields they know, and an address or a name inside a longer value is left for you to find.

Focusing a password field in headless Chrome turns on macOS secure input, which blocks third-party input methods. `fillById()` blurs a password field and flashes a blank tab right after typing, so it is held for about a second.

## Add a `Set*` rule

A write the app sends needs a rule, or the spec fails naming the action. Add it to `harness/set-rules.ts`, keyed by the action without its version suffix, as `router/SetLANSettings` is:

```ts
const LAN_SETTINGS_INPUTS = ['ipAddress', 'networkPrefixLength', 'hostName', 'isDHCPEnabled', 'dhcpSettings'] as const;

const setLanSettings: SetRule = (store, request) => {
  const lan = request as LanSettingsRequest;
  const missing = LAN_SETTINGS_INPUTS.filter((input) => lan[input] === undefined);
  if (missing.length > 0) {
    store.violation(`JNAP mock has no rule for http://linksys.com/jnap/router/SetLANSettings without ${missing.join(', ')}`);
    return;
  }
  store.updateOutputs('router/GetLANSettings', (output) => {
    for (const input of LAN_SETTINGS_INPUTS) output[input] = structuredClone(lan[input]);
  });
};

export const defaultSetRules = {
  // …
  'router/SetLANSettings': setLanSettings,
};
```

It refuses a request without one of the inputs the JNAP reference marks required. It replaces the DHCP settings whole, because a DNS or WINS server the request leaves out is one the router no longer has (`DHCPSettings` in the JNAP reference: the primary DNS server "if any"), and it keeps what only `GetLANSettings` returns, such as the allowed prefix lengths.

`store.updateOutputs(baseName, update)` changes the recorded output of every version of that read, so the next poll returns the new value. `store.violation(message)` fails the spec for a write the rule refuses, as `UpdateFirmwareNow` does without `onlyCheck`. A rule answers `{ "result": "OK", "output": {} }`. Test a new rule in `tests/harness/jnap-mock.spec.ts`.
