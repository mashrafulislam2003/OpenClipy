# Security Policy

OpenClipy is a clipboard manager. It is designed to hold sensitive content —
passwords, personal data and confidential work material — on the local Mac only.

## Supported versions

| Version | Supported |
|---|---|
| None released | No |

The project is pre-alpha and has no published releases, signed builds or update
channel. There is nothing to patch or support yet. This table will be replaced
when the first release exists.

## Reporting a vulnerability

**Do not open a public issue for security problems.**

The project owner must enable GitHub's private vulnerability reporting for this
repository (Settings → Security → Advisories). Once enabled, report through
**Security → Advisories → Report a vulnerability**.

If private reporting is not yet available, open a minimal public issue that says
only "I would like to report a security issue — please provide a private
channel", without technical details, reproduction steps or affected data.

No private security email address is published at this time. Do not send reports
to addresses you find elsewhere; they are not guaranteed to be monitored.

## What to include

- Affected area (clipboard capture, storage, search, hotkey handling, UI).
- macOS version(s) and hardware architecture (Intel or Apple Silicon).
- How the build was obtained (source build, once possible).
- Reproduction steps.
- Impact assessment: what an attacker could read, write or infer.
- Whether the issue requires local access, a malicious app, or user interaction.

## Do not include in a report

- Clipboard payloads, credentials, personal data or database file contents.
- Full paths containing your username or other identifying information.
- Screen recordings of sensitive material.

Redact or synthesise examples. A report should never reproduce the population of
someone else's clipboard history.

## Scope

In scope once implemented:

- Unauthorized exfiltration of clipboard history, including any network path.
- Clipboard content appearing in logs, crash reports or diagnostics.
- Storage location or file-permission flaws that expose history to other users
  or processes.
- Migration or attachment-handling bugs that destroy or corrupt user data.
- Hotkey handling that silently captures or overwrites clipboard content.

Out of scope for now:

- Missing features (for example, app exclusions or pause controls) that are
  documented as planned; use a feature request instead.
- Claims that heuristic sensitive-content detection misses a specific secret —
  perfect detection was never promised.
- Issues in unreleased, unbuildable code paths that cannot be reproduced.
- Dependency vulnerabilities with no reachable path in OpenClipy.

## Handling

Reports are reviewed on a best-effort basis. There is **no guaranteed response
time or disclosure timeline**; this policy does not create a service commitment.
Please give the maintainer reasonable time to investigate before any public
disclosure. Credit will be offered in the changelog if you would like it.

## Privacy posture

- Core functionality must not require a network connection.
- Clipboard content must never leave the device.
- No telemetry or crash payload may contain clipboard data.
- See [`docs/Architecture.md`](docs/Architecture.md) §14 and §34, the detailed
  [`docs/PRIVACY.md`](docs/PRIVACY.md), and
  [`docs/SECURITY_TEST_RESULTS.md`](docs/SECURITY_TEST_RESULTS.md) for tested
  protections and known gaps.
- Local data is protected with owner-only directory permissions (`0700`) and
  file permissions (`0600`). Database encryption is not implemented.
