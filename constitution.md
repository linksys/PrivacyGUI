# The Constitution of Linksys Flutter App Development

**Version:** 2.0
**Status:** Active
**Context:** Source of Truth for Architectural Discipline
**Ratified:** 2025-12-09
**Last Amended:** 2026-12-08

## Preamble
This document establishes the immutable principles governing the development process of the Linksys Flutter application. It serves as the architectural DNA of the system, ensuring consistency, simplicity, and quality across all implementations.

**Supremacy Clause:** These articles are non-negotiable and bind all AI agents and human developers. In the event of a conflict between this Constitution and any other project documentation, practice, or preference, **this Constitution shall supersede.**

## What Enforces Each Article

A rule is enforced by one of four things:
- **Test**: a test that fails when the rule is broken.
- **CI**: another check that fails when the rule is broken.
- **Registry**: a roster test that lists every member of a set.
- **Review**: nothing but the reviewer.

Test, CI and Registry are claimed only for checks that run in a required check of the "required checks (dev-2.x)" ruleset: 🎨 Lint & Analyze, 🧪 Unit Tests, 🛡️ Layout Gate, 🏗️ Smoke Build (Web) and dart-wasm-boundary. The tests named below run in 🧪 Unit Tests. A rule marked Review is checked by nobody else, so it is where a review, and the constitution auditor, spend their time.

| Article | Rule, in one line | Enforced by |
|:---|:---|:---|
| I. Test Requirement | Services and providers have unit tests, mocked with Mocktail | Review. 🧪 Unit Tests runs the tests that exist; nothing checks that a new service has one, and coverage is not measured |
| II. The Amendment Process | An amendment records its rationale and its backwards compatibility | Review. That every file and name this document cites exists: Test, `test/architecture/rule_doc_citations_test.dart` |
| III. Naming Conventions | Files are snake_case, classes UpperCamelCase, and a class's suffix names its role | Review. `flutter analyze` reports the case lints as infos, which 🎨 Lint & Analyze does not fail on |
| IV. USP Provider Architecture | L1 is not autoDispose, L2 reads L1 once, every write goes through `MutationGate`, `PreservableContract` has one definition | Registry, `test/framework/has_service_error_roster_test.dart`: every Preservable page's status can carry a failed read. The rest: Review |
| V. Simplicity and Minimal Structure | Dependencies point downward, and only services import generated models | Test, `test/architecture/presentation_no_service_import_test.dart` and `test/architecture/generated_types_only_in_services_test.dart`. The rest (simplicity, the feature structure, when a UI model is needed): Review |
| VI. The Service Layer Principle | Services are stateless and call no other service | Review |
| VII. The Anti-Abstraction Principle | No wrapper around a framework feature | Review |
| VIII. Testing Strategy | Unit tests run on every PR; screenshot tests cover finalised UI | CI, 🧪 Unit Tests. Screenshot tests are not a required check: Review |
| IX. (Reserved) | — | — |
| X. Code Review Standards | No analyzer error or warning, and formatted code | CI, 🎨 Lint & Analyze (`flutter analyze --no-fatal-infos` and `dart format --set-exit-if-changed`). The checklist's other items: Review |
| XI. Data Models | UI models and states are Equatable | Review |
| XII. State Management with Riverpod | A notifier coordinates; its service does the work | Review |
| XIII. Error Handling Strategy | Services map every error to `ServiceError`; the provider layer handles `ServiceError` only | Test, `test/architecture/providers_no_timeout_exception_test.dart`: no provider names `TimeoutException`. The rest: Review |
| XIV. Layout Composition Patterns | Blocks come from `lib/page/_shared/components/layout_blocks/` | Review |
| XV. UI Kit Library Principle | UI Kit first; stop and ask when a component is missing | Review |
| XVI. E2E Test Hooks | A control on an E2E path has a kebab-case `identifier` | Review |
| XVII. App Mode Strategies | A mode difference is a member on its cause's contract, chosen by two exhaustive roots | Test, `test/core/mode/composition_root_test.dart`. Registry, `test/core/mode/mode_contract_roster_test.dart` and `test/config/global_config_dead_member_test.dart`. CI, 🏗️ Smoke Build (Web), which also builds the force=remote flavour. The rest, the three disciplines of Section 17.2 among them: Review |

