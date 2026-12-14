# Development

This guide explains how to work in the OpenClipy repository.

> **Current state:** the application is implemented through privacy, performance,
> accessibility, QA and UI polish. Local compile checks, QA/privacy/performance
> harnesses and an unsigned DMG pass on **macOS 13.7.8 Intel**. **Xcode is not
> installed on the development machine**, so `xcodebuild` and XCTest have not run.
> macOS 10.13 runtime compatibility is configured but **not validated**.
>
> Read [`../Agents.md`](../Agents.md) first; it is the authoritative rulebook for
> compatibility, privacy, data handling and API availability.

## Prerequisites

| Tool | Purpose | Notes |
|---|---|---|
| macOS | Host OS | Intel for the current target |
| Xcode | `xcodebuild`, XCTest, SDKs | Required for archive/test workflows; must support the 10.13 target |
| Command Line Tools | `swiftc`, `git`, `python3` | Sufficient for the unsigned package and compatibility checks |
| `python3` | Parses `xcodebuild -list -json`; link checks | Ships with the tools |
| `hdiutil`, `codesign` | Local DMG packaging | Included with macOS |
| SwiftLint | Optional linting | Not required to build |

### Xcode version

Only some Xcode releases can target macOS 10.13:

| Xcode | Runs on | macOS deployment targets |
|---|---|---|
| 14.3.1 | Ventura 13.x | 10.13–13.3 |
| 15.2 | Ventura 13.5 – Sonoma 14.x | 10.13–14.2 |
| 15.4 | Sonoma 14.x | 10.13–14.5 |
| **16.4** | Sonoma 14.5 – Tahoe 26.1 | **10.13–15 (newest that supports 10.13)** |
| 26.x / 27.x | Sequoia 15.6+ | 11+ / 12+ — **cannot target 10.13** |

CI is configured for **`macos-15-intel` with Xcode 16.4**. See
[`COMPATIBILITY_MATRIX.md`](COMPATIBILITY_MATRIX.md) and TDR-013.

Check your environment:

```bash
sw_vers
xcode-select -p
xcodebuild -version || echo "Xcode not installed"
swift --version
```

If `xcodebuild` reports that the active directory is a Command Line Tools
instance:

```bash
sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
```

## Repository layout

| Path | Contents |
|---|---|
| `OpenClipy.xcodeproj` | Project and shared scheme `OpenClipy` |
| `OpenClipy/App/` | Entry point, app delegate, coordinator, menu bar, environment |
| `OpenClipy/Clipboard/` | Models, reader/monitor/writer, processing, paste, sensitivity |
| `OpenClipy/History/` | History service, capture pipeline, retention |
| `OpenClipy/Storage/` | SQLite, migrations, repository, attachments, maintenance |
| `OpenClipy/Organization/` | Categories, collections, tags, organization service |
| `OpenClipy/Search/` | Query/filter model, matcher, search service |
| `OpenClipy/Hotkeys/` | Carbon registrar, shortcut service, recorder button |
| `OpenClipy/UI/Popup` | Quick popup panel, controller, layout, formatting |
| `OpenClipy/UI/Manager` | Manager window, sidebar, list/grid, detail, thumbnails |
| `OpenClipy/UI/Settings` | Settings window and controls |
| `OpenClipy/UI/Components` | Shared controls such as the shortcut recorder |
| `OpenClipy/Support/` | Configuration, preferences, settings, logging, errors, events |
| `OpenClipy/Resources/` | `Info.plist` |
| `OpenClipyTests/UnitTests/` | Deterministic unit tests (41 files) |
| `OpenClipyTests/IntegrationTests/` | Hosted/integration tests (17 files) |
| `docs/` | Specifications, guides, decisions, QA and release docs |
| `scripts/` | Build, test, compatibility and packaging scripts |
| `.github/` | Issue templates, PR template, workflows |

## Targets and scheme

| Target | Type | Product | Notes |
|---|---|---|---|
| `OpenClipy` | Application | `OpenClipy.app` | Menu-bar agent, no storyboard |
| `OpenClipyTests` | Unit test bundle | `OpenClipyTests.xctest` | Hosted in the app |
| `OpenClipyIntegrationTests` | Unit test bundle | `OpenClipyIntegrationTests.xctest` | Hosted; checks bundle metadata |

The shared scheme `OpenClipy` builds the app and runs both test bundles.

## Build and run

```bash
./scripts/check-compatibility.sh   # 10.13 target + banned APIs + type-check
./scripts/build.sh                 # xcodebuild Debug
./scripts/build.sh --configuration Release
./scripts/test.sh                  # both test bundles
./scripts/package.sh --unsigned    # local DMG without Xcode
```

In Xcode: open `OpenClipy.xcodeproj`, select the `OpenClipy` scheme, Run (⌘R).
The app is `LSUIElement`; it appears as “OC” in the menu bar with no Dock icon.
Use the status menu to open the manager, settings or quit.

Script exit codes:

| Code | Meaning |
|---|---|
| `0` | Success |
| `1` | Build/package/test failure |
| `2` | No Xcode project/workspace, or missing packaging tool |
| `3` | Project/scheme selection missing or ambiguous |
| `4` | Invalid usage |
| `6` | `xcodebuild` is not installed |

Without Xcode, `build.sh` and `test.sh` exit `6`. The local verification path is
`check-compatibility.sh` plus `package.sh --unsigned`; see
[`Release.md`](Release.md).

## Build settings that must not drift

