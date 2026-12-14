# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

> **Authority**: `constitution.md` is the source of truth for architecture (testing, naming, provider structure, services, error handling, UI Kit usage, app modes) and **supersedes this file** in case of conflict. Before you change a layer, read the Articles for the layers you change; the table at the top of the constitution says which rules a test enforces and which only review does.

This file holds what the code cannot tell you: the commands, the lock-file rule, the test-fixture split, the vendored artifacts and the SDK pin. The architecture rules are stated in the constitution only; this list says where to find the ones most often needed.

## Where the rules are
- USP provider tiers (L1 / L2): Article IV.
- The one definition of `PreservableContract`: Article IV Rule 4.
- USP errors and `mapUspErrorToServiceError`: Article XIII.
- UI Kit first, and what to do when a component is missing: Article XV.
- App mode strategies: Article XVII, and the guide `doc/mode_strategy/mode_strategy_guide.md`.
- Mocking with `mocktail`: Article I Section 1.6.1.

Comments in code are written in English.

## Development Commands

### Dependencies and Setup
```bash
fvm flutter pub get                # Install exactly what the committed pubspec.lock says
fvm flutter pub upgrade            # Deliberate upgrade only — in a PR of its own
```

`pubspec.lock` is committed and CI installs it with `--enforce-lockfile` (#1414), so a PR that changes `pubspec.yaml` — a constraint, a new package, a ui_kit `ref:` — must commit the lock that goes with it, or CI's setup step fails. Upgrading packages is a PR of its own whose diff is the lock; never fold a `pub upgrade` into an unrelated change, and resolve under fvm so the SDK-pinned packages match CI.

### Running the Application
```bash
flutter run                       # Run on connected device/emulator
```

### Building
```bash
# Web build with parameters: buildNumber, force, href, cloud, picker, ca, themeSource, themeJson, themeStudio
./build_web.sh <buildNumber> <force> <href> <cloud> <picker> <ca> [themeSource] [themeJson] [themeStudio]

# Examples:
./build_web.sh 100 false "/" prod false true                           # Default theme
./build_web.sh 100 false "/" prod false true cicd '{"style":"neo"}'    # Override theme with JSON
./build_web.sh 100 false "/" prod false true network "https://..."     # Load theme from network
./build_web.sh 100 false "/" qa false true "" "" true                  # Enable theme studio
```

### Testing
```bash
# Functional unit tests (non-UI)
./run_tests.sh                   # Run tests excluding golden, loc, ui tags
./run_tests.sh <reportPath>      # Run tests with HTML report generation

# Screenshot tests (golden files)
./run_generate_loc_snapshots.sh                           # Default settings
./run_generate_loc_snapshots.sh -l "es,ja" -s "400,800"  # Specific locales/screens
./run_generate_loc_snapshots.sh -f test/path/file.dart   # Single test file

# UI widget tests
flutter test --tags ui          # Run UI-tagged tests

# Single test execution
flutter test path/to/test_file.dart
```

### Testing Structure
- **Test Data Builders**: `test/mocks/test_data/[feature]_test_data.dart` — centralized USP codegen model factories (constitution Article I Section 1.6.2).
- **Composed Scenes**: `test/mocks/test_data/scenes/[feature]_scene_data.dart` — top-level finals holding whole composed states, ready to hand to a provider override; what goldens, density tests and layout-gate cells pump a real page with. Distinct from the builders above, and named `*_scene_data.dart` rather than `*_test_data.dart` so the two cannot be confused by autocomplete: importing the wrong one yields a fixture that does not match its provider overrides, which renders `AppLoader` instead of the page.

## Vendored Artifacts
Two manifests, two update procedures. Read the relevant one **before** bumping anything it covers.

- **USP** — `tools/usp-codegen`, `web/usp_client.{js,d.ts}` and `web/usp_client_bg.wasm`, built from the linksys/usp_framework repo. See `doc/usp/vendored-artifacts.md`.
- **CanvasKit** — `web/assets/canvaskit.{js,wasm}`, hand-copied from the pinned Flutter SDK and the only CanvasKit that ever executes (`flutter_bootstrap.js` pins `canvasKitBaseUrl: "./assets/"`). See `doc/web/vendored-canvaskit.md`. The two files are version-locked to each other: copy both or neither.

## Flutter SDK Pin
**3.47.2**, and `test/web/canvaskit_variant_test.dart` asserts every copy of that number agrees. Three of them decide behaviour — `.fvmrc` (local), `flutter-version:` in `.github/actions/setup/action.yml` (CI), and the test's own constants — and two are prose that goes stale silently, so the test greps them too: **this paragraph** and the header comment in `build_web.sh`. The literal `3.47.2` above is therefore load-bearing; editing it without editing the test is a red suite, which is the intended way to find out.

A sixth check is conditional rather than declared: when the SDK's bin/cache/flutter.version.json is readable, the test also compares the **running** SDK's version and engineRevision against the pin. That one is diagnosing your shell, not the repo — a failure there means you invoked an unpinned flutter, so re-run under fvm rather than re-vendoring anything.

Moving the pin means re-vendoring CanvasKit and touching all of the above — see the update procedure in `doc/web/vendored-canvaskit.md`.

All three digits, including the hotfix. Every 3.47 hotfix ships a different engine and a different `canvaskit.wasm`, so a `3.47` pin drifts across CanvasKit versions while looking pinned; the guard test rejects a version that is not major.minor.patch.

Use `fvm flutter` / `fvm dart` explicitly for anything whose result you intend to trust. A bare flutter runs whatever SDK is on PATH, which is not necessarily the pinned one — and if a shell alias is what makes bare flutter work interactively, that alias does not survive into xargs or any non-interactive shell, so the command silently runs a different SDK and reports a confidently wrong verdict. `run_tests.sh` and `build_web.sh` already resolve this themselves.