*Amended 2026-12-08 (#1832): this table was added, and the citations and examples throughout were corrected. Rationale: nothing failed when a name this document cited was renamed, so about 35 citations had gone stale, most of them in examples, and a reader could not tell which rules a test held. Examples now point at a real file instead of inventing code, and `test/architecture/rule_doc_citations_test.dart` checks every citation outside a code block. Backwards compatible: no requirement changed. The names a rule spells out now match the code: Type B's state reads `{Item}List`, as `DhcpReservationList` does, where it read {Item}UIList, and Section 8.3 names the directories the golden tests are in.*

---

## Article I: Test Requirement

**Section 1.1: Mandatory Test Coverage**
All business logic, state management, and service code MUST have corresponding unit tests. Test coverage is non-negotiable for production code.

**Section 1.2: Testing Standards**
All business logic, state management, and UI changes MUST have corresponding tests:
* **Unit tests** - Required for all Services and Providers before code review
* **Screenshot tests** - Deferred for USP pages until UI design is finalized and approved. Not currently required for `lib/page/`. UI Kit components have their own widget tests.

**Refer to Article VIII: Testing Strategy for detailed testing strategies, tool usage, and organization methods.**

**Section 1.3: Test Scope Definition**

* ✅ Only test the scope of the current modification.
* ❌ Do not test the entire `lib/` directory.
* ❌ Do not test the entire `test/` directory.
* ❌ Do not fix unrelated lint warnings.
* Principle: Only write and execute tests for the current task; do not include other features.

**Test Scope Definition Examples**:

**Section 1.4: Expected Coverage**

| Level | Coverage | Description |
|:---|:---|:---|
| Service Layer | ≥90% | Most critical data layer |
| Provider Layer | ≥85% | Business logic coordination |
| State Layer | ≥90% | Data models must be complete |
| **Overall** | ≥80% | Weighted average |

**Measurement Tool**: Use `flutter test --coverage` to generate coverage reports.
**Failure to Meet Standards**: Explain the reason during code review; exemptions may be granted in special cases.

**Section 1.5: Test Organization**
Tests MUST be organized as follows:
* Unit tests:
  - Service tests: `test/page/[feature]/services/`
  - Provider tests: `test/page/[feature]/providers/`
* State tests: `test/page/[feature]/providers/` (same directory as Provider tests)
  - UI Model tests: `test/page/[feature]/models/` (only when there is an independent UI Model class)
* Mock classes: Created inline in test files or in `test/mocks/` for shared mocks
* Test data builders: `test/mocks/test_data/[feature_name]_test_data.dart`
* All test case names do not need numbering; they should only describe the purpose of the test.

**Section 1.6: Mock Creation**

**Section 1.6.1: Mock Classes (Mocktail)**

For Provider and Service mocking:
* Use Mocktail for creating mocks
* Create mock classes that extend the target class/interface with `Mock`
* For Riverpod Notifiers: `class MockNotifier extends Mock implements YourNotifier {}`
* For Services: `class MockService extends Mock implements YourService {}`
* Use `when(() => mock.method()).thenReturn(value)` for stubbing
* Use `verify(() => mock.method()).called(n)` for verification

**Section 1.6.2: Test Data Builder Pattern**

**Purpose**: To provide reusable USP codegen model instances for Service layer testing.

**File Organization**:
* Test data builders are unified in the `test/mocks/test_data/` directory.
* Naming convention: `[feature_name]_test_data.dart`.
* Class naming: `[FeatureName]TestData`.
* Do not create mock data temporarily when writing tests.
* If data adjustment is needed, use named parameters or the `copyWith()` method.

**Usage Scenarios**:
When testing a Service, **`UspClient` is mocked** (Mocktail), and the codegen models the Service transforms come from a Test Data Builder, rather than mocking the Service itself.

**Reference implementation:** `test/mocks/test_data/firewall_test_data.dart` (`FirewallTestData`: `createChains` builds the codegen chain models, `createFirewallUIModel` the UI model), used by `test/page/firewall/services/usp_firewall_service_test.dart`, which mocks `UspClient`.

**Section 1.7: State Class and UI Model Testing**

Independent test files **MUST** be provided for State classes and UI Model classes used by Providers.

**Notes**:
* State class tests are located in the same `providers/` directory as Provider tests.
* Only independently created UI Model classes (names ending in UIModel, such as `DmzUIModel`) need to be placed in an independent `models/` directory.

---

## Article II: The Amendment Process

**Section 2.1: Stability of Principles**
The core principles of this constitution are intended to remain stable. However, evolution is permitted under strict governance.

**Section 2.2: Requirements for Modification**
Any modifications to this constitution require:
* Explicit documentation of the rationale for the change
* Review and approval by project maintainers
* A comprehensive assessment of backwards compatibility

---

## Article III: Naming Conventions

**Section 3.1: Basic Principles**
All names must comply with:
* **Descriptive** - Clearly express purpose and function.
* **Consistent** - Follow the project's unified pattern.
* **Explicit** - Avoid abbreviations unless they are widely understood terms (e.g., UI, ID, HTTP, USP, SSE).

---

**Section 3.2: File Naming**

All files MUST use snake_case:

| Type | Naming Pattern | Example |
|------|---------|------|
| Service | `[feature]_service.dart` | `auth_service.dart`, `usp_dmz_service.dart` |
| Provider | `[feature]_provider.dart` | `auth_provider.dart`, `firewall_data_provider.dart` |
| State | `[feature]_state.dart` | `auth_state.dart`, `dmz_feature_state.dart` |
| Model | Based on class name | `dmz_settings.dart`, `dmz_ui_model.dart` |
| Test of one source file | `[file_name]_test.dart` | `auth_service_test.dart` |
| Test of one source file, split by scenario | `[file_name]_[scenario]_test.dart` | `usp_client_rebind_test.dart` |
| Test that covers no single source file | Named after what it checks | `composition_root_test.dart`, `mode_contract_roster_test.dart` |
| Test Data Builder | `[feature]_test_data.dart` | `firewall_test_data.dart`, `auth_test_data.dart` |

**Note**: File names use the **singular** form (`usp_dmz_service.dart`, not usp_dmz_services.dart).

*Amended 2026-11-11 (#1313): the Test row used to assume every test file is named after one `lib/` source, and 42% of test files on `dev-2.7.4` (258 of 613) are not. 50 of them split one source's tests by scenario — `lib/core/usp/services/usp_client.dart` alone has seven. Others check a rule across many files — architecture scans, rosters, call-site scans, overflow sweeps — and have no source name to take. Backwards compatible: a test of one source file is named exactly as before.*

---

**Section 3.3: Class Naming**

All classes must use UpperCamelCase:

**3.3.1: Service Classes**

Naming pattern: `[Feature]Service`. Examples: `AuthService` (`lib/providers/auth/auth_service.dart`), `UspDmzService` (`lib/page/dmz/services/usp_dmz_service.dart`), `UspFirewallService`.

**3.3.2: Notifier Classes**

Naming pattern: `[Feature]Notifier`. Examples: `AuthNotifier`, an `AsyncNotifier` (`lib/providers/auth/auth_provider.dart`); `UspDmzNotifier`, an `AutoDisposeNotifier` (`lib/page/dmz/providers/usp_dmz_notifier.dart`).

**3.3.3: State Classes**

Naming pattern: `[Feature]State`. Examples: `AuthState` (`lib/providers/auth/auth_state.dart`); `DmzFeatureState`, a `FeatureState` of `DmzSettings` and `DmzStatus` (`lib/page/dmz/models/dmz_feature_state.dart`).

**3.3.4: Model Classes**

**UI Models** (Presentation Layer):

The UIModel suffix is required on one kind of class: one that a Service builds from codegen models (Article VI) **and** that a Provider or State hands to a View to render. Both halves must hold. A class that fails either keeps a name that says what it is. Layout, grid geometry, configuration and registry classes usually fail the first half, but it is the test that decides, not the category.

Naming pattern: `[Feature][Type]UIModel` (must end with UIModel). Examples: `DmzUIModel` (`lib/page/dmz/models/dmz_ui_model.dart`), `FirewallUIModel` (`lib/page/firewall/models/firewall_ui_model.dart`), `DdnsServerUIModel` (`lib/page/ddns/models/ddns_server_ui_model.dart`).

*Amended 2026-11-11 (#1313): the rule named the pattern without saying which classes it binds, so whether `CardGridGeometry`, `WidgetSpec` and `UspLayoutEnvelope` in `lib/page/dashboard/models/` broke it could not be answered from the text. Under the test above, no type in that directory is a UI Model: none is built by a Service, and none imports codegen. Backwards compatible: the definition only says where the suffix is required, so no class is renamed in either direction.*

**Generated Models** (USP Codegen, `lib/generated/*.g.dart`):

Named after the TR-181 object, by usp-codegen. Examples: `WiFiRadios` from Device.WiFi.Radio.{i}. (`lib/generated/wi_fi_radios.g.dart`), `WiFiSsids` from Device.WiFi.SSID.{i}. (`lib/generated/wi_fi_ssids.g.dart`).

**3.3.5: Error Classes**
```dart
// Naming pattern: [Type]Error (final class extending the sealed ServiceError)
// See Article XIII for the unified error hierarchy.
final class InvalidCredentialsError extends ServiceError { ... }
final class NetworkError extends ServiceError { ... }
final class StorageError extends ServiceError { ... }
```

**3.3.6: Result/Response Classes**
```dart
// Naming pattern: [Feature]Result<T> (sealed class with Success/Failure)
sealed class AuthResult<T> { ... }

final class AuthSuccess<T> extends AuthResult<T> { ... }
final class AuthFailure<T> extends AuthResult<T> { ... }
```

**3.3.7: Test Data Builder Classes**

Naming pattern: `[Feature]TestData`. Examples: `AuthTestData` (`test/mocks/test_data/auth_test_data.dart`), `FirewallTestData` (`test/mocks/test_data/firewall_test_data.dart`).

**3.3.8: Mock Classes**

Naming pattern: `Mock[ClassName]`. Examples: `MockUspClient` (a Mocktail mock of `UspClient`, `test/page/dmz/services/usp_dmz_service_test.dart`), `MockAuthNotifier`.

---

**Section 3.4: Provider Naming**

All providers must use lowerCamelCase:

**3.4.1: Service Providers**

Naming pattern: `[feature]ServiceProvider`. Examples: `authServiceProvider` (`lib/providers/auth/auth_service.dart`), `uspDmzServiceProvider` (`lib/page/dmz/services/usp_dmz_service.dart`).

**3.4.2: State Notifier Providers**

Naming pattern: `[feature]Provider` (no "Notifier" suffix required). Examples: `authProvider`, an `AsyncNotifierProvider` of `AuthNotifier` (`lib/providers/auth/auth_provider.dart`); `uspDmzProvider`, an `AutoDisposeNotifierProvider` of `UspDmzNotifier` (`lib/page/dmz/providers/usp_dmz_notifier.dart`).

**3.4.3: Simple Providers**

Naming pattern: a descriptive name + Provider. Examples: `uspClientProvider` (`lib/core/usp/providers/usp_client_provider.dart`), `httpClientProvider` (`lib/page/dashboard/providers/http_client_provider.dart`).

---

**Section 3.5: Directory Naming**

All directories must use snake_case:

**3.5.1: Feature Directory**

For example `lib/page/dashboard/`, `lib/page/wifi_settings/`, `lib/page/devices/`.

**3.5.2: Component Directory**
```
lib/page/[feature]/views/       # Plural - Container directory
lib/page/[feature]/providers/   # Plural - Container directory
lib/page/[feature]/services/    # Plural - Container directory
lib/page/[feature]/models/      # Plural - Container directory
```

**3.5.3: Test Directory**
```
test/page/[feature]/services/
test/page/[feature]/providers/
test/mocks/
test/mocks/test_data/
```

**3.5.4: Special Directories**

Two special infrastructure directories exist outside the normal feature structure. They are not feature pages.

**`lib/framework/`** — Provides the base infrastructure (`FeatureState`, `Preservable`, `PreservableNotifierMixin`) used by all Type A and Type B feature pages. Do not add feature-specific code here.

**`lib/page/_shared/`** — Holds assets shared across multiple feature modules. See **Article V Section 5.3** for usage rules.

---

**Section 3.6: Test Naming**

**3.6.1: Test Case Naming**
```dart
// ✅ Correct: Describe test purpose, no numbering
test('cloudLogin returns success with valid credentials', () { ... });
test('localLogin handles invalid password', () { ... });
test('fetchSettings transforms codegen model to UI model', () { ... });

// ❌ Incorrect: Use numbering
test('TC001: login test', () { ... });
test('Test case 1', () { ... });
```

**3.6.2: Test Group Naming**

A group name states what its tests share — the subject, method, behaviour, scenario or category. It does not have to name the class under test:
* In a test file named after one source file (Section 3.2), the path already names the class. A class prefix would repeat the file name in every group.
* In a test file that covers no single source file, the group name is all the reader has, so it must make sense on its own.

```dart
// ✅ Correct
group('cache dedup', () { ... });                             // bridge_request_throttler_test.dart
group('fetchSettings', () { ... });                           // usp_internet_settings_service_test.dart
group('every AppMode is named in every root', () { ... });    // composition_root_test.dart
group('AuthService - Session Token Management', () { ... });  // a class prefix is allowed, not required

// ❌ Incorrect: numbering says nothing about what the tests share
group('Group 1', () { ... });
group('TC-01', () { ... });
```

*Amended 2026-11-11 (#1313): this section used to require `[ClassName] - [Feature/Category]`, and on `dev-2.7.4` 136 of 1,861 groups (7%) followed it. The prefix restates the file name wherever the test file is named after its source, and cannot be formed where there is no single source. Nothing in the repo filters tests by class name; `--plain-name` is used only with layout-gate page keys. The part kept is the part that carried information: a group says what its tests share. Backwards compatible: the amendment removes a requirement and adds none that an existing group breaks (no group in the repo uses numbering), so no group is renamed, the 136 prefixed ones included.*

**3.6.3: Test File Organization**

The path names the class, and each group a method or a behaviour of it. Reference: `test/page/internet_settings/services/usp_internet_settings_service_test.dart`, with groups `fetchSettings`, `wanReadShowsMtuWrite` and `saveAll`.

---

## Article IV: USP Provider Architecture

**Section 4.1: Two-Tier Provider Taxonomy**

USP pages follow a two-tier provider structure. Each tier has distinct responsibilities, lifecycle, and codegen import rules.

| Tier | Role | Lifecycle | Codegen Import |
|------|------|-----------|----------------|
| **L1 Domain Data Provider** | Session-wide cache: holds UI models, responds to SSE invalidation | **NOT autoDispose** | ❌ Prohibited |
| **L2 Feature Page Provider** | Holds editable working copy; coordinates save/revert | **AutoDispose** | ❌ Prohibited |

**L0 Transport Infrastructure**: below both tiers sit the providers in `lib/core/usp/providers/` that carry the connection rather than page data: `uspClientProvider`, `bridgeRequestThrottlerProvider`, `uspAuthCoordinatorProvider`, `wanInterfacePathProvider`, the SSE providers in `sse_providers.dart` and the token storage in `usp_token_storage.dart`. L0 holds no page data and is part of the data layer: it may handle underlying errors, and MUST convert them to `ServiceError` before they leave L0. `remoteAssistanceProvider` lives in the same directory but is app-wide state, part of the provider layer (Article XIII Section 13.1), not L0. `mutationGateProvider` (`lib/core/data/mutation_gate.dart`), `dataInvalidationProvider` (`lib/core/data/data_invalidation_provider.dart`), the live-updates providers (`lib/core/data/live_updates_provider.dart`: `liveUpdatesStateProvider`, `liveUpdatesReadinessProvider`, `liveUpdatesChannelProvider`) and `routerSessionProvider` (`lib/core/data/router_session_provider.dart`) are L0 too. They live outside `lib/core/usp/` because serialising writes, announcing that data changed, the state of the channel that pushes changes, and the session's token, read cache, idle wait and re-login are not USP concepts (Section 5.4.5). Above the service layer, `routerSessionProvider` is how code reaches the session and `liveUpdatesChannelProvider` how it reaches the push channel. `uspClientProvider`, `bridgeRequestThrottlerProvider`, `uspAuthCoordinatorProvider` and `sseManagerProvider` are for services and `lib/core/`. Their SSE implementations stay in `lib/core/usp/providers/`. The invalidation source, `sse_invalidation_source.dart`, turns TR-181 paths into domains, and the live-updates bodies in `sse_providers.dart` read the SSE manager.

*Amended 2026-12-08 (#1832): L0 was named. Rationale: the transport providers were in neither tier, so whether one could catch an underlying error, as `wanInterfacePathProvider` does, could not be answered from the text. Backwards compatible: it names what exists and moves nothing.*

**L1 Service Layer**: Each L1 provider delegates codegen calls to a dedicated **L1 Service** (`Provider<T>`, stateless). The L1 Service owns all codegen fetch calls, error mapping (`mapUspErrorToServiceError`), and codegen→UI model transformation. This ensures that codegen types and `usp_error.dart` are confined to the Service layer.

```
L1 Provider  →  L1 Service  →  Codegen (lib/generated/)
                    ↑
              mapUspErrorToServiceError here
```

**L2 Immediate Mutations**: When Dashboard cards or other non-page views need to perform single-operation mutations (toggle, add, delete), they call **`immediate*` methods** on the L2 Notifier. These methods delegate to the L2 Service, then `ref.invalidate()` the corresponding L1 provider. This is distinct from the batch Save mode used on feature pages.

**Key Principle**: L1 and L2 serve different purposes:
- **L1** → Persistent session cache: shared across features, SSE target, no redundant re-fetches
- **L2** → Editable working copy: isolated per page, discarded when the page closes

---

**Section 4.2: Page Type Classification**

Before implementing a feature page, determine its type using the following decision tree:

```
Does the page have an edit form (fields or list) + Save/Cancel?
├── YES → Is the user editing a list (add/edit/delete items)?
│         ├── YES → Type B: CRUD List
│         └── NO  → Type A: Form
└── NO  → Type C: Read-Only / Toggle
```

**Type A — Form**

For pages with fixed editable fields and a single Save operation.

- State: `FeatureState<{Domain}Settings, {Domain}Status>`
- Mutations: `updateSetting({UIModel} Function({UIModel}) fn)`
- Save: the service's write of the working copy (direct)
- Requires L2: ✅ | Dirty Guard: ✅

Examples: DMZ, Firewall, WiFi Settings, Internet Settings. Reference: `UspDmzNotifier` (`lib/page/dmz/providers/usp_dmz_notifier.dart`): `updateSetting` edits the working copy, and `performSave` calls `UspDmzService.update` under the mutation lock.

**Type B — CRUD List**

For pages where users add/edit/delete list items, saved all at once.

- State: `FeatureState<{Item}List, {Domain}Status>`
- Mutations: one add, edit and delete method per item type
- Save: diff(original, current) → `UspClient.add` + `set` + `delete`
- New item identification: `instancePath == null` (not yet written to router)
- Requires L2: ✅ | Dirty Guard: ✅

Examples: Port Forwarding, DHCP Reservations, Static Routing. Reference: `UspDhcpReservationsNotifier` (`lib/page/dhcp/providers/usp_dhcp_reservations_notifier.dart`): its state is a `FeatureState` of `DhcpReservationList`, its mutations are `addReservation`, `editReservation` and `deleteReservation`, and `performSave` hands the diff to `UspDhcpService.saveBatch`.

**Type C — Read-Only / Toggle**

For display-only pages or instant-effect operations with no Save/Cancel flow.

- View consumes L1 directly: `ref.watch({domain}DataProvider)`
- Requires L2: ❌ — do not create an unnecessary L2 provider

Examples: System Info, WAN Status, Time Settings

**A read-only value on a Type A or Type B page still comes from L1.** L2 is a page-entry
snapshot that deliberately does not move under the user, so a live value routed through it
freezes. The test is **"can the user edit this value?"** — if not, **the view** `ref.watch`es the
L1 provider directly, including from a status widget sitting inside the form. The notifier is not
involved, so this does not bend Rule 2 below, which governs L2 notifiers reading L1.

**Dirty Guard Implementation (Type A and Type B)**:
- Use `PreservableAutoDisposeNotifierMixin` with the Notifier class
- State MUST extend `FeatureState<TSettings, TStatus>`
- Implement `performFetch()` and `performSave()` template methods
- Pass the notifier provider's `.notifier` to the route — the mixin already makes the notifier a `PreservableContract`, so no second provider is needed
- **Exception — the steps of a flow that saves once.** When a multi-step flow writes every step together, from the flow, in one save (the PnP wizard), each step keeps its working copy in an `AutoDisposeNotifier` whose state still extends `FeatureState<TSettings, TStatus>` over a `Preservable`, but **without** `PreservableAutoDisposeNotifierMixin`: a step never reads or writes the router on its own, so the mixin's `performFetch`/`performSave` template has nothing to run, and `has_service_error_roster_test.dart` rightly refuses a mixin user whose status can carry no read error. Each step implements `isDirty()`/`revert()`/`markAsSaved()` on its `Preservable`, and the route's guard is one `PreservableContract` over the steps — the `_WifiPageDirtyProxy` shape (`pnpWizardDraftsProvider`). A page whose notifier fetches or saves is not this case.

*Amended 2026-11-13 (#1511 P4): the exception was added. Rationale: the PnP wizard's steps became one draft each, and the flow — not a step — reads the router once when the wizard starts and writes every step in one SET, because any Wi-Fi write restarts every radio. Taking the mixin meant two template methods that throw and a status with a fake error field to satisfy the roster test. Backwards compatible: it adds an exception and narrows nothing; no existing page changes, and the roster test still binds every notifier that uses the mixin.*

**Route Configuration**:
```dart
LinksysRoute(
  path: '{domain}',
  builder: (context, state) => const {Domain}View(),
  preservableProvider: usp{Domain}Provider.notifier,
)
```

Passing `preservableProvider` **is** what turns the guard on; there is no separate flag. Write a provider of your own only when one page's dirty state spans more than one notifier — there are two: the Wi-Fi page's `preservableUspWifiPageProvider` combines its three tabs through `_WifiPageDirtyProxy`, and the PnP wizard's `pnpWizardDraftsProvider` combines its steps' drafts the same way (the §4.2 exception above).

Reference implementation: `lib/page/dmz/providers/usp_dmz_notifier.dart`
Detailed Guide: `doc/dirty_guard/dirty_guard_framework_guide.md`

---

**Section 4.3: Hard Rules**

The following rules are non-negotiable for all USP provider implementations:

**Rule 1: L1 Data Providers MUST NOT be `autoDispose`**

L1 Data Providers are the single source of truth for the entire connected session. They must persist for the app lifetime so that multiple features can share the same cached data, SSE updates have a stable target, and re-navigating to a page does not trigger redundant re-fetches.

Reference: `firewallDataProvider` (`lib/page/firewall/providers/firewall_data_provider.dart`) is an `AsyncNotifierProvider`, declared without `.autoDispose`.

**Rule 2: L2 Notifiers MUST use `ref.read` (not `ref.watch`) when reading from L1**

`ref.watch` in `performFetch()` causes SSE updates to directly overwrite the user's in-progress edits. An SSE notification MUST NOT refresh L2 at all: read-only values are read from L1 directly, so a push reaches the UI without touching the working copy.

**A save does NOT currently detect that the device changed while the user was editing.** Every save compares the draft against the page-entry snapshot, never against the device's current value, so a value the device altered mid-edit is overwritten silently.

This is a known gap, deferred deliberately rather than overlooked. Detection belongs in `Preservable`, so building it changes the save behaviour of every form at once and needs a product decision about what to show. **Do not work around it in a single page** — a per-page comparison puts a framework rule outside the framework, which is how the next page ends up without one.

Reference: `UspFirewallNotifier.performFetch` (`lib/page/firewall/providers/usp_firewall_notifier.dart`) clones its working copy from `firewallDataProvider` with `ref.read(firewallDataProvider.future)`, once, with no live tracking. The same read with `ref.watch` would let an SSE update rebuild the notifier and overwrite the user's edits.

**Rule 3: All mutations MUST go through `mutationGateProvider.withLock()`**

The WASM USP client does not support concurrent calls. All write operations (add, update, delete) MUST go through the global `MutationGate`.

Reference: `UspDmzNotifier.performSave` runs its `_svc.add` / `_svc.update` inside `ref.read(mutationGateProvider).withLock(...)`.

*Amended 2026-12-23 (#2167): the gate was renamed from UspMutationLock (provider uspMutationLockProvider) and moved from lib/core/usp/providers/ to `lib/core/data/mutation_gate.dart`. Rationale: Section 5.4.5. Backwards compatible: same class and behaviour, with writes serialised and a timeout still a `TimeoutError`. Only the name and location change.*

**Rule 4: `PreservableContract` MUST NOT be duplicated**

`lib/framework/preservable_contract.dart` is the single definition of `PreservableContract`. All features MUST import it from this location. Duplicating the class elsewhere creates a type incompatibility that silently breaks `LinksysRoute`'s dirty check at runtime.

```dart
// ✅ Correct — import from the single source of truth
import 'package:privacy_gui/framework/preservable_contract.dart';

// ❌ Wrong — re-defining the class creates an incompatible type
class PreservableContract<T, S> { ... }
```

---

## Article V: Simplicity and Minimal Structure

**Section 5.1: The Simplicity Gate**
Complexity must be justified. Implementations must avoid "future-proofing" for speculative requirements.

**Section 5.2: Avoid Over-Engineering**
Do not create abstractions, interfaces, or layers until there is a concrete need. Start simple and refactor when patterns emerge.

**Section 5.3: Feature Structure**

The overall structure is:

```
lib/
├── framework/           # Infrastructure (FeatureState, Preservable, mixins)
└── page/
    ├── _shared/             # Cross-module shared assets
    │   ├── models/          # UI models used by 2+ feature modules
    │   ├── components/      # UI components used by 2+ feature modules
    │   ├── services/        # Services used by 2+ feature modules
    │   └── providers/       # Providers used by 2+ feature modules
    ├── dashboard/           # Dashboard page (orchestrator, cards)
    └── [feature]/           # Feature modules
        ├── views/
        ├── providers/
        ├── services/
        └── models/
```

Each feature module should follow a consistent, minimal structure:
* `lib/page/[feature]/views/` - UI components
* `lib/page/[feature]/providers/` - State management
* `lib/page/[feature]/services/` - Business logic (when needed)
* `lib/page/[feature]/models/` - UI models (when needed)

**`_shared/` Usage Rule**: Code belongs in `lib/page/_shared/` only when it is referenced by **two or more unrelated feature modules**. Do not move code to `_shared/` preemptively — wait until the second consumer exists.

**Section 5.4: Architectural Layers and Separation of Concerns**

**Principle**: Strictly follow the three-tier architecture. The dependency direction must **always be downward**, and reverse dependencies are not allowed.

```
┌─────────────────────────────────┐
│  Presentation (UI/Pages)        │  ← Responsible only for display and user interaction
│  lib/page/*/views/          │
└────────────┬────────────────────┘
             │ Dependency
┌────────────▼────────────────────┐
│ Application (Business Logic Layer)│  ← State management and business logic
│  - lib/page/*/providers/    │  ← Notifiers (State Management)
│  - lib/page/*/services/     │  ← Services (Business Logic)
└────────────┬────────────────────┘
             │ Dependency
┌────────────▼────────────────────┐
│  Data (Data Layer)               │  ← USP protocol communication, local storage
│  lib/generated/*.g.dart          │  ← usp-codegen generated API
│  lib/core/usp/                        │  ← UspClient, transport layer
└─────────────────────────────────┘
```

**Responsibilities of Each Layer**:
- **Presentation**: UI rendering, user input, state observation (access only Providers).
- **Application**:
  - **Providers (Notifiers)**: State management, user interaction coordination.
  - **Services**: Business logic, data transformation (generated models → UI models).
- **Data**: Execute data operations via codegen API (`lib/generated/*.g.dart`); the underlying transport uses `UspClient` for USP protocol communication with the router.

**Key Principle**: Different levels should use **different data models**, and the models for each layer should only be used in that layer and below.

**Section 5.4.1: Model Hierarchy Categorization**

```
┌─────────────────────────────────────────┐
│  Presentation Layer Models (UI Models)  │
│  - Used for UI display and user input     │
│  - ❌ Prohibition of direct dependency on Generated Models │
└────────────────┬────────────────────────┘
                 │ Transformation
┌────────────────▼───────────────────────────┐
│  Application Layer Models (DTO/State)      │
│  - Business layer transformation models       │
│  - Bridge between Generated Models and Presentation │
│  - Service layer performs Generated Models ↔ UI Models transformation │
└────────────────┬───────────────────────────┘
                 │ Transformation
┌────────────────▼────────────────────────┐
│  Data Layer Models (Generated Models)   │
│  - WiFiRadios, WiFiSsids, Dmz           │
│  - Auto-generated from TR-181 YAML definitions │
│  - ❌ Prohibition in Provider and UI layers │
└─────────────────────────────────────────┘
```

**Section 5.4.2: Common Violations and Fixes**

**Direct use of Generated Models in Provider**

❌ **Violation**: a notifier that imports `lib/generated/`, calls a codegen fetch itself and keeps the generated models in its state. `test/architecture/generated_types_only_in_services_test.dart` refuses the import (Section 5.4.3).

✅ **Fix**: the notifier asks a service for UI models, and only the service imports the generated API. Reference: `UspDmzNotifier.performFetch` (`lib/page/dmz/providers/usp_dmz_notifier.dart`) calls `UspDmzService.fetch` (`lib/page/dmz/services/usp_dmz_service.dart`), which reads the generated `Dmz` model and returns `DmzSettings` and `DmzStatus`.

**Section 5.4.3: Architecture Compliance Check**

`test/architecture/generated_types_only_in_services_test.dart` enforces the generated-model rule on every PR: under `lib/page/`, only a file inside a `services/` directory may import `lib/generated/`. It has no allowlist.

*Amended 2026-11-20 (#1833): the five grep commands that stood here were replaced by that test. Rationale: nobody ran them; their directory globs (`lib/page/*/providers/`, `lib/page/*/views/`) missed `lib/page/_shared/utils/` and nested features, which is how nine files came to import `lib/generated/` outside `services/`; and three of the five only checked that some file somewhere did import something. Backwards compatible: the rule is unchanged, and it is now checked. The two error-handling greps go with them; Article XIII states that rule.*

**Section 5.4.4: UI Model Creation Decision Criteria**

**Principle**: Not all states require a standalone UI Model. Create a UI Model only when necessary to avoid over-engineering.

**Situations requiring a standalone UI Model**:

1. **Collection/List Data**
   - When a state needs to store `List<Something>`, Something should be a UI Model.
   - Example: `List<DhcpReservationUIModel>` in `PdfReportData` (`lib/page/_shared/models/pdf_report_data.dart`).

2. **Data Reusability**
   - The same data structure is used in multiple places (list items, detail pages, popups, different state fields).
   - Example: `FirmwareImageUIModel` in `FirmwareUpdateState` (`lib/page/firmware_update/models/firmware_update_state.dart`) is used for both `activeBank` and `targetBank`.

3. **Complex Nested Structures**
   - The data itself contains multiple levels of nested objects (>5 fields or nesting).
   - Avoid states becoming too complex and difficult to maintain.

4. **Contains Calculation Logic or Formatting Methods**
   - UI Models can encapsulate getters, formatting methods, and validation logic.
   - Example: `DhcpClientUIModel.leaseTimeFormatted` and `DhcpClientUIModel.displayName` (`lib/page/_shared/models/dhcp_client_ui_model.dart`).

**Situations NOT requiring a standalone UI Model**:

1. **Flat Primitive Types**
   - Only basic fields like String, int, bool, enum, etc.
   - Example: `RouterPasswordState` (`remainingErrorAttempts`, `isValid`).

2. **Simple One-to-One Mapping**
   - Direct mapping from Service (USP codegen) data to state without complex transformation.

**Decision Flowchart**:
```
Is a standalone UI Model needed?
├─ Is it collection/list data? → YES → Use UI Model
├─ Will data be reused in multiple places? → YES → Use UI Model
├─ Is the data structure complex (>5 fields or nesting)? → YES → Consider UI Model
├─ Need to encapsulate business logic/computed properties? → YES → Use UI Model
└─ Otherwise → Use primitive types directly in State
```

**Practical Examples Comparison**:

✅ **No UI Model Needed**: `RouterPasswordState` (`lib/page/login/providers/router_password_provider.dart`) holds two flat fields, `remainingErrorAttempts` and `isValid`, and reuses nothing.

✅ **UI Model Needed**: `FirmwareUpdateState` (`lib/page/firmware_update/models/firmware_update_state.dart`) describes each firmware bank with the same `FirmwareImageUIModel`, once for `activeBank` and once for `targetBank`.

**Section 5.4.5: No USP Concept Above the Service Layer**

**Rule**: under `lib/page/`, a file outside a `services/` directory (a view, card, widget, component, dialog, model, provider, helper or orchestrator) holds no USP concept. USP stays inside the services; everything above them works with plain data. This narrows Section 5.4: Providers belong to the Application layer, but they reach the Data layer only through a Service.

A file holds a USP concept when any of these is true:

1. It imports, exports, names or holds a value of anything declared under `lib/core/usp/` or `lib/generated/`. *Holds a value* counts an inferred type: a variable that receives one from a service counts even with no import.
2. It uses `instancePath`, or an identifier ending in InstancePath. A TR-181 instance path is a `String`, so no type rule catches it; rows are identified by a `RowId` instead (rule 6).
3. It has a string literal that starts with `'Device.'`, a TR-181 path.
4. It uses `outputArgs`, the raw output map of a USP Operate.
5. *Removed 2026-12-24 (#2169).* It named ServiceError's two USP-only failure types, which that change replaced with the neutral `WriteRefusedError` and `WritePartlyRefusedError` (Article XIII Section 13.2) and removed. The numbering of the other rules is kept.
6. It creates a `RowId`, reads the value inside one, or turns one into a string. A `RowId` (`lib/core/data/row_id.dart`) identifies a router row above the service layer, and it can only stay opaque if nothing there opens it. Code above the service layer may compare it, use it as a key, and hand it back to the service that gave it out. Only a service may call `RowId.fromService` or read `serviceValue`.

Feature directory and class names that start with usp_ or Usp (`usp_dmz_notifier.dart`) do not count.

**Outside `lib/page/`**: the same rules hold for every file under `lib/` outside `lib/core/usp/`, `lib/generated/` and the localizations that gen-l10n writes, except the files on that test's `_uspSurface` list, each with a one-line reason. That list is the replacement surface: together with `lib/core/usp/` and `lib/generated/`, it is what has to change when the backend below the services is replaced. Today it holds the composition root `lib/backend.dart`, the one file that names the backend the `lib/core/data/` facades use, together with the mode strategies (Article XVII), session, auth and connection state, capability, and app bootstrap. The list equals what the analysis finds, both ways: a file that holds a USP concept and is not listed fails, and a listed file that holds none, or no longer exists, fails until it comes off. So the list only shrinks. Rule 6 is not read in `lib/core/data/row_id.dart`, which declares `RowId` and reads its own value.

**Enforcement**: `test/architecture/presentation_no_usp_concepts_test.dart` runs on every PR. It asks the analyzer what each identifier, type and expression resolves to, so rule 1 is checked on types, not on import lines. Under `lib/page/`, the rule applies to the feature directories listed in that test's `_scanned` set, and the set only grows. A listed directory must hold no USP concept, and a directory that holds none must be listed, so a cleaned directory joins the set and cannot leave it. Under `lib/page/` there is no allowlist: a file is fixed, never exempted. Every feature directory under `lib/page/` is listed now (#2166), so the rule covers all of `lib/page/`. Outside `lib/page/`, the same analysis reads every file against `_uspSurface`.

*Amended 2026-12-23 (#2165): added this section. Rationale: Section 5.4 lets Providers depend on the Data layer, and `generated_types_only_in_services_test.dart` checks only `lib/generated/` imports, so USP concepts reached Providers and Views through `lib/core/usp/`. On refactor/usp-decoupling at `0c95f5ac6`, 29 of 38 feature directories under `lib/page/` hold one. Examples: instance paths used as row identity and map keys, the mutation lock, SSE providers, USP Operate results inside diagnostics state, and a View comparing a USP error code. The UI must not depend on the router protocol, so the service layer is the only place a protocol change can land. Backwards compatible: no code changes. The rule binds only the 9 directories that already hold no USP concept (advanced_settings, ai_assistant, landing, login, menu, models, remote_assistance, statistics, support). The other 29 are added as they are cleaned.*

*Amended 2026-12-29 (#2188): added the rule outside `lib/page/` and its `_uspSurface` list. Rationale: on refactor/usp-decoupling at d671ab46b, every feature directory under `lib/page/` holds no USP concept (#2166), but nothing stopped a file elsewhere under `lib/` from depending on `lib/core/usp/` or `lib/generated/`, and 25 files did. Those files are the part of the app that changes with the backend below the services, so they are now a known, closed list, and a new one cannot join it unnoticed. Backwards compatible: no code changes. The list holds exactly the 25 files that hold a USP concept today.*

*Amended 2026-12-31 (#2220): three files left `_uspSurface`. Rationale: the connection layer is the services, `lib/core/usp/` and `lib/generated/`, so nothing else should touch USP. The byte formatter no longer wraps the codegen (`lib/core/utils/format_bytes.dart`), the mapping from the codegen system info to the device identity model moved into `lib/core/usp/`, and so did the TR-181 path helpers. Backwards compatible: no behaviour changes. The list holds 22 files.*

*Amended 2026-12-31 (#2220): the `lib/core/data/` facades left `_uspSurface`, and the composition root `lib/backend.dart` joined it. Rationale: the facades named their USP bodies, so the backend could not be replaced without editing them. Each facade now calls a `DataBackend` installed once at startup by `lib/backend.dart`, and for the tests by `test/flutter_test_config.dart`. That file is the one place outside the connection layer that names USP. Backwards compatible: no behaviour changes. The list holds 20 files.*

---

## Article VI: The Service Layer Principle

**Section 6.1: Service Layer Mandate**
Complex business logic and external communication (USP protocol via codegen API, Cloud APIs) MUST be encapsulated in Service classes. Services act as the bridge between Providers and external systems.

**Section 6.2: Service Responsibilities**
Services SHALL:
* Call codegen API (`lib/generated/`) via `UspClient` to fetch and update router data
* Implement business logic and data transformations
* Return domain/UI models, not raw codegen models
* Be stateless (no internal state management)
* Accept dependencies via constructor injection

Services SHALL NOT:
* Manage UI state (use Providers for this)
* Directly call other services (compose via Providers)
* Handle navigation or UI concerns

**Section 6.3: File Organization**
Services MUST be organized as follows:
* Location: `lib/page/[feature]/services/`
* Folder: `services/` (plural folder name)
* File naming: Follow **Article III Section 3.2** (files use snake_case)
* Provider naming: Follow **Article III Section 3.4.1** (providers use lowerCamelCase)
* Provider type: Use `Provider<T>` (stateless, NOT `NotifierProvider` or `StateNotifierProvider`)
* Dependencies: Inject via `ref.watch()` in the provider definition

**Reference implementation:** `lib/page/dmz/services/usp_dmz_service.dart`

**Section 6.4: Provider-Service Separation**
Clear separation of concerns MUST be maintained:

**Providers** (State Management):
* Manage UI state using Riverpod Notifiers
* Handle user interactions and lifecycle
* Call Service methods
* Transform service results into state updates
* Location: `lib/page/[feature]/providers/`

**Services** (Business Logic):
* Handle business logic and orchestration
* Call codegen API via `UspClient`
* Transform generated models to UI models
* Provide pure, testable functions
* Location: `lib/page/[feature]/services/`

**Section 6.5: Testing Requirements**
Services MUST have unit tests that:
* Mock `UspClient` and other dependencies
* Verify data transformations (generated models → UI models)
* Test error handling paths

**Test organization:** `test/page/[feature]/services/`

**Refer to Article VIII Section 8.2 (Unit Testing) for a detailed testing strategy.**

**Section 6.6: Reference Implementations**
See these existing services as examples:
* L2 Service: `lib/page/dmz/services/usp_dmz_service.dart`
* L1 Service: `lib/page/admin/services/usp_time_data_service.dart`

**Section 6.7: Distinction from Article VII**
The Service layer is a LEGITIMATE abstraction that:
* Adds semantic value by encapsulating business logic
* Provides testable interfaces
* Separates concerns between state and business logic
* Is NOT a wrapper around framework features (Article VII prohibits framework wrappers)

---

## Article VII: The Anti-Abstraction Principle

**Section 7.1: Framework Trust**
Developers and Agents MUST use framework features directly. Creating wrappers around standard framework functionality is prohibited unless strictly necessary for cross-platform compatibility.

Examples of PROHIBITED abstractions:
* Wrapping Flutter's Navigator with a custom navigation class
* Creating unnecessary wrappers around http.Client
* Reimplementing Riverpod's provider system

**Section 7.2: Legitimate Abstractions**
The following abstractions ARE permitted and encouraged:
* **Service layer classes for business logic** (see Article VI)
* USP codegen API (`lib/generated/`) for type-safe router communication
* `UspClient` for centralizing USP protocol communication
* Data transformation functions that add semantic value

**Section 7.3: Data Representation**

**Consistent within layers, transformation between layers:**
- ✅ Within the same layer: Avoid creating redundant models with the same semantic meaning.
- ✅ Between layers: Must use different models, transformed by the Service layer.
- ❌ Prohibited: Defining multiple redundant DTOs within the same layer.

**Example:** the generated `Dmz` (Data layer, `lib/generated/dmz.g.dart`) becomes a `DmzUIModel` (Presentation layer, `lib/page/dmz/models/dmz_ui_model.dart`) in `UspDmzService.buildUIModel`, the Service layer's transformation. There is one UI model for it, not two that mean the same thing.

**Refer to Article V Section 5.4.1 (Model Hierarchy Categorization) for detailed explanation.**

---

## Article VIII: Testing Strategy

**Section 8.1: Test Pyramid Approach**
Follow a balanced testing strategy:
* **Many fast unit tests** - Test Services and Providers in isolation with mocks
* **Screenshot tests** - Only required for pages with finalized UI design. Currently deferred for all `lib/page/` pages — see **Section 1.2**.

**Section 8.2: Unit Testing**
Unit tests MUST:
* **Provided for all Services and Providers** before code review
* **Mock external dependencies** (`UspClient`, other services) using Mocktail
* **Test business logic in isolation** - No network calls, no real storage operations
* **Be fast and deterministic** - No flaky tests, no time-dependent assertions

**Mocking Requirements:**
* Use Mocktail for all mocks (see Article I Section 1.6.1 for detailed patterns)
* Mock `UspClient` when testing Services
* Mock Services when testing Providers
* Use Test Data Builders for USP codegen model instances (see Article I Section 1.6.2)

**Section 8.3: Screenshot Testing**

**USP Pages Exception**: Screenshot tests for `lib/page/` are currently deferred until UI design is finalized. See **Section 1.2**.

**When Required:**
* Screenshot tests (golden files) MUST be provided for all UI changes with finalized design
* Required before code review to verify visual consistency

**File Organization:**
* MUST be placed under `test/golden_test/page/`: a feature's in its `localizations/` directory (`test/golden_test/page/**/localizations/`), and the shared dialogs, snackbars and states in `test/golden_test/page/shared/`

**Implementation Requirements:**
* Call `runViewGoldenTests` with a `GoldenTestConfig` (`test/golden_test/golden_framework/golden_runner.dart`, `test/golden_test/golden_framework/golden_test_config.dart`). Reference: `test/golden_test/page/admin/localizations/usp_admin_view_test.dart`
* Follow `doc/screenshot_test/golden_test_specification.md`

**Execution:**
* `run_generate_loc_snapshots.sh` generates the golden files (`--update-goldens`).
* `run_golden_verify.sh` compares a run against them.

Both take the same optional flags:
* `-l` - Locales (e.g., `en,zh`)
* `-s` - Screen widths (e.g., `480,1280`)
* `-f` - One test file instead of `test/golden_test/`
* `-v` - The version shown in the report
* Default: the `en` locale at widths `480,1280`

*Amended 2026-12-08 (#1832): this section described tools/run_screenshot_tests.dart, which searched only `test/page/`, found none of the golden tests in `test/golden_test/`, and was called by no script or workflow. It was deleted, and the section now describes the two scripts in use and the helper the golden tests call. The placement rule named test/page/**/localizations/, where no golden test is; it now names the two directories they are in. Backwards compatible: every golden test is already where the rule now says, and no test or script changed.*

---

## Article IX: (Reserved)
*Reserved for future definition.*

---

## Article X: Code Review Standards

**Section 10.1: Review Checklist**

**Lint and Format Checks**:
- ✅ `flutter analyze` entire project with no errors (no new issues introduced)
- ✅ Run `dart format .` to ensure all code complies with formatting standards

**Testing and Coverage**:
- ✅ Added/modified code has corresponding unit tests
- ✅ Test coverage meets standards (Service ≥90%, Provider ≥85%, Overall ≥80%)

**Code Quality**:
- ✅ Follows three-tier architecture with no cross-layer dependencies
- ✅ Public APIs have DartDoc comments
- ✅ Edge cases handled properly (null checks, error handling)

**Compatibility**:
- ✅ All unit tests within the modified scope pass

---

## Article XI: Data Models

**Section 11.1: Model Requirements**

Developer-written UI Models and State classes **MUST**:
1. ✅ Implement `Equatable` interface (required for Riverpod state comparison)
2. ⚠️ Provide `toJson()` and `fromJson()` only when local persistence is required (e.g., `shared_preferences`)
3. ✅ Optional: Use a code generator such as json_serializable or freezed (neither is a dependency today)

**Note**: Generated Models (`lib/generated/*.g.dart`) are exempt from these requirements — their structure is managed by `usp-codegen`. `toMap()`/`fromMap()` are no longer required; USP codegen handles all protocol-level data conversion.

---

## Article XII: State Management with Riverpod

**Section 12.1: Riverpod Usage Principles**

**Principles**:
- ✅ Use Riverpod to manage all mutable state
- ✅ USP pages use `AsyncNotifier`: `build()` is async fetch itself — no manual trigger needed

**Section 12.2: Notifier Responsibility Definition**

**Notifier Responsibilities**:
- Only perform **business logic coordination** (no API details)
- **Depend on** Service (no direct dependency on low-level APIs or Generated Models)
- **No involvement** in UI layer decisions (e.g., navigation, Toast)

**Correct Example**: `FirewallDataNotifier` (`lib/page/firewall/providers/firewall_data_provider.dart`) is an `AsyncNotifier` whose `build()` returns what `uspFirewallDataServiceProvider`'s service fetches: the data arrives with no manual trigger, and the notifier names no codegen type.

---

## Article XIII: Error Handling Strategy

**Section 13.1: Unified Error Handling Principle**

**Principle**: All errors from the data layer (USP protocol, Cloud API) MUST be caught in the **Service layer** and converted to a unified `ServiceError` type. The Provider and UI layers MUST NOT directly depend on data-layer-specific error types.

`ServiceError` acts as the **isolation boundary** between the data layer and the application layer:

| Layer | Allowed error types | Description |
|-------|------|------|
| **Service layer** | Any underlying exception (for conversion) | The only place allowed to `catch (e)` |
| **Provider layer** | `ServiceError` only | MUST NOT import or catch underlying exceptions |
| **UI layer** | `ServiceError` only | Localizes via the central `localizeServiceError` mapper (Section 13.6) |

**The provider layer** is every file under a `providers/` directory of `lib/page/`, at any depth (`lib/page/**/providers/`), every file under `lib/providers/`, and three app-wide notifiers outside both: `appConnectionStateProvider` (`lib/core/connection/providers/app_connection_state_provider.dart`), `sessionProvider` (`lib/core/session/providers/session_provider.dart`) and `remoteAssistanceProvider` (`lib/core/usp/providers/remote_assistance_provider.dart`). L0 (Article IV Section 4.1) is not part of it. `test/architecture/providers_no_timeout_exception_test.dart` scans this set.

*Amended 2026-12-08 (#1832): the provider layer was defined. Rationale: the rule bound "the Provider layer" without saying which files it is, so a guard of it could not be written without guessing. Backwards compatibility: none of the three app-wide notifiers names `TimeoutException`, so the guard stays green. They hold three bare `catch` clauses between them (one in `session_provider.dart`, two in `remote_assistance_provider.dart`), which this definition now places under Section 13.4; whether those stay is a decision outside this amendment.*

**Purpose**:
- **Isolate data layer implementation**: When the underlying protocol changes (e.g., USP → something else), only the Service layer's conversion logic needs updating — Provider and UI layers are unaffected
- **Type-safe error handling**: Use sealed classes to provide compile-time checks and exhaustiveness verification
- **Consistent error contract**: Provider and UI layers use a unified error interface

---

**Section 13.2: ServiceError Definition**

**File Location**: `lib/core/errors/service_error.dart`

**Structure**:
```dart
sealed class ServiceError implements Exception {
  /// Diagnostic raw fault code (firmware 7xxx/9xxx, WASM 9999, codegen 9998…).
  /// For logging/debugging only — `null` when there is no code.
  final int? code;

  /// Raw technical message (firmware text / WASM string). For logging/debugging.
  /// Most subtypes derive their UI message from the type alone and ignore this;
  /// fallback types like `UnexpectedError` may surface it.
  final String? detail;

  const ServiceError({this.code, this.detail});
}

// All error types extend ServiceError. Most carry no extra fields — the type
// itself is the semantic. They pass code/detail through to the base.
final class ResourceNotFoundError extends ServiceError {
  const ResourceNotFoundError({super.code, super.detail});
}

final class NetworkError extends ServiceError {
  const NetworkError({super.code, super.detail});
}

// Fallback for unmapped errors — the one type whose UI message can't be derived
// from the type alone, so it may surface `detail`.
final class UnexpectedError extends ServiceError {
  final Object? originalError;
  const UnexpectedError({this.originalError, super.code, super.detail});
}
```

**`code` / `detail` are diagnostic only**: they carry firmware/WASM technical
context for logging and are NOT shown to users — the UI derives a localized
message from the subtype (Section 13.6). `UnexpectedError` is the sole exception.

**Adding Error Types**: define them in `service_error.dart` following the
`[ErrorType]Error` naming convention. Because `ServiceError` is `sealed`, the
central UI mapper (Section 13.6) emits a compile-time warning until the new
subtype is given a localization.

**Write refusals**: a write the router refuses is a `WriteRefusedError` when
it wrote none of it and a `WritePartlyRefusedError` when the router now holds
part of it. A page tells the two apart by the type alone: a save written in
part reads the router back before the next one
(`saveReadingBackAfterPartialWrite`), and one that wrote nothing keeps the
user's edit. Each carries the service's `summary`, which is what the log
prints, and its `refusals`: one `WriteRefusal` for each part the router
refused, with the `RefusalReason` the router named (`unknown` when it named
none) and its fault code. Neither carries a TR-181 path or a USP result type.
The service builds them from the router's answer. The firmware's names for the
reasons, and where in its answer it writes them, stay in the USP layer
(`lib/core/usp/errors/usp_refusal_reason.dart`); `RefusalReason`
(`lib/core/errors/refusal_reason.dart`) names only what was wrong.
`localizeServiceError` shows the first reason a refusal names, else the first
refusal's fault code.

**Mesh node command failures**: a node's command failing in a way the node
page names is a type of its own, which the node's service maps from the
router's fault code. A view reads the type, never the code:
- `NodeUnreachableError`: the router can no longer reach the node (ledsmngr
  answers a blink with 9007).
- `NodeActionNotConfirmedError`: the node did not confirm a reboot or reset
  (7022), and may still act on it.
- `NodeActionRefusedError`: the router would not send the command (7002,
  7003), so nothing was sent.

*Amended 2026-12-24 (#2169): the write refusals and the node command failures
were added. They replace ServiceError's two USP-only failure types
(UspCompleteFailureError and UspPartialFailureError). The same change removed
those two types and Section 5.4.5 rule 5, and this Article's mapping-table row
now names `WriteRefusedError`. The USP layer's own refusal reason enum
(UspRefusalReason) became the neutral `RefusalReason`; the firmware's names
for it stay in the USP layer.*

*Rationale: Section 13.1 bars providers and views from data-layer error
types. These two were `ServiceError` subtypes that carried `UspErrorDetail`
from `lib/core/usp/`. The Preservable framework and four providers branched
on them. Two views also compared the router's fault codes, which this Section
keeps for diagnostics.*

*Backwards compatibility: in-repo only; there is no public API. Tests that
never name the error type pinned, before the change, what each page shows
for a refusal, whether it reads the router back, and each service's log
line. Those are unchanged. One log line changes: the warning
`mapUspErrorToServiceError` writes, which prints the type it returns.
`localizeServiceError` still falls back to a refusal's fault code when the
router named no reason; moving that mapping into the USP layer is not part
of this change. A node command failure shown through `localizeServiceError`
reads as before, except that the router not sending it now reads as the
command refused rather than as "something went wrong". No screen shows it
that way: the node page uses its own sentences, which are unchanged.*

---

**Section 13.3: Service Layer Error Handling**

**Responsibility**: The Service layer is the **only** place allowed to directly catch underlying exceptions (USP/WASM), and is responsible for converting them to `ServiceError`.

> **Important — USP errors are raw `String`, not `Exception`:**
> The WASM client throws plain `String` values across the JS→Dart interop boundary, not `Exception` or `Error` objects. Therefore, Service methods MUST use `catch (e)` (catch-all), **not** `on Exception catch (e)` — the latter silently misses all USP errors.

**Standard Pattern — use `mapUspErrorToServiceError()`**

All USP Service methods MUST use the centralized `mapUspErrorToServiceError()` utility. This function parses the structured USP error string, extracts fault codes and HTTP status, and maps to the appropriate `ServiceError` subtype. Do NOT manually parse USP error strings.

```dart
import 'package:privacy_gui/core/usp/errors/usp_error.dart';

// ✅ Correct: USP Service uses mapUspErrorToServiceError()
Future<DmzSettings> fetchSettings() async {
  try {
    final dmz = await Dmz.fetch(_usp);
    return _toUIModel(dmz);
  } catch (e) {
    throw mapUspErrorToServiceError(e);
  }
}

Future<void> update({required String instancePath, required DmzUIModel model}) async {
  try {
    await Dmz.update(_usp, DmzEntryUpdate(...));
  } catch (e) {
    throw mapUspErrorToServiceError(e);
  }
}
```

**Wrong Example**:
```dart
// ❌ Wrong: No catch — underlying exception leaks directly to Provider layer
Future<DmzSettings> fetchSettings() async {
  final dmz = await Dmz.fetch(_usp);  // ❌ If this fails, the raw USP error propagates up
  return _toUIModel(dmz);
}
```

---

**Section 13.4: Provider Layer Error Handling**

**Responsibility**: The Provider layer only handles `ServiceError` types. MUST NOT catch generic exceptions or underlying error types — the one exception is Section 13.4.3.

**13.4.1: AsyncNotifier Pattern (Type C pages)**

`build()` exceptions are automatically wrapped as `AsyncError` state by `AsyncNotifier`; mutation methods require explicit error handling.

Reference: `UspNotificationHistoryNotifier` (`lib/page/notification_history/providers/usp_notification_history_notifier.dart`), an `AutoDisposeAsyncNotifier`. Its `build()` catches only `ServiceError`, logs it and rethrows it, so the error becomes the `AsyncError` state. Its user-triggered `refresh()` handles a failed read explicitly: on a `ServiceError` it logs it, rethrows it for the page to show, and leaves the state alone. The file catches no generic exception: unknown errors bubble up.

**13.4.2: Preservable Pattern (Type A / Type B pages)**

Pages using `PreservableAutoDisposeNotifierMixin` handle errors in `performFetch()` and `performSave()`:

```dart
import 'package:privacy_gui/core/errors/service_error.dart';

// performFetch: catch ServiceError → return (null, errorStatus)
// Do NOT rethrow — the mixin's fetch() handles null settings gracefully.
// Store the TYPED ServiceError in state (NOT '$e') so the View can localize it.
@override
Future<(DmzSettings?, DmzStatus?)> performFetch({
  bool forceRemote = false,
  bool updateStatusOnly = false,
}) async {
  try {
    final (settings, status) = await _svc.fetch();
    return (settings, status);
  } on ServiceError catch (e) {
    logger.e('[USP][DMZ] Fetch failed', error: e);
    return (null, DmzStatus(isLoading: false, error: e));  // typed, not '$e'
  }
}

// performSave: catch ServiceError → log + rethrow
// The mixin's save() will catch the rethrown error and handle UI state.
@override
Future<void> performSave() async {
  try {
    await ref.read(mutationGateProvider).withLock(() async {
      await _svc.update(instancePath: path, model: pending);
    });
  } on ServiceError catch (e) {
    logger.e('[USP][DMZ] Save failed', error: e);
    rethrow;
  }
}
```

**Wrong Example**:
```dart
// ❌ Wrong: Provider swallows generic exceptions without converting
Future<void> performSave() async {
  try {
    await _svc.update(...);
  } catch (e) {  // ❌ Catches everything — bypasses ServiceError contract
    logger.e(e);
  }
}
```

**13.4.3: Phase-Machine Notifiers**

"Unknown errors should bubble up" relies on something above the provider turning a thrown error into a state: `AsyncNotifier` makes it `AsyncError`, and the mixin's `fetch()`/`save()` handle what `performFetch()`/`performSave()` rethrow. A notifier whose state is a phase it sets itself — a `Notifier` over a sealed phase class, such as `PnpNotifier` — has nothing above it. An error that escapes leaves the phase where it was, and where that phase is a spinner or a progress screen with no button, the user is stuck with no way out.

So a method that sets such a phase MUST end on a phase the user can leave, whatever is thrown:
- catch `ServiceError` as Section 13.4 requires;
- then catch what is left, log it with its stack, wrap it as `UnexpectedError(originalError: e)`, and land on the same failure phase a `ServiceError` would;
- never store `'$e'`, and never turn the error into success.

```dart
// lib/page/instant_setup/providers/pnp_notifier.dart
state = state.copyWith(phase: const WizardInitializing()); // a spinner, no button
try {
  _enterSteps(await _svc.fetchWizardData());
} on ServiceError catch (e) {
  state = state.copyWith(phase: WizardError(error: e));
} catch (e, stack) {
  // ✅ Section 13.4.3: not the router's answer but a bug of ours, and the
  // spinner has no way out — typed, then the same failure phase.
  logger.e('[PnP] Wizard init failed outside the services',
      error: e, stackTrace: stack);
  state = state.copyWith(
      phase: WizardError(error: UnexpectedError(originalError: e)));
}
```

This is not the "Wrong Example" above: that one catches everything and swallows it, so the user is told nothing; this one types what it catches and shows the user the failure. It does not apply to a method whose phase still has a way out, such as a retry that leaves the user on a page with its buttons.

*Amended 2026-11-16 (#1816 review): this section was added. Rationale: the review narrowed `PnpNotifier`'s catches to `on ServiceError` by Section 13.4's text, and that left the wizard's spinner, the save and reconnect screens, and the troubleshooting flow's ISP-save and modem-check screens with no way out on any error that is not a `ServiceError`. The services already type every failure from the router, so what is left is a bug in our own code, which is rare — but this is the first-run setup, where a dead end is the worst outcome, and the global handler only logs. Backwards compatible: it allows one catch in one kind of notifier and requires nothing of a page built on `AsyncNotifier` or the Preservable mixin.*

---

**Section 13.5: USP Error Handling Infrastructure**

All USP error parsing and `ServiceError` mapping is centralized in a single utility file. Individual USP Services MUST NOT implement their own parsing logic.

**File Location**: `lib/core/usp/errors/usp_error.dart`

**Key utilities**:

| Function | Purpose |
|----------|---------|
| `parseUspError(Object error)` | Parses raw USP error string into structured `UspError` (operation, category, fault code, HTTP status) |
| `mapUspErrorToServiceError(Object error)` | Parses + maps to `ServiceError` subtype — **the only function USP Services need to call** |
| `describeHttpErrorBody(Object? httpBody)` | Appends the `code` and `errorMessage` of a non-2xx answer's JSON body (usp-client `httpBody`) to the string `UspClient` throws, for `parseUspError` to read back. Called by `UspClient` only |
| `refusalReasonOf(String)` (`lib/core/usp/errors/usp_refusal_reason.dart`) | Reads the error name a firmware refusal puts at the start of its message (`ErrorRulesOverlap: …`) into a `RefusalReason`. Called by `UspResultParser` and `mapUspErrorToServiceError` only; Services never call it |

**Mapping summary** (not exhaustive: the full table, every match point with its source, is the doc comment on `mapUspErrorToServiceError` in `lib/core/usp/errors/usp_error.dart`):

| USP Error Category | Mapped ServiceError |
|--------------------|---------------------|
| Authentication (Invalid credentials) | `InvalidCredentialsError` |
| Authentication (Session expired) | `SessionTokenExpiredError` |
| Authentication (Permission denied) | `UnauthorizedError` |
| Transport (HTTP 401) | `NotAuthenticatedError` |
| Transport (HTTP 400, answer body `code` "SESSION_EXPIRED") | `SessionTokenExpiredError` |
| Transport (HTTP 400, answer body message ending `Device offline`) | `ConnectivityError` |
| Transport (HTTP 5xx, timeout) | `NetworkError` |
| Transport (Connection refused) | `ConnectivityError` |
| Protocol (fault 7026, 9005) | `ResourceNotFoundError` |
| Protocol (fault 7004, 9008) | `InvalidInputError` |
| Protocol (fault 9001) | `UnauthorizedError` |
| Validation | `InvalidInputError` |
| Any category whose router message names a `RefusalReason` | `WriteRefusedError`, one refusal carrying the reason |
| Unrecognized | `UnexpectedError` |

*Amended 2026-11-09 (#1775): the refusal-reason row and utility were added. Rationale: linksys/FWDEV#204 names why a write was refused in the message, under a code (7012) that says only that it was; the reason is parsed once here so the UI maps a type, never the router's text. Backwards compatible: a message naming no known reason maps exactly as before. Its parser lives in its own file, next to this one, because `UspResultParser` calls it too and `usp_error.dart` already imports that parser's file.*

*Amended 2026-12-08 (#2049): the two answer-body rows and the `describeHttpErrorBody` utility were added. Rationale: usp-client 0.17.0 keeps a failed request's HTTP body, and Remote Assistance's Guardian says why a request failed only there, under a `400`: "SESSION_EXPIRED" for a session another one replaced, and `USP Device offline` (code "INVALID_REQUEST") for a router that is gone (measured on QA 2026-12-08). `UspClient` still throws a string; it appends the body's `code` and `errorMessage` (`describeHttpErrorBody`), and `parseUspError` reads them back, so the parsing stays in this file. Backwards compatible: an answer without such a body maps exactly as before, and the local bridge is not known to send one.*

**Reference implementation**: `lib/page/dmz/services/usp_dmz_service.dart`

---

**Section 13.6: UI Layer Error Display**

The UI layer is the **only** place that turns a `ServiceError` into a user-facing
string, and it does so through one central mapper — never by stringifying the error.

**Rules**:
- **Localize via `localizeServiceError(context, error)`** — the single mapper that
  switches on the sealed `ServiceError` and returns a localized message. Never show
  `'$e'`, `error.toString()`, `code`, or `detail` to the user (those are diagnostic).
- **Fetch failure** → render the shared `ServiceErrorView` (it localizes internally).
- **Save failure** → `showSaveErrorSnackBar(context, e)`. It localizes through
  `localizeServiceError` and picks the style: a `SavedButUnconfirmedError` — the
  write landed, only the read-back after it failed — is shown neutrally, and every
  other error as a failed save. *Amended 2026-10-21 (#1212, #1279): the rule used
  to name `showFailedSnackBar`, which reports a landed write as a failure and so
  invites a second Save that rewrites what the router already holds. Backwards
  compatible: a save that throws anything else is shown exactly as before.*
- **Adding a subtype** requires adding its localization to the mapper (the `sealed`
  switch enforces this at compile time) plus an ARB key.

**Files**: `lib/components/localizations/service_error_localizations.dart` (mapper),
`lib/components/views/service_error_view.dart` (shared fetch-failure widget).

> **Full implementation guidance** — per-layer patterns, what to show vs. hide,
> batch-failure handling, and a pre-PR checklist — lives in
> `doc/error-handling/error-handling-implementation-guide.md`.
> This Constitution states the principle; that guide is the how-to.

---

## Article XIV: Layout Composition Patterns

**Section 14.1: Definition and Scope**

Layout Composition Patterns are **project-level layout conventions** built on top of UI Kit's Design System. They are NOT a Design System — that responsibility belongs to `ui_kit_library`. These patterns provide consistent visual grouping and hierarchy across feature pages.

**Key Distinction**:
- **UI Kit (Design System)**: Atomic components (buttons, text, cards, inputs) with design tokens
- **Layout Composition Patterns**: Page-level layout conventions for arranging UI Kit components

**Section 14.2: The Block Pattern**

`LayoutBlock` is a **layout helper container** that creates visual grouping within cards or as standalone list items. It provides a subtle background to distinguish content sections without adding visual weight.

**Visual Parameters** (defined in `BlockConstants`):
| Property | Value | Notes |
|----------|-------|-------|
| Background | `surfaceContainerHighest @ 50%` | Subtle grouping, not prominent |
| Border Radius | `AppSpacing.sm` | Consistent with UI Kit |
| Border | None | Avoid visual clutter from excessive lines |
| Padding | `AppSpacing.md` (default) | Configurable per use case |

**Section 14.3: Usage Patterns**

Three canonical patterns for combining Card and Block:

**Pattern A: Card + Block** (Detail/Settings Pages)
```
AppCard
├── CardHeader (optional)
├── LayoutBlock (setting row 1)
├── LayoutBlock (setting row 2)
└── LayoutBlock (setting row 3)
```
Use for: Settings pages, detail views, form sections.

**Pattern B: Block Alone** (List Items)
```
Column
├── LayoutBlock (list item 1)
├── LayoutBlock (list item 2)
└── LayoutBlock (list item 3)
```
Use for: Device lists, network lists, any repeating items without outer container.

**Pattern C: Card Alone** (Simple Cards)
```
AppCard
├── content
└── ...
```
Use for: Dashboard cards, summary panels, standalone content without internal grouping.

**Section 14.4: Shared Block Components**

Reusable block components live in `lib/page/_shared/components/layout_blocks/`:

| Component | Purpose | Example Use |
|-----------|---------|-------------|
| `LayoutBlock` | Base container with background | Any grouped content |
| `SwitchBlock` | Toggle setting row | Firewall toggles, WiFi enable |
| `SettingBlock` | Label + value + optional action | WiFi name, security mode |
| `NavLinkBlock` | Navigation link with description | "IPv6 Port Service" link |
| `DeviceRow` | Device list item | Connected devices |
| `StatTile` | Dashboard statistic | Device count, speed stats |

**Section 14.5: Implementation Rules**

1. **Use BlockConstants**: All block components MUST use values from `BlockConstants` for consistency
2. **Prefer shared components**: Before creating a new block pattern, check if `setting_blocks.dart` or `row_blocks.dart` already provides it
3. **Card vs Block decision**: Use Card for top-level containers; use Block for internal grouping or list items
4. **No borders on Blocks**: Blocks use background color only — borders create visual noise

**File Organization**:
```
lib/page/_shared/components/layout_blocks/
├── index.dart              # Barrel export
├── block_constants.dart    # Design tokens
├── base_blocks.dart        # LayoutBlock, CardHeader
├── setting_blocks.dart     # SwitchBlock, SettingBlock, NavLinkBlock, FormFieldBlock
├── row_blocks.dart         # DeviceRow, NetworkBadge, ToggleRow, NetworkRow, …
├── list_blocks.dart        # InfoList, InfoGrid
├── hero_blocks.dart        # HeroBlock
├── metric_blocks.dart      # MetricTile
└── stat_blocks.dart        # StatTile, SummaryTile, EmptyState
```

---

## Article XV: UI Kit Library Principle

**Section 15.1: Mandatory UI Component Usage**

When developing screens or features, all UI component usage MUST follow these two rules:

**Rule 1: UI Kit First**

All UI components MUST be searched for and used from `ui_kit_library` first.

```dart
// ✅ Correct: Use ui_kit_library components
import 'package:ui_kit_library/ui_kit.dart';

AppButton.primary(
  label: 'Save',
  onTap: () => save(),
)

// ❌ Wrong: Implementing existing UI components yourself
class [Your]Button extends StatelessWidget {
  // Don't write your own button, ui_kit already has one
}
```

**Common ui_kit components**:
- Buttons: `AppButton.primary()`, `AppButton.text()`, `AppButton.primaryOutline()`
- Text: `AppText.titleLarge()`, `AppText.bodyMedium()`, `AppText.labelLarge()`
- Cards: `AppCard()`
- Containers: `AppSurface()` (use instead of Container for consistent styling)
- Input: `AppTextFormField()`
- Selection: `AppCheckbox()`, `AppSwitch()`
- Dialogs: the app's `showSimpleAppDialog()` and `showAppSpinnerDialog()` (`lib/components/shortcuts/dialogs.dart`), built on ui_kit's dialog components
- Spacing: `AppGap.md()`, `AppGap.lg()`, `AppSpacing.xl`
- Colors: `Theme.of(context).extension<AppColorScheme>()`

**Rule 2: Stop and Ask When Missing**

If ui_kit_library does not have the UI component you need:

1. **Stop development** - Do not implement it yourself or continue
2. **Report to user** - Use AskUserQuestion tool to ask the user how to proceed
3. **Wait for decision** - Let the user decide next steps (propose to ui_kit, use alternatives, or other)

```dart
// ❌ Wrong: Found ui_kit doesn't have a component, so write it yourself
class [Missing]Widget extends StatelessWidget {
  // Don't do this! Stop and ask the user first
}

// ✅ Correct: Stop and use AskUserQuestion to ask the user
// "I need a component that [describe functionality], but couldn't find it in ui_kit_library.
//  How should I proceed?"
```

**Section 15.2: Import Specification**

Use the unified import approach when possible:

```dart
// ✅ Preferred: Use unified import when available
import 'package:ui_kit_library/ui_kit.dart';

// ⚠️ Acceptable: Subpath imports allowed when APIs are not exported from ui_kit.dart
// (e.g., accessibility utilities, foundation modules)
import 'package:ui_kit_library/src/foundation/accessibility/accessibility.dart';
```

**Section 15.3: Code Review Checklist**

Code Review MUST check:
- ✅ All UI components prioritize using ui_kit_library
- ✅ No duplicate implementation of ui_kit provided components
- ✅ If there are custom components, confirm they have user approval

---

## Article XVI: E2E Test Hooks (Semantics Identifiers)

**Rationale**: The app is a Flutter CanvasKit web build tested end-to-end with Playwright. CanvasKit renders to a single canvas, so tests can only reach a widget through the Semantics tree it projects to the DOM. When a control has no stable, unique anchor, tests fall back to selectors that silently break for reasons unrelated to identity — positional (Playwright's nth(), row index) when order or layout changes, and accessible-name matching when display copy changes. This Article makes the stable anchor a first-class, reviewable property of every widget on an E2E interaction path.

**Section 16.1: `identifier` is the Preferred E2E Anchor — Not `semanticLabel`**

For a control that an E2E test must target, the stable hook SHOULD be the `identifier` parameter, NOT `semanticLabel`.

| Property | DOM projection | Screen reader | Couples to | Correct use |
|:---|:---|:---|:---|:---|
| `identifier` | `flt-semantics-identifier` attribute | **Silent** — not announced | Nothing (pure automation hook) | **E2E selectors** |
| `semanticLabel` | accessible name (`aria-label`) | **Announced aloud** | Localized display copy | Genuine accessibility only |

```dart
// ✅ Correct: identifier is a silent, copy-independent automation hook
AppIconButton(
  icon: AppIcon.font(Icons.add),
  identifier: 'pf-add-single-port',
  onTap: _add,
)

// ❌ Wrong: the host widget forwards `identifier`, yet a test slug is placed
// in semanticLabel — read aloud by screen readers and coupled to display copy.
AppIconButton(
  icon: AppIcon.font(Icons.add),
  semanticLabel: 'pf-add-single-port', // pollutes a11y; breaks on copy change
  onTap: _add,
)
```

**Rule 16.1.1 — When the host widget forwards `identifier`**: The test hook MUST be `identifier`. A test slug MUST NOT be placed in `semanticLabel`, and a widget MUST NOT carry both an `identifier` and a redundant test-slug `semanticLabel` — remove the `semanticLabel`. On such a widget, `semanticLabel` is reserved for genuine, localized, human-readable accessibility text only.

**Rule 16.1.2 — When the host widget exposes only `semanticLabel`** (no `identifier` passthrough; `AppMenuCard` and `AppSectionItemData` were the examples here, and both now forward one): a kebab-case `semanticLabel` test slug is a **tolerated interim hook**, because it is the only anchor available. It is nonetheless **tech debt**: the slug is announced aloud by assistive technology. Per Article XV Rule 2, the standing resolution is to add `identifier` passthrough to that widget in `ui_kit_library` (stop and ask), then migrate the hook to `identifier`. New E2E-critical widgets SHOULD forward `identifier` from the outset so this fallback is never reached.

> The E2E repo's selector map (identifiers.generated.ts) reflects both mechanisms — IDS (identifier → byId) and LABELS (semanticLabel → getByRole name). LABELS exists to serve Rule 16.1.2 fallbacks; it is not licence to prefer `semanticLabel` where `identifier` is available.

**Section 16.2: When an `identifier` Is Required**

The test is **interaction path, not anchor quality**. An `identifier` MUST be added to any control that sits on an E2E interaction path — one a spec taps, types into, or reads state from:

* ✅ **Required** — any control a spec acts on: buttons (labelled or icon-only), toggles/switches, form inputs, tabs, CRUD row actions, and the entry points into a flow.
* ✅ **Required** — any control a test currently reaches only via nth() / positional index.
* ❌ **Not required** — presentational content no spec interacts with: static text, headings, decorative icons, layout containers, and rows a test only reads through their visible text.

A labelled `AppButton` on an interaction path is ✅ **Required**. Its accessible name is a stable *anchor* but not a stable *contract*: the name is ARB copy, so a rename silently converts a passing spec into a count-0 timeout — the same failure mode positional selectors have, differently triggered. An `identifier` is the one anchor that is neither positional nor localized.

**Cost asymmetry — why identifier-first:** the cost of a redundant identifier is one line, no runtime cost, and no a11y cost (unlike a `semanticLabel` slug, an `identifier` is never announced — Rule 16.1.2). The cost of a missing one is a cross-repo round trip: E2E discovers the gap, files an app issue, waits on an app PR and review, then regenerates the selector map. The E2E repo cannot unblock itself. When in doubt, add it.

**Principle**: The `identifier` decouples test identity from everything that legitimately changes without changing identity — position, layout, and copy. Article V (Simplicity) still governs the ❌ case: do not blanket every widget, because a selector map full of never-used entries is noise. Scope by interaction path, not by anchor quality.

**Backwards compatibility (per Article II §2.2)**: this section replaces an earlier rule that treated a labelled `AppButton` as ❌ *not required*, subject to a locale caveat. That caveat is now absorbed by the interaction-path test and removed. The change is **forward-applying**: existing labelled controls without an identifier are not retroactively violations, and no sweep is mandated. Add the hook when a spec next needs the control, or when the surrounding code is touched. A cross-locale matrix is no longer a trigger to re-audit past decisions — under this section the answer no longer depends on the locales the suite runs.

**Section 16.3: Naming Convention**

Identifier values MUST be `kebab-case` and follow `{page-or-feature}-{control}[-{instance-key}]`:

```dart
'pf-add-single-port'   // {feature: pf}-{control: add-single-port}
'wifi-quick-setup'     // {feature: wifi}-{control: quick-setup}
'pf-edit-web-server'   // {feature}-{control}-{instance-key}
```

**Per-instance controls** (list rows, dynamic CRUD items) MUST embed a **stable key derived from the item's data**, NOT a row index. The key is a slug of a stable identifying field, with a deterministic fallback chain when that field is empty:

```dart
// Stable key: description slug → trailing instance number → 'unnamed'
// e.g. "Web Server" → 'web-server'; empty desc on Device.NAT.PortMapping.2 → '2'
identifier: 'pf-edit-${rule.identifierKey}'
identifier: 'pf-delete-${rule.identifierKey}'
```

The derivation helper (e.g. `ruleIdentifierKey`) MUST be a pure, unit-tested function (Article I). A row-index-based identifier (`pf-edit-0`) is a violation — it is a positional selector wearing an identifier's clothes.

**Raw `Semantics` is also a legal hook host.** The hook need not sit on a ui_kit widget: wrapping any subtree in `Semantics(identifier: '…')` is a valid anchor and is preferred over `Semantics(label: '…')` for a test-only slug (a bare `label` is announced aloud, same as `semanticLabel`). One generator constraint governs this: the E2E repo's generator (scripts/gen-identifiers.mts) matches on the **attribute name**, not the host widget — it scans for the literal attributes `identifier:` and `semanticLabel:`. Consequently `Semantics(label: '…')` is **invisible to the generator** (the attribute is `label`, not `semanticLabel`) and produces no selector entry. Use `Semantics(identifier: '…')` so the hook is both silent and discoverable.

**Section 16.4: Layer Responsibility & SSOT**

* **ui_kit_library** owns `identifier` passthrough on shared widgets (`AppIconButton`, `AppSwitch`, `AppTextField`, …). If a widget a test must target does not forward `identifier`, **stop and ask** per Article XV Rule 2 to add passthrough; a `semanticLabel` slug is only the tolerated interim per Rule 16.1.2 until it lands.
* **PrivacyGUI (`lib/`)** owns the identifier *values* on feature controls, including values placed on raw `Semantics(identifier:)` nodes where no ui_kit passthrough exists.
* **E2E repo** owns the generated selector map (identifiers.generated.ts), produced by scanning app Dart source. App source is the single source of truth; the E2E map is derived. Renaming an identifier in `lib/` is a contract change — regenerate the map.

**A `semanticLabel` → `identifier` migration is a contract change even when the slug value is unchanged.** Moving a hook between the two attributes changes the *mechanism*, not the string: the slug relocates from LABELS (located via getByRole(role, { name })) to IDS (located via byIdentifier()). Every spec that reached the control by its old mechanism MUST be migrated to the new locator in the same change — "the slug didn't change" is not evidence that E2E is unaffected. Regenerate the map and grep the specs for the old mechanism. (The generator errors if a single slug is declared as *both* `identifier` and `semanticLabel`, but that guard does not catch an attribute swap where the old and new coexist across a mid-migration diff — the spec-side migration is a manual obligation.)

**Section 16.5: Code Review Checklist**

Code Review MUST check:
- ✅ Every control on an E2E interaction path — labelled buttons included — has a stable hook: `identifier` where the host widget forwards it (Rule 16.1.1, §16.2)
- ✅ Where a widget forwards `identifier`, no test slug appears in `semanticLabel`, and no widget carries both an `identifier` and a redundant test-slug `semanticLabel`
- ✅ A `semanticLabel` test slug appears only where the host widget exposes no `identifier` passthrough (Rule 16.1.2), and such cases are flagged as tech debt to migrate
- ✅ Identifier values are `kebab-case`, follow `{page}-{control}[-{instance-key}]`, and per-instance keys derive from data (not row index)
- ✅ Per-instance key derivation is a pure, unit-tested function
- ✅ No identifier added to presentational content no spec interacts with (§16.2 ❌) — but a labelled control on an interaction path is ✅ Required, not redundant
- ✅ Raw `Semantics` test hooks use `identifier:`, not `label:` (a bare `label` is announced aloud AND invisible to the generator)
- ✅ Any `semanticLabel`→`identifier` migration — even with an unchanged slug — regenerated the map AND migrated every spec from getByRole({name}) to byIdentifier() (16.4)

---

## Article XVII: App Mode Strategies

**Rationale**: The app ships in more than one mode — a **local** build served by the router it configures, a **Remote Assistance** build reaching that router through the Guardian proxy on a session-scoped token, and a **cloud** build.

Asking "which mode is this?" at each site that cares produces two failures no test can see. A third mode is mis-answered wherever nobody remembered to visit, because every site has a plausible `else`. And two sites can **disagree**: a `?session=` URL in a local build once registered a Guardian-proxied client while the mode check read local, yielding on-router endpoint paths and no bearer token aimed at the Guardian host — every request well formed, and going nowhere.

This Article makes the mode decision structural: made once, per cause, where the compiler can check it.

**Section 17.1: Five Causes, Not a Capability Table**

Mode-dependent behaviour MUST be expressed as a member on the contract for the **cause** of the difference, in `lib/framework/mode/`:

| Cause | Contract | Question |
|:---|:---|:---|
| 1 | `TransportStrategy` | How do bytes reach the router? |
| 2 | `CredentialStrategy` | Who holds the credential, and what does expiry mean? |
| 3 | `SessionStrategy` | What does "the session ended" mean? |
| 4 | `ProximityStrategy` | Is the operator standing next to the router? |
| 5 | `SurfaceStrategy` | Which surfaces does this mode have a concept for? |

A per-mode **flag table** is forbidden. A flag can be well named, documented, centralised and read by nothing, and an unread bool cannot be seen to be wrong — whereas a cause with no caller is a compile error waiting to be noticed. Three such flags shipped here and were deleted unread: one duplicated a live gate, one was the wrong shape, one hid a surface a mode needed.

Full developer guide: `doc/mode_strategy/mode_strategy_guide.md`.

**Rule 17.1.1 — Exhaustive switch, no escape hatch.** Each composition root MUST select its strategy with a `switch` over `AppMode` that has **no `default:` and no `_` arm**, so a new mode is a compile error.

*How it fails silently:* a developer adds an `AppMode`, gets two compile errors, and silences them with a catch-all. The code compiles, behaves correctly for the existing modes, and gives the new one whichever profile the catch-all names. The compiler pointed at the right place and offered the wrong fix. A switch **with** a catch-all is valid Dart and no runtime observation distinguishes the two, so this is guarded by a source scan: `test/core/mode/composition_root_test.dart`.

**Rule 17.1.2 — Two composition roots, and only they read the mode.** There are exactly two: `appModeProfileProvider` in `lib/core/mode/app_mode_profile.dart` (causes 1–4) and `surfaceStrategyProvider` in `lib/page/_shared/mode/surface_strategy_provider.dart` (cause 5). Only `appModeProfileProvider` may name `appModeProvider`; the page root takes its mode from the profile, so that one override moves both roots. **No new read of `GlobalConfig.remote.isActive` or `BuildConfig.isRemote()` may be added anywhere.**

*The `isRemote` half is "no new read", not "none", and the difference is deliberate:* reads were still live when this Article was ratified, being migrated in stages, and one in `lib/di.dart` (`canUseAppOriginUspClient`) is kept on purpose. An absolute prohibition would have been false the day it merged, and a rule with known violations and no scan behind it is a convention rather than a rule. Which reads remain is a moving count, so it is not stated here — the scan named above is what enforces the half that is absolute.

```dart
// ✅ ask the cause
final behavior = ref.watch(appModeProfileProvider).credential.authBehavior;

// ❌ ask the mode — the 14th `if`: correct today, wrong the day a mode is added
if (ref.watch(appModeProvider) == AppMode.remote) { ... }

// ❌❌ ask the global — invisible to every provider override, therefore untestable
if (GlobalConfig.remote.isActive) { ... }
```

*Why two and not one:* `SurfaceStrategy`'s implementations talk to page state, so they live under `lib/page/`, and `lib/core/` sits below the pages (Article V Section 5.4): no file in it imports `lib/page/`. A `surface` member on the core profile would be exactly that import.

*Why the page root reads the profile and not `appModeProvider`:* because the alternative silently breaks the one-override property. A page root on the raw provider is unmoved by `appModeProfileProvider.overrideWithValue(...)`, so the four core causes go remote while the surfaces stay local — and every transport assertion still passes. This shipped the wrong way round once, and nothing detected it until a test read `surfaceStrategyProvider` under a profile-only override. Both readings are guarded by the census in the same scan.

**Rule 17.1.3 — Contract in `lib/framework/mode/`, implementation at the layer it talks to; the framework imports neither implementation directory.** The four core causes implement in `lib/core/mode/impl/`; `SurfaceStrategy` implements in `lib/page/_shared/mode/`. A contract file MUST contain no `if` and no implementation, and MUST NOT import `lib/core/mode/impl/` or `lib/page/_shared/mode/`.

*How it fails silently.* A value type a contract needs for its own signature gets filed next to the classes that build it, and then the contract imports the implementation directory — the dependency this rule exists to prevent, arriving through a type that is not itself an implementation. `BridgeConfig` did exactly that. The test: if the framework must import it to state a signature, it belongs in `lib/framework/mode/`.

**Rule 17.1.4 — One definition per contract; none of them `sealed`.**

*How it fails silently, twice.* A duplicated contract compiles and then splits the app in two, because `AppModeProfile` composes strategies **by type** and the copy nothing wires up is simply never selected — the identical silent failure Article IV Rule 4 records for `PreservableContract`. And `sealed` is what an IDE *suggests* for a closed two-implementation hierarchy: it breaks `test/core/usp/mocks.dart`-style fakes declared in another library, and the failure surfaces in the mock file, so the obvious fix looks like "delete that stale mock". Guarded by `test/core/mode/mode_contract_roster_test.dart`, which also holds the roster census: **six contracts, two implementations each** — the five causes plus `SseOperationStrategy`, the mode contract that predates this Article. `AppModeProfile` is *not* the sixth; it is checked for the same two shape rules but not counted, because a third profile is expected once cloud diverges. Substituting it for the sixth slot keeps the census reading 12 and un-guards a real contract.

**Rule 17.1.5 — One contract per cause, one per rendering layer; a multi-cause divergence is a *consumer*, never a new contract.** The two axes are *why* behaviour differs (four physical causes → four contracts) and *where* it is observed (the page layer renders, so it gets `SurfaceStrategy`; core renders nothing, so it gets none).

*How it fails silently.* The messiest modules are the ones that draw on several causes at once, and the reflex is to give each its own Local/Remote pair. Recovery draws on causes 1, 2 and 4; the operation guard on cause 4 — so `RecoveryProbeService` and `OperationGuard` **take strategies as parameters and keep exactly one implementation each**. Splitting them duplicates everything the two modes do identically (probing, guarding, logging), and the two copies then drift on all of it except the one line that actually differed. The failure is invisible because both copies pass their own tests. Guarded by the negative half of `test/core/mode/mode_contract_roster_test.dart`: a module that takes strategies as parameters must not also appear in the contract roster.

**Rule 17.1.6 — Shape follows use, not subject matter.** Called polymorphically → `abstract class`. Switched on → `enum` when no case carries data, `sealed class` when any case does. `AppMode` carries no per-case data, so it is an `enum`; the six contracts are called polymorphically, so they are `abstract class` — which Rule 17.1.4 independently requires for the mocking reason. The rule exists so the two requirements are known to agree rather than coinciding: if a future mode value needs to carry data, `AppMode` becomes a `sealed class` and the composition roots stay exhaustive, while the contracts do **not** follow it.

**Section 17.2: Three Disciplines**

These need judgement, so they are disciplines rather than mechanically-checkable rules. Code Review owns them.

**No `RemoteX extends LocalX` overriding only the differences.** The two implementations are **peers**. Inheriting one from the other re-creates precisely the defect this Article removes — local as the silent default, which is why `ForceCommand.none` receives local behaviour nearly everywhere and why `lib/core/connection/` had no mode concept at all until it took strategies. It fails silently because the subclass is correct on the day it is written: every member it does not override is the local answer, so a member added to the parent later is inherited by remote without anyone deciding that it should be.

**A member needs a measured difference, not an anticipated one.** Before adding a contract member, count the production call sites that actually differ. Applied to multi-step USP sequences straddling a transport rebind, the answer was **no**: both sequences had exactly one caller each, and it was the debug console, gated behind a build flag, so no production path could reach the scenario. #1836 has since deleted the console and both sequences with it. A member justified only by a scenario nobody can reach still has to be honoured by every future implementation.

*Amended 2026-11-20 (#1836): the worked example above is now in the past tense. Rationale: #1836 deleted the USP test console, its BuildConfig.enableTestConsole flag and both sequences, so the sentence named a flag that no longer exists. Backwards compatible: the rule is unchanged; only its example's tense and the deleted flag's name changed.*

**A mode expresses a missing concept by its strategy not using a surface — never by a bool that hides UI.** "Remote has no mascot" is not `hideMascot: true`; it is a remote `SurfaceStrategy` that does not offer one. The flag form is what §17.1 deleted three instances of.

**Section 17.3: Testing Mode-Dependent Behaviour**

A test MUST select a mode by overriding a provider, and MUST NOT assign `BuildConfig.forceCommandType`. `test/di_test.dart` is the sole exception, for a pure function; it is not precedent.

```dart
// coarse — re-derives the profile AND the surface root
appModeProvider.overrideWithValue(AppMode.remote)

// fine — one strategy swapped, the rest real
appModeProfileProvider.overrideWithValue(const RemoteModeProfile())
```

A test that mutates the static needs a `tearDown` to restore it, and a forgotten one leaks the mode into every later test in the file — order-dependent, and green until the file is reordered. Overriding a provider cannot leak.

Additionally, the `force=remote` flavour MUST stay compiling in CI (step `🏗️ Smoke Build (Web, force=remote)` on the build_web job in `.github/workflows/ci.yml`). The force define is a `String.fromEnvironment` const, so the two flavours differ in const evaluation and tree-shaking; every other check in the pipeline only ever sees `force=none`.

**Section 17.4: Code Review Checklist**

Code Review MUST check:
- ✅ New mode-dependent behaviour is a member on the contract for its **cause**, not a flag and not an `if`
- ✅ Neither composition root gained a `default:` or `_` arm; a new `AppMode` has an explicit arm in **both**
- ✅ No new read of `appModeProvider` outside the two roots, and no new read of `GlobalConfig.remote.isActive` anywhere
- ✅ Contracts stay in `lib/framework/mode/` with no implementation; implementations stay at the layer they talk to
- ✅ No contract is `sealed`, and none has a second definition
- ✅ A *service* that depends on the mode takes a strategy — it does **not** become a Local/Remote pair
- ✅ The two implementations are peers: no `RemoteX extends LocalX`, no shared base carrying the local answer
- ✅ Shape follows use — a new type that is switched on is an `enum`/`sealed class`, one that is called polymorphically is an `abstract class`
- ✅ New mode tests override a provider; none assigns `BuildConfig.forceCommandType` or needs a `tearDown` to restore it
- ✅ A new contract member cites the measured production difference that justifies it

---
