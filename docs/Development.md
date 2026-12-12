# Development

This guide explains how to work in the OpenClipy repository.

> **Current state:** documentation, tooling and folder structure only. There is no
> Xcode project, no application code and no test target. `scripts/build.sh` and
> `scripts/test.sh` detect this and exit with a clear message.

Read [`../Agents.md`](../Agents.md) before contributing. It is the authoritative
rulebook for compatibility, privacy, data handling and API availability.

## Prerequisites

| Tool | Purpose | Notes |
|---|---|---|
| macOS | Host OS | Development happens on macOS |
| Xcode + Command Line Tools | `xcodebuild`, `swift`, `xcodebuild -list` | Version must still be able to target macOS 10.13 — **undetermined** |
| `git` | Version control | Provided by the Command Line Tools |
| `python3` | Parses `xcodebuild -list -json` in the scripts | Ships with the Command Line Tools |
| SwiftLint | Linting (optional) | Not required to build; homebrew formula is the usual source |

Check your environment:

```bash
sw_vers
xcodebuild -version
swift --version
```

If your Xcode refuses a macOS 10.13 deployment target, the toolchain — not the
project — is the problem. See [`Troubleshooting.md`](Troubleshooting.md).

## Repository layout

| Path | Contents |
|---|---|
| `OpenClipy/` | Application sources, split by module (App, Clipboard, History, Organization, Search, Storage, Hotkeys, UI, Support, Resources) |
| `OpenClipyTests/` | `UnitTests/` and `IntegrationTests/` |
| `docs/` | Specifications, roadmap, guides and decision records |
| `scripts/` | `build.sh`, `test.sh` |
| `.github/` | Issue templates, pull request template, workflows, funding config |

Module folders contain a `.gitkeep` placeholder. Do not add empty "example" source
files to make folders appear populated; add code when it is real.

## Scripts

Both scripts resolve the repository root, detect a workspace or project, detect
schemes, print the exact `xcodebuild` invocation, then run it.

```bash
./scripts/build.sh --help
./scripts/build.sh                          # Debug build, first detected scheme
./scripts/build.sh --configuration Release
./scripts/build.sh --scheme OpenClipy --clean
./scripts/test.sh --scheme OpenClipyTests
```

`PROJECT_PATH` and `SCHEME` environment variables are also honoured.

Exit codes are uniform:

| Code | Meaning |
|---|---|
| `0` | Success |
| `1` | `xcodebuild` failure (build or tests failed) |
| `2` | No Xcode project or workspace found |
| `3` | Project/scheme selection missing or ambiguous |
| `4` | `test.sh` only: no test target or no testable scheme |
| `5` | `test.sh` only: invalid usage |

`build.sh` also exits `4` for invalid usage.

Current expected behaviour until a project exists:

```text
$ ./scripts/build.sh
error: no Xcode project or workspace found under /path/to/OpenClipy.
…
```

## Adding the Xcode project (next step, not done yet)

When the project is created:

1. Add `OpenClipy.xcodeproj` (or a workspace) at the repository root or one level
   below, commit it, and share the scheme(s).
2. Set `MACOSX_DEPLOYMENT_TARGET = 10.13` at project level or in an `.xcconfig`
   so the `Validate deployment target` CI step passes.
3. Add `OpenClipyTests` under `OpenClipyTests/` and give the scheme a Test action
   with the test target attached.
4. Keep `build/` and `DerivedData/` out of Git — both are ignored.
5. Revisit the pinned CI runner and Xcode version in
   `.github/workflows/*.yml`. The current `macos-13` pin is a placeholder choice
   for Intel compatibility and must be re-validated.

## Branching and commits

- Branch from `main`. Add a remote branch only through a pull request.
- Prefixes: `feature/`, `fix/`, `docs/`, `chore/`, `refactor/`.
- Use Conventional Commits (`feat:`, `fix:`, `docs:`, `chore:`, `ci:`, …).
- Keep commits focused and reviewable; do not mix formatting sweeps with behavior
  changes.

## Pull request flow

1. Open an issue for anything larger than a trivial fix.
2. Make the change with tests and documentation updates.
3. Run `swiftlint lint` if installed, plus `scripts/build.sh` and
   `scripts/test.sh` once they can run.
4. Fill in the pull request template, including what you could not test.
5. Address review comments; squash-merge is the maintainers' choice.

## Coding rules (summary)

Full rules: [`../Agents.md`](../Agents.md) §6.

- Verify macOS 10.13 availability for every production API; guard newer symbols
  with `#available` and a fallback.
- AppKit-first. No SwiftUI dependency for core functionality.
- Use GCD, `OperationQueue`, notifications and completion handlers. Do not adopt
  APIs that require newer OS runtimes.
- Main thread: UI only. Pasteboard polling, image work, hashing, indexing and
  cleanup run off the main thread. Database access is serialized.
- Never log clipboard text, image bytes, file contents or sensitive URLs.
- No force unwraps or forced casts in production paths.
- Apple frameworks before third-party dependencies; justify any new dependency.
- No implicit behavior: no simulated paste, no Accessibility prompt, no clipboard
  overwrite without an explicit user action.

## Testing expectations

- Unit-test deterministic logic: type detection, normalization, deduplication,
  ordering, retention boundaries, migrations, classification, tags/collections.
- Manual integration testing is required for real pasteboard behavior, cross-app
  paste and hotkeys. Record macOS version and hardware in the pull request.
- Do not write tests that depend on the developer's live pasteboard or on
  clipboard contents; use synthetic fixtures.
- Tests must not write into the user's Application Support directory.

## Decision records

Consequential decisions go in [`decisions/`](decisions/) as numbered records,
per [`Architecture.md`](Architecture.md) §18:

```text
docs/decisions/
├── 0001-native-appkit.md
├── 0002-local-sqlite-storage.md
└── ...
```

Each record covers context, decision, alternatives, consequences, compatibility
impact and status. Only mark a decision *Accepted* after owner approval. Open
questions are listed in [`../Agents.md`](../Agents.md) §12 and
[`Architecture.md`](Architecture.md) §17 — do not settle one implicitly in code.

## CI behavior

Workflows run on pull requests and pushes to `main`:

- `build.yml` checks out the repository, prints toolchain versions, detects an
  Xcode project, validates `MACOSX_DEPLOYMENT_TARGET`, and builds.
- `tests.yml` detects a project and a test target, then runs the suite.

With no project, both emit a skip notice and a job summary saying nothing was
built or tested. That is expected. A skipped workflow is **not** evidence that
the app builds or that macOS 10.13 works.

## Data and privacy during development

- Use synthetic clipboard content while testing. Never capture real passwords or
  personal data into fixtures, screenshots, issues or commits.
- Log identifiers and outcomes, not payloads.
- If you need to reset local data, delete the OpenClipy folder under
  `~/Library/Application Support/` — never commit it.
