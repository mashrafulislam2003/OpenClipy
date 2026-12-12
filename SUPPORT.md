# Support

OpenClipy is pre-alpha. There is no downloadable build, no release channel and no
user-facing installation support yet. Most "it doesn't work" reports currently
mean one of two things: the app has not been built, or the Xcode project does not
exist yet. See [`docs/Installation.md`](docs/Installation.md).

## Where to ask

| Need | Where |
|---|---|
| Bug in the repository, docs, scripts or CI | Open an issue using the **Bug report** template |
| Idea for a feature or product behavior | Open an issue using the **Feature request** template |
| Usage or design question | Open an issue using the **Question** template |
| Security vulnerability | Follow [`SECURITY.md`](SECURITY.md) — never a public issue |
| Contribution workflow | Read [`CONTRIBUTING.md`](CONTRIBUTING.md) |

GitHub Discussions is **not enabled yet**. Until it is, questions belong in the
issue tracker using the question template. If Discussions is enabled later, this
document will be updated.

There is no email support, no private messaging support and no guaranteed
response time. Replies are best-effort from maintainers and contributors.

## Before opening an issue

1. Search existing issues — including closed ones.
2. Read [`docs/Troubleshooting.md`](docs/Troubleshooting.md) for development and
   compatibility problems.
3. Confirm the problem is in this repository, not in Xcode, macOS or a
   third-party tool.
4. Reduce the report to a minimal, repeatable case.

## What to include

- macOS version (`sw_vers`) and hardware architecture (Intel or Apple Silicon).
- Xcode version (`xcodebuild -version`) and Swift version (`swift --version`).
- How you ran things: `scripts/build.sh`, `scripts/test.sh`, or Xcode directly.
- The exact command and its full output, redacted of personal paths.
- What you expected and what happened.

## Privacy reminder

A clipboard manager deals with sensitive data. Do **not** paste clipboard
contents, database files, screenshots of personal material or credentials into an
issue. Reproduce with synthetic text such as `example text` instead.

## Scope of support

- The project does not yet promise support for any macOS release, including
  macOS 10.13. Compatibility is an engineering target that has not been validated.
- Older Intel hardware, Apple Silicon and future macOS releases are untested.
- Commercial support is not offered.

## Reporting something sensitive

If the issue involves exposure of clipboard data or any security weakness, stop
and use [`SECURITY.md`](SECURITY.md) instead of the public tracker.
