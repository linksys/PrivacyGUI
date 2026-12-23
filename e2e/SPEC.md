# 1.x mock E2E specification

This file states what the 1.x mock E2E suite in `e2e/` guarantees, and what every test in it must do. How to run and extend the suite, and the facts behind these principles, are in `README.md` and in the code.

## 1. Purpose and scope

- The suite catches app-side regressions in the main 1.x user flows before a release. A red run means the app is broken, not that the suite is noisy. Playwright drives the release web build against a mock router that answers as the JNAP reference says.
- It is a black-box suite: a test knows the app only through what a user sees and the requests the app sends. It reads no app state and calls no app code.
- It covers user flows: open a page, use it, save, see the result, on one page or across pages. A test must not exist only to check visual layout, which the golden tests own, or the logic of one provider or service, which the unit tests own.
- It does not test what only a real device can prove: a reboot, a firmware update, a factory reset, adding nodes, a real speed test, or whether the network really changed (a WAN that renegotiates, a LAN that moved to another address). A test stops at the request the app sends and at what the app shows next, such as the address it goes to. What the user sees in reaction is tested: when the router answers that a write interrupts the connection, how the save ends and whether the screens keep updating; when the router moves to another address, what the app shows.
- It runs on desktop Chrome, logged in locally on the router. Phone layouts, other browsers and remote login are out of scope.
- The suite must not change anything under `lib/`. When a flow cannot be tested without an app change, including an identifier the app does not have, the work stops for a discussion, and the change gets an issue of its own.
- This file holds principles; `README.md` and the code hold facts and how-to. Where they disagree on a principle, this file wins and they are fixed. Where they disagree on a fact, `README.md` and the code win and this file is fixed.

## 2. Test environment

- The app under test is the release web build with the shipping settings, except a shorter polling interval. What that changes is in `README.md`.
- The app runs on a reserved domain, so a request the harness fails to catch cannot reach a real router.
- Every request the app makes goes through one route: build files are served as built, JNAP requests go to the mock router, and known external requests, such as the cloud status, get fixed answers. A test must not install a route of its own or bypass this one.
- A navigation a test declares beforehand is recorded and stopped, so the page stays where it is and the test checks the address without following it.
- An unexpected request, an action the mock router cannot answer and an uncaught page error each fail the test, and the failure names it. A test must not silence them: it adds the answer or the rule, or reports a finding. Known page noise is listed with its cause.

```mermaid
flowchart LR
  T[Playwright test] -->|clicks and typing, by identifier| A[release web build on a reserved domain]
  A -->|every request| R{one route}
  R -->|build files| B[served as built]
  R -->|known external requests| S[fixed answers]
  R -->|declared navigation| N[recorded and stopped]
  R -->|anything else| X[the test fails]
  R -->|JNAP requests| M[mock router]
  T -->|scenario before boot, seed or error during the flow| M
  M -->|request log| T
```

## 3. The mock router

### 3.1 What it is

- It is one M63TS-EU on firmware 1.2.5.26111117.
- Its data, the base, is one editable set. It starts from one sanitized recording of this router; the recorder and the sanitizer are frozen and no longer run. An action the recording lacks is written by hand from the JNAP reference. A recorded answer changes only where it is wrong; another router state is a scenario (3.4).
- The base answers every action that the pages of the tested flows send.
- Every answer names its source: the recording, the JNAP reference, the 1.x code or a bench record. An answer with no source fails a check. An answer written or changed by hand also:
  - keeps the reference's field names, types and encodings;
  - uses values a real router could return, never a placeholder from a reference example;
  - agrees with the other answers, such as a WAN type that matches the WAN status.

  An error answer uses only a result the firmware returns.

### 3.2 How it answers an action

- It is stateful: a write runs its rule, which changes what later reads return.
- An action with no answer in the base and no rule fails the test and names the action; the mock router never makes up an `OK`. A request body that is not JSON, or a rule that throws, fails the test too. No request is left without an answer.
- Authorization follows the firmware: an action the JNAP reference marks as needing no authorization answers without a password, and any other action without the admin password is refused. The login's password check follows the firmware too.
- What counts as a read and what counts as a write is defined in one place, which the tests and the rules both use.

### 3.3 Write rules

- Every write the tested flows send has a rule.
- A rule that does not know the shape of a request fails the test instead of answering `OK`.
- A write is answered as the real router answers it. Its output follows the JNAP reference, such as the `redirection` of a switch to Bridge. Its `sideEffects` follow evidence from the real router, and a write with no such evidence answers none.
- After a LAN IP change, the mock router stops answering at the old address, as a router that moved would. Those unanswered requests are not violations.
- Every rule has a harness test that runs against the base: the write, then a read that returns the new value. A write that no page reads is tested for the requests its rule accepts and refuses.

### 3.4 Scenarios, seeds and error injection

- A scenario is a named starting state, kept in the harness: a few changes to the base, and possibly another admin password. A test names its scenarios before the app boots, and may combine several. The rules work as usual.
- A seed is an answer one test forces: an answer only that test needs, or a change on the router during a flow, such as a device going offline. A seed wins over the rules and the password check, but still goes through authorization.
- Error injection makes one action answer a firmware error, always or a given number of times.
- An answer more than one test needs goes in the base or in a scenario, not into each test.

```mermaid
flowchart TB
  E[error injection, for one test] --> D[seed, for one test]
  D --> W[changes the write rules make during the flow]
  W --> SC[scenario: the starting state]
  SC --> BASE[base: the recording, completed from the JNAP reference]
```

Each layer wins over the layers below it. Every test starts at its scenario, or at the base when it names none; a seed and an injected error last for one test.

## 4. Tests that drive the app

- A test is one user flow and stands alone: a fresh browser context, a mock router in its starting state, and no order between tests.
- The state a test starts from is explicit: set by a scenario or a seed, or checked in the base first, never assumed.
- A test reaches a control only through its identifier (constitution Article XI), never by CSS selector, text, role or position. Identifiers are typed from the app's source, so a literal identifier the app no longer has fails the type check.
- A test drives the app only with the harness helpers. A step several flows share, such as logging in or opening a page, is a harness helper too.
- Every step that changes state, such as a save, a toggle, a submit or a dialog, checks two things: the request the app sends (the action, and each value the flow changed) and what the user sees next (a success, an error, the value shown). A result on screen is checked through its identifier where it has one; one without, such as a message, is checked by the text it shows. A field claimed unchanged is compared with the base's value, field by field; a field the app computes from other values is not claimed unchanged.
- A read-back is checked on another screen, such as the Dashboard showing the new value, not on the page where the value was just typed.
- Before checking the screen, a test waits for an identifier or a text that exists only in the target state; a check that something is absent waits the same way. A count, such as "one write", is checked once the flow has ended.
- Every assertion carries a message that says what it checks, so a failure reads without the code.
- A test never waits a fixed time; it waits for a state on the screen or in the request log. Retries stay at 0: a test that needs a retry is failing. A committed test is never marked to run alone, to be skipped or to be deferred.

## 5. When the work is done

- After new tests are added, the whole suite passes five headless runs in a row, and the report shows every test passed and none skipped.
- Each new assertion fails once against a deliberately broken app: one change to `lib/` at a time, rebuilt, run and reverted, with `lib/` clean afterwards. A change that fails another assertion, or none, is a finding about the test, not a pass.
- After a change to a test, or to what the mock router does, the five runs and the negative checks of the assertions it touches are repeated.
- When a test fails or is flaky, its cause is found from the trace and the log, and that cause is fixed. A longer wait, a retry or "it went green" is never the fix.
