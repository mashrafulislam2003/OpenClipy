# Development

This guide explains how to work in the OpenClipy repository.

> **Current state (Phase 04):** a native AppKit Xcode project exists with an app
> target and two hosted test targets. The app is a menu-bar agent (`LSUIElement`)
> with a placeholder manager window, plus the core foundation: clipboard and
> history models, service protocols, configuration, a payload-safe logger, an
> error model and an in-process event bus. **No clipboard capture, storage, search,
> hotkeys or real UI is implemented yet.**
>
> The development machine used for this repository currently has **no Xcode
> installed** (Command Line Tools only), so `xcodebuild` is unavailable locally.
> See "Build and run" below.

Read [`../Agents.md`](../Agents.md) before contributing. It is the authoritative
rulebook for compatibility, privacy, data handling and API availability.
Architecture decisions are in [`TECH_DECISIONS.md`](TECH_DECISIONS.md) and
[`ARCHITECTURE_RECOMMENDATION.md`](ARCHITECTURE_RECOMMENDATION.md).

## Prerequisites

| Tool | Purpose | Notes |
|---|---|---|
| macOS | Host OS | Intel or Apple Silicon |
| Xcode | `xcodebuild`, XCTest, SDKs | Required to build. Version must support a macOS 10.13 deployment target |
| Command Line Tools | `swift`, `git`, `python3` | Installed with Xcode or standalone |
| `python3` | Parses `xcodebuild -list -json` in the scripts | Ships with the tools |
| SwiftLint | Linting (optional) | Not required to build |

### Xcode version

Only some Xcode releases can target macOS 10.13:

| Xcode | Runs on | macOS deployment targets |
|---|---|---|
| 14.3.1 | Ventura 13.x | 10.13–13.3 |
| 15.2 | Ventura 13.5 – Sonoma 14.x | 10.13–14.2 |
| 15.4 | Sonoma 14.x | 10.13–14.5 |
| **16.4** | Sonoma 14.5 – Tahoe 26.1 | **10.13–15 (newest that supports 10.13)** |
| 26.x / 27.x | Sequoia 15.6+ | 11+ / 12+ — **cannot target 10.13** |

On the current development machine (macOS 13.7.8 Ventura) the newest installable
release is **Xcode 15.2**. CI uses **Xcode 16.4** on `macos-15-intel`.
See [`COMPATIBILITY_MATRIX.md`](COMPATIBILITY_MATRIX.md).

Check your environment:

```bash
sw_vers
xcode-select -p
xcodebuild -version || echo "Xcode not installed"
swift --version
```

If `xcodebuild` fails with *"requires Xcode, but active developer directory … is a
command line tools instance"*, install Xcode and run:

```bash
sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
```

## Repository layout

| Path | Contents |
|---|---|
| `OpenClipy.xcodeproj` | Project, shared scheme `OpenClipy` |
| `OpenClipy/App/` | Entry point, app delegate, coordinator, menu bar |
| `OpenClipy/UI/Manager/` | Manager window, categories, selection, grid items, thumbnail cache |
| `OpenClipy/Support/` | `AppInfo` (bundle metadata) |
| `OpenClipy/Resources/` | `Info.plist` |
| `OpenClipy/Clipboard/` | Content types and models, pasteboard reader, change-count monitor, fingerprint, type detection, format processors, thumbnails, processing service |
| `OpenClipy/History/` | History store/service protocols, history service, retention policy and manager, capture pipeline |
| `OpenClipy/Storage/` | Storage location, SQLite connection, migrations, history repository, attachment store, maintenance, bootstrapper |
| `OpenClipy/Organization/` | System categories, classifier, collections, tags and organization service |
| `OpenClipy/Search/` | Query and filter types, matcher, search service and candidate protocol |
| `OpenClipy/Hotkeys/` | Hotkey value type, registration protocol |
| `OpenClipy/UI/Popup/` | Popup panel, controller, layout, formatting, history protocol |
| `OpenClipy/UI/Settings/`, `Components/` | Empty folders reserved for their phases |
| `OpenClipy/Support/` | Configuration, preferences, logging, errors, event bus |
| `OpenClipyTests/UnitTests/` | Fast, deterministic tests |
| `OpenClipyTests/IntegrationTests/` | Hosted tests that inspect the built app bundle |
| `docs/` | Specifications, research, guides, decisions |
| `scripts/` | `build.sh`, `test.sh` |
| `.github/` | Issue templates, PR template, workflows |

