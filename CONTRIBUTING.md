# Contributing to OpenClipy

Thanks for your interest in OpenClipy. This project is in a pre-alpha state: the
repository contains specifications, documentation and tooling, but no application
code yet. That makes now a good time to improve documents, decisions and
structure — and a poor time to expect a working build.

Please read [`Agents.md`](Agents.md) first. It is the authoritative engineering
rulebook (compatibility, privacy, data integrity, explicit behavior). Product
behavior that is not yet approved must not be invented in a pull request.

## Before you start

1. Read [`docs/Architecture.md`](docs/Architecture.md) and
   [`docs/Design.md`](docs/Design.md).
2. Check the open product decisions in [`Agents.md`](Agents.md) §12 and
   [`docs/Architecture.md`](docs/Architecture.md) §17. If your change depends on
   one, open an issue to discuss it instead of picking an answer.
3. Look for an existing issue. If none exists, open one using the templates
   (`bug report`, `feature request`, `question`).
4. Note that **no license has been selected yet** (see [`LICENSE`](LICENSE)).
   Contributions cannot be accepted under clear terms until the owner approves a
   license. Open an issue before investing in substantial work.

## Development environment

Setup, prerequisites, scripts and the macOS 10.13 toolchain caveat are in
[`docs/Development.md`](docs/Development.md). Common problems are covered in
[`docs/Troubleshooting.md`](docs/Troubleshooting.md).

```bash
./scripts/build.sh
./scripts/test.sh
```

Both scripts currently exit with a clear prerequisite error because no Xcode
project exists. That is expected, not a bug.

## Branch naming

Create branches from `main`:

| Prefix | Use for |
|---|---|
| `feature/<short-description>` | New functionality |
| `fix/<short-description>` | Bug fixes |
| `docs/<short-description>` | Documentation only |
| `chore/<short-description>` | Tooling, CI, repository maintenance |
| `refactor/<short-description>` | Internal restructuring without behavior change |

Use lowercase, hyphen-separated descriptions, for example
`feature/pasteboard-change-detection`.

## Commit messages

Use [Conventional Commits](https://www.conventionalcommits.org/):

```text
<type>(<optional scope>): <short summary>

<optional body>

<optional footer>
```

Types: `feat`, `fix`, `docs`, `test`, `refactor`, `perf`, `build`, `ci`, `chore`.
Keep the summary imperative and under ~72 characters. Reference issues in the
footer (`Closes #123`). Never include clipboard contents, secrets, personal data
or machine-specific paths in a commit message.

## Pull requests

- Keep the scope focused: one concern per pull request.
- Fill in the pull request template, including what you tested and what you could
  not test.
- Update the relevant documentation and tests. If tests are missing, say why.
- Do not commit generated build output, `DerivedData`, user-specific Xcode state
  or `.DS_Store`.
- Do not push directly to `main`; open a pull request.
- Reviews are best-effort. There is no guaranteed review timeline.
- Do not bump versions, create tags or edit `CHANGELOG.md` release sections;
  maintainers handle releases.

## Coding guidelines

The full rules live in [`Agents.md`](Agents.md) §6. Essentials:

- **Compatibility:** verify every production API against the macOS 10.13
  deployment target and guard newer APIs with `#available` plus a fallback.
- **AppKit-first:** do not make SwiftUI a dependency for core functionality.
- **Concurrency:** use GCD, `OperationQueue`, notifications and completion
  handlers in the baseline; do not introduce APIs that require newer runtimes.
- **Threading:** UI on the main thread; pasteboard polling, image work, hashing,
  indexing and cleanup off the main thread; serialize database access.
- **Privacy:** never log clipboard text, image bytes, file contents or sensitive
  URLs. No clipboard content in diagnostics, tests fixtures committed to the
  repository, or error messages.
- **Safety:** avoid force unwraps and forced casts in production paths.
- **Dependencies:** Apple frameworks first. A third-party dependency needs a
  documented justification, maintenance review, license review and compatibility
  assessment.
- **Explicit behavior:** never simulate paste, request Accessibility access or
  overwrite the clipboard without a clear, user-initiated action.

## Tests

- Add unit tests for deterministic logic: type detection, normalization,
  deduplication, ordering, retention policy boundaries, migrations, classification
  and tag/collection operations.
- Manual integration testing is expected for real pasteboard behavior, hotkeys
  and cross-app paste. Describe the macOS version, hardware architecture and steps
  in the pull request.
- Tests must not depend on the user's live pasteboard in CI. Isolate or gate such
  tests.
- A pull request that changes behavior without tests must explain the gap.

## Documentation and decisions

- Keep docs in `docs/` in sync with structural or behavioral changes.
- Consequential architecture decisions belong in `docs/decisions/` as numbered
  records per [`docs/Architecture.md`](docs/Architecture.md) §18. Include context,
  decision, alternatives, consequences, compatibility impact and status. Only mark
  a decision *Accepted* after owner approval.

## Reporting problems

- Security issues: follow [`SECURITY.md`](SECURITY.md). Do not open a public
  issue with exploit details.
- Bugs, feature ideas and usage questions: use the issue templates.
- General help: see [`SUPPORT.md`](SUPPORT.md).

## Code of Conduct

All participation is governed by the [`CODE_OF_CONDUCT.md`](CODE_OF_CONDUCT.md).
