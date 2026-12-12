# Contributing to OpenClipy

Thanks for your interest. OpenClipy is a pre-release native macOS clipboard
manager released under the [MIT License](LICENSE). The application is implemented
and exercised locally, but there is no signed public release yet and several
compatibility and accessibility checks are still outstanding.

Read [`Agents.md`](Agents.md) first. It is the authoritative engineering rulebook
for compatibility, privacy, data integrity and explicit behavior.

## Before you start

1. Read [`docs/Architecture.md`](docs/Architecture.md) and
   [`docs/Design.md`](docs/Design.md).
2. Check the open product decisions in [`Agents.md`](Agents.md) §12 and
   [`docs/Architecture.md`](docs/Architecture.md) §17. If your change depends on
   one, open an issue instead of picking an answer.
3. Search existing issues, then use the bug, feature or question template.
4. Security issues go through [`SECURITY.md`](SECURITY.md), never a public issue.

## Licensing of contributions

By submitting a pull request you agree that your contribution is licensed under
the project’s MIT License. Do not copy code, assets or text that you cannot
license under those terms. There is no separate CLA.

## Development environment

Prerequisites, toolchain constraints and build settings are detailed in
[`docs/Development.md`](docs/Development.md). Common problems are covered in
[`docs/Troubleshooting.md`](docs/Troubleshooting.md).

```bash
./scripts/check-compatibility.sh   # 10.13 target + banned APIs + type-check
./scripts/build.sh                 # requires Xcode
./scripts/test.sh                  # requires Xcode
./scripts/package.sh --unsigned    # local unsigned DMG (no Xcode required)
```

XCTest cannot run with the standalone Command Line Tools; Xcode is required.
State clearly which checks you ran and which you could not run.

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
- Fill in the template, including what you tested and what you could not test.
- Update documentation and tests. If tests are missing, explain why.
- Do not commit build output, `DerivedData`, `build/`, DMGs, `.DS_Store` or
  user-specific Xcode state.
- Do not commit certificates, provisioning profiles, private keys, `.env` files or
  notarization credentials.
- Do not push directly to `main`; open a pull request.
- Reviews are best-effort; there is no guaranteed review timeline.
- Do not bump versions, create tags, publish releases or edit release sections in
  `CHANGELOG.md`; maintainers handle releases.

## Coding guidelines

The full rules live in [`Agents.md`](Agents.md) §6. Essentials:

- **Compatibility:** verify every production API against the macOS 10.13
  deployment target and guard newer APIs with `#available` plus a fallback.
- **AppKit-first:** do not make SwiftUI a dependency for core functionality.
- **Concurrency:** use GCD, `OperationQueue`, notifications and completion
  handlers in the baseline; do not introduce APIs that require newer runtimes.
- **Threading:** UI on the main thread; pasteboard polling, image work, hashing
  and cleanup off the main thread; serialize database access.
- **Appearance:** use semantic colors and fonts, and draw with dynamic colors
  rather than caching `CGColor` values that do not update on appearance changes.
- **Privacy:** never log clipboard text, image bytes, file contents or sensitive
  URLs. No clipboard content in diagnostics, committed fixtures, issues or PRs.
- **Safety:** avoid force unwraps and forced casts in production paths.
- **Dependencies:** Apple frameworks first. A third-party dependency needs a
  documented justification, maintenance review, license review and compatibility
  assessment.
- **Explicit behavior:** never simulate paste, request Accessibility access or
  overwrite the clipboard without a clear, user-initiated action.

## Tests

- Add unit tests for deterministic logic: type detection, normalization,
  deduplication, ordering, retention boundaries, migrations, classification,
  search ranking and organization operations.
- Manual integration testing is expected for real pasteboard behavior, hotkeys,
  Gatekeeper and cross-app paste. Describe the macOS version, architecture and
  steps in the pull request.
- Tests must not depend on the user's live pasteboard in CI. Use a private named
  pasteboard or isolate the test.
- Run `./scripts/check-compatibility.sh` for API and deployment-target changes.
- A behavior change without tests must explain the gap.

## Documentation and decisions

- Keep `README.md` and `docs/` in sync with structural or behavioral changes.
- Consequential architecture decisions belong in `docs/decisions/` as numbered
  records. Include context, decision, alternatives, consequences, compatibility
  impact and status. Mark a decision *Accepted* only after owner approval.
- Release and packaging changes should update [`docs/Release.md`](docs/Release.md).

## Reporting problems

- Security: [`SECURITY.md`](SECURITY.md). Do not open a public issue with exploit
  details.
- Bugs, features and questions: use the issue templates.
- General help: [`SUPPORT.md`](SUPPORT.md).

## Code of Conduct

All participation is governed by [`CODE_OF_CONDUCT.md`](CODE_OF_CONDUCT.md).