Empty module folders contain `.gitkeep` placeholders. Do not add fake source
files to populate a folder; add code when it is real.

## Targets and scheme

| Target | Type | Product | Notes |
|---|---|---|---|
| `OpenClipy` | Application | `OpenClipy.app` | Menu-bar agent, no storyboard; `main.swift` drives `NSApplication` |
| `OpenClipyTests` | Unit test bundle | `OpenClipyTests.xctest` | Hosted in the app; `@testable import OpenClipy` |
| `OpenClipyIntegrationTests` | Unit test bundle | `OpenClipyIntegrationTests.xctest` | Hosted; checks `Info.plist` build settings |

The shared scheme `OpenClipy` builds the app and runs both test bundles. The
bundle identifier `org.openclipy.OpenClipy` is **provisional** until naming
validation (Q-12) is complete.

## Build and run

```bash
./scripts/build.sh                 # Debug build via the shared scheme
./scripts/build.sh --configuration Release
./scripts/test.sh                  # both test bundles
```

In Xcode: open `OpenClipy.xcodeproj`, select the `OpenClipy` scheme, Run
(⌘R). Because the app is `LSUIElement`, it appears in the menu bar ("OC") with no
Dock icon; use the status-item menu to open the manager window or quit.

Exit codes for the scripts:

| Code | Meaning |
|---|---|
| `0` | Success |
| `1` | `xcodebuild` failure (build or tests failed) |
| `2` | No Xcode project or workspace found |
| `3` | Project/scheme selection missing or ambiguous |
| `4` | `build.sh`: invalid usage · `test.sh`: no test target/testable scheme |
| `5` | `test.sh`: invalid usage |
| `6` | `xcodebuild` is not installed |

`build.sh` also exits `4` for invalid usage.

**If Xcode is not installed**, both scripts exit `6` with installation guidance.
That is the current state on this machine. Until Xcode is installed, local
verification is limited to:

```bash
# Compile the app sources directly for the 10.13 target (no XCTest).
xcrun --sdk macosx swiftc -target x86_64-apple-macos10.13 -swift-version 5 \
  -module-name OpenClipy -o build/manual/OpenClipy \
  OpenClipy/App/*.swift OpenClipy/UI/Manager/*.swift OpenClipy/Support/*.swift
```

This compiled and launched successfully on 2026-12-12 (macOS 13.7.8, Intel), and
`vtool` reported `LC_VERSION_MIN_MACOSX 10.13` with SDK 13.3. It does **not**
validate the Xcode project or the test bundles.

## Build settings that must not drift

| Setting | Value | Why |
|---|---|---|
| `MACOSX_DEPLOYMENT_TARGET` | `10.13` | Confirmed product requirement |
| `ARCHS` | `x86_64` | 10.13 cannot produce arm64 slices |
| `SWIFT_VERSION` | `5.0` | Swift 5 language mode; no Swift 6 concurrency mode |
| `ALWAYS_EMBED_SWIFT_STANDARD_LIBRARIES` | `YES` | The Swift runtime ships with macOS only from 10.14.4 |
| `LSUIElement` | `YES` (Info.plist) | Menu-bar agent, no Dock icon |
| `CODE_SIGN_IDENTITY` | `-` (ad-hoc) | Local/CI builds without a team; distribution signing is Q-11 |
| `ENABLE_HARDENED_RUNTIME` | `YES` (Release only) | Distribution requirement |

CI fails if the deployment target is not 10.13. Do not raise it without an
approved decision (Q-13).

## Testing

- Location: `OpenClipyTests/UnitTests` and `OpenClipyTests/IntegrationTests`.
- Both bundles are hosted in the app (`TEST_HOST`/`BUNDLE_LOADER`), so
  `Bundle.main` is the built app. Do not write tests that open windows or depend
  on the developer's pasteboard.