| Setting | Value | Why |
|---|---|---|
| `MACOSX_DEPLOYMENT_TARGET` | `10.13` | Confirmed product requirement |
| `ARCHS` | `x86_64` | 10.13 cannot produce arm64 slices |
| `SWIFT_VERSION` | `5.0` | Swift 5 language mode; no Swift 6 concurrency mode |
| `ALWAYS_EMBED_SWIFT_STANDARD_LIBRARIES` | `YES` | Swift runtime is not in macOS before 10.14.4 |
| `LSUIElement` | `YES` (Info.plist) | Menu-bar agent |
| `CODE_SIGN_IDENTITY` | `-` (ad-hoc) | Local/CI builds; ad-hoc signing lets the app hold an Accessibility grant. Distribution signing is in `Release.md` |
| `ENABLE_HARDENED_RUNTIME` | `YES` (Release only) | Distribution requirement |
| `MARKETING_VERSION` / `CFBundleShortVersionString` | `0.1.0` | Keep in sync |
| `CURRENT_PROJECT_VERSION` / `CFBundleVersion` | `1` | Keep in sync |

CI fails if the deployment target is not 10.13. Do not raise it without an
approved decision (Q-13).

## Testing

- Unit tests live in `OpenClipyTests/UnitTests`, integration tests in
  `OpenClipyTests/IntegrationTests`.
- Both bundles are hosted in the app; do not write tests that open real user data
  or use the general pasteboard.
- Coverage: 41 unit-test files and 17 integration test files covering models,
  storage, migrations, attachments, monitoring, processing, history, search,
  categorization, organization, popup, manager, paste, restoration, advanced
  features, shortcuts, settings, privacy and accessibility.
- Run with `./scripts/test.sh` or ⌘U. **XCTest ships with Xcode**, so these tests
  cannot run with the standalone Command Line Tools.
- The local QA, privacy and performance/accessibility harnesses and prior phase
  harnesses can run without Xcode; results are recorded in
  [`QA_REPORT.md`](QA_REPORT.md). They are not committed test suites.
- New behavior needs deterministic tests. Manual integration testing is required
  for pasteboard, permissions, hotkeys, Gatekeeper and appearance changes; record
  the macOS version, hardware and steps in the pull request.

## Linting and formatting

- SwiftLint configuration: [`.swiftlint.yml`](../.swiftlint.yml). Run
  `swiftlint lint` if installed; it is not a build dependency.
- Conventions: 4-space indentation, no tabs in Swift, LF line endings, one
  trailing newline, no trailing whitespace, max line length 140 (200 hard), one
  type per file where practical, `final` on classes not designed for inheritance.
- Do not add an auto-formatter dependency without discussion.

## Branching and commits

- Branch from `main`; prefixes: `feature/`, `fix/`, `docs/`, `chore/`, `refactor/`.
- Use Conventional Commits (`feat:`, `fix:`, `docs:`, `chore:`, `ci:` …).
- Keep commits focused; do not mix formatting sweeps with behavior changes.

## Pull request flow

1. Open an issue for anything larger than a trivial fix.
2. Make the change with tests and documentation updates.
3. Run `./scripts/check-compatibility.sh`, plus `./scripts/build.sh` and
   `./scripts/test.sh` when Xcode is available.
4. Fill in the pull request template, including what you could not test.
5. Address review comments.

## Coding rules (summary)

Full rules: [`../Agents.md`](../Agents.md) §6.

- Verify macOS 10.13 availability for every production API; guard newer symbols
  with `#available` and a fallback.
- AppKit-first. No SwiftUI, Combine or Swift concurrency in the baseline.
- UI on the main thread; pasteboard/polling, image work and cleanup off-main;
  serialize database access.
- Use dynamic colors at draw time where appearance changes matter.
- Never log clipboard text, image bytes, file contents or sensitive URLs.
- No force unwraps or forced casts in production paths.
- Apple frameworks before third-party dependencies; justify any new dependency.
- No implicit behavior: no simulated paste, no Accessibility prompt and no
  clipboard overwrite without an explicit user action.

## Adding a new module

1. Add files under the appropriate `OpenClipy/` module.
2. Add them to the app target in `project.pbxproj` (or drag into Xcode). The
   project is hand-maintained; use fresh unique 24-character object IDs and
   `plutil -lint` after editing.
3. Keep protocols at service/adaptor boundaries so logic is testable.
4. Add tests and update this document if the workflow changes.

## Decision records

Consequential decisions go in [`decisions/`](decisions/) as numbered records per
[`Architecture.md`](Architecture.md) §18. Receive owner approval before marking a
decision *Accepted*. Open questions live in
[`OPEN_QUESTIONS.md`](OPEN_QUESTIONS.md) and [`../Agents.md`](../Agents.md) §12 —
do not settle one implicitly in code.

## CI behavior

Workflows run on pull requests and pushes to `main`:

- `build.yml` selects Xcode 16.4, runs `check-compatibility.sh`, validates the
  deployment target and builds.
- `tests.yml` selects Xcode 16.4, runs the compatibility checks and both XCTest
  bundles.
- `release.yml` is manual (`workflow_dispatch`) and produces the **unsigned**
  local-verification DMG as an artifact. It is not a public release.

Both build/test workflows run on `macos-15-intel` with Xcode 16.4 (TDR-013).
**These workflows have not been executed in the local environment.** If the
runner image or Xcode path changes, re-validate 10.13 target support.

## Release and packaging

See [`Release.md`](Release.md). The local unsigned artifact is
`build/dist/OpenClipy-0.1.0-unsigned.dmg`; signed/notarized distribution requires
a Developer ID certificate and is not configured.

## Data and privacy during development

- Use synthetic clipboard content while testing. Never capture real passwords or
  personal data into fixtures, screenshots, issues or commits.
- Log identifiers and outcomes, not payloads.
- To reset local data, delete
  `~/Library/Application Support/org.openclipy.OpenClipy/` — never commit it.
- Never commit certificates, provisioning profiles, keychain passwords, `.env`
  files or notarization credentials.