- Current coverage: 34 unit-test files (models, retention rules, storage location, event bus, preferences, configuration, logging, errors, fingerprints, type detection, duplicate detection, monitor behaviour, format processing, thumbnails, URL/file/color parsing, orchestration, SQLite behaviour, migrations, repository CRUD, attachments, maintenance, history service, popup layout and formatting, manager categories and selection, search matching, service and candidates, categorization, organization services) and 12 integration tests (bundle configuration, pasteboard reads and writes, processing pipelines, storage lifecycle, automatic capture, popup controller, manager controller, SQLite search candidates, category pipeline, organization repository, manager organization).
- NSPasteboard tests use a private named pasteboard, never the general clipboard.
  Note that `clearContents()` — not the following write — increments
  `changeCount`. Database and attachment tests use temporary directories and
  never touch the real Application Support data. XCTest requires Xcode.
- Run with `./scripts/test.sh` or ⌘U. XCTest ships with Xcode; it is not part of
  the standalone Command Line Tools, so tests cannot run without Xcode.
- New behavior requires tests for deterministic logic. Manual integration testing
  is required for pasteboard, permissions and hotkeys (later phases) and must
  record macOS version and hardware in the pull request.

## Linting and formatting

- SwiftLint configuration: [`.swiftlint.yml`](../.swiftlint.yml). Run
  `swiftlint lint` if installed; it is not a build dependency.
- Formatting conventions (enforced by review, mirrored by `.editorconfig`):
  4-space indentation, no tabs in Swift, LF line endings, one trailing newline,
  no trailing whitespace, max line length 140 (200 hard), one type per file where
  practical, `final` on classes not designed for inheritance.
- Do not introduce an auto-formatter dependency for this phase. If the team later
  adopts SwiftFormat, commit its configuration with the change.

## Branching and commits

- Branch from `main`. Add a remote branch only through a pull request.
- Prefixes: `feature/`, `fix/`, `docs/`, `chore/`, `refactor/`.
- Use Conventional Commits (`feat:`, `fix:`, `docs:`, `chore:`, `ci:`, …).
- Keep commits focused; do not mix formatting sweeps with behavior changes.

## Pull request flow

1. Open an issue for anything larger than a trivial fix.
2. Make the change with tests and documentation updates.
3. Run `swiftlint lint` if installed, plus `./scripts/build.sh` and
   `./scripts/test.sh` when Xcode is available.
4. Fill in the pull request template, including what you could not test.
5. Address review comments; squash-merge is the maintainers' choice.

## Coding rules (summary)

Full rules: [`../Agents.md`](../Agents.md) §6.

- Verify macOS 10.13 availability for every production API; guard newer symbols
  with `#available` and a fallback.
- AppKit-first. No SwiftUI, Combine or Swift concurrency in the baseline.
- Main thread: UI only. Pasteboard polling, image work, hashing, indexing and
  cleanup run off the main thread. Database access is serialized.
- Never log clipboard text, image bytes, file contents or sensitive URLs.
- No force unwraps or forced casts in production paths.
- Apple frameworks before third-party dependencies; justify any new dependency.
- No implicit behavior: no simulated paste, no Accessibility prompt, no clipboard
  overwrite without an explicit user action.

## Adding a new module

1. Add the folder and source files under the appropriate `OpenClipy/` module.
2. Add them to the `OpenClipy` target in Xcode (drag into the matching group) so
   they are part of `project.pbxproj`.
3. Keep protocols at service/adaptor boundaries so logic is testable without
   pasteboard or database access.
4. Add tests and update this document if the workflow changes.

## Decision records

Consequential decisions go in [`decisions/`](decisions/) as numbered records per
[`Architecture.md`](Architecture.md) §18. Receive owner approval before marking a
decision *Accepted*. Open questions live in
[`OPEN_QUESTIONS.md`](OPEN_QUESTIONS.md) and [`../Agents.md`](../Agents.md) §12 —
do not settle one implicitly in code.

## CI behavior

Workflows run on pull requests and pushes to `main`:

- `build.yml` prints toolchain versions, detects the project, validates
  `MACOSX_DEPLOYMENT_TARGET`, and builds.
- `tests.yml` detects a test target and runs both bundles.

**Known issue:** both workflows still pin `runs-on: macos-13`, a label GitHub no
longer provides. They must move to `macos-15-intel` with Xcode 16.4 selected
(TDR-013, pending approval). Until then CI cannot verify the project.

## Data and privacy during development

- Use synthetic clipboard content while testing. Never capture real passwords or
  personal data into fixtures, screenshots, issues or commits.
- Log identifiers and outcomes, not payloads.
- If you need to reset local data later, delete the OpenClipy folder under
  `~/Library/Application Support/` — never commit it.
