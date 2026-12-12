# Security and repository audit — Phase 24

**Date:** 2026-12-12
**Scope:** repository contents, release configuration and CI after Phase 24–25
**Verdict:** no credentials, certificates or environment files are tracked. The
remaining risks are documented below; this is not an independent audit.

## 1. Tracked-file audit

| Check | Result |
|---|---|
| Certificates/private keys (`.p12`, `.cer`, `.pem`, `.key`) | None tracked |
| Provisioning profiles | None tracked |
| `.env` or environment dumps | None tracked |
| Build output (`build/`, DMGs, `.app`, DerivedData) | Ignored by `.gitignore` |
| Agent/editor state (`.commandcode/`, `.idea/`, `.vscode/`) | Ignored |
| Unnecessary placeholders | `.gitkeep` files removed; empty `FUNDING.yml` removed |
| License | MIT license text present |
| Test fixtures with token-shaped samples | Fragmented strings; no live credentials |

Verification commands:

```bash
git ls-files | grep -Ei '\.(p12|cer|pem|key|env|mobileprovision|provisionprofile)$'
git grep -nE 'BEGIN (RSA |EC |OPENSSH )?PRIVATE KEY|ghp_[A-Za-z0-9]{30,}|xox[baprs]-'
```

The second command may match detector regexes and split test fixtures; it must not
match a usable credential. No secret-scanning bypass or unblock was used for the
final push: the synthetic Slack sample was rewritten into fragments.

## 2. Application security posture

| Area | Finding |
|---|---|
| Network | No `URLSession`, `NSURLConnection`, sockets or networking frameworks in app sources |
| Logging | Typed `LogEvent` values only; no payload strings; harness asserts secrets never appear in events |
| Storage permissions | `0700` directories, `0600` database/WAL/attachments; applied in code and tested |
| Database encryption | **Not implemented**; backups and snapshots may contain plaintext history |
| Sensitive content | Heuristic filtering plus always-ignored concealed/transient types; documented as best-effort |
| Deletion | Logical file/database deletion only; no secure-erase guarantee |
| Permissions | Accessibility requested only for explicit auto-paste; no screen recording or Full Disk Access |
| Clipboard exclusions | Bundle identifiers and content types enforced before capture |
| Paste simulation | Only on explicit user action |
| Release artifact | Ad-hoc signed only, not notarized; Gatekeeper rejects it |

## 3. Release and CI configuration

- `scripts/package.sh` never embeds credentials and refuses to run without the
  required local tools.
- `docs/Release.md` documents Developer ID signing and notarization but commits no
  keys. CI signing is not configured because no certificate exists.
- Workflows request `contents: read` only.
- The manual package workflow uploads an **unsigned** artifact for 14 days; it does
  not create a GitHub Release.
- No third-party dependencies or package managers are used in the app.

## 4. Recommended GitHub settings (owner action)

These cannot be verified from the repository and should be enabled by the owner:

1. Private vulnerability reporting (Security → Advisories).
2. Secret scanning and push protection for the repository.
3. Branch protection for `main`: require pull requests, review and status checks.
4. Dependabot alerts (no app dependencies, but workflow actions are versioned).
5. Two-factor authentication for maintainers; signed release tags.
6. Restrict who can publish releases and upload signed artifacts.
7. Verify the first CI run on `macos-15-intel` and the `Xcode_16.4.app` path.

## 5. Residual risks

- Same-user malware can read the database and pasteboard; file permissions do not
  defend against it.
- Backups and APFS/Time Machine snapshots may retain history.
- Heuristic secret detection has false positives and false negatives.
- No database encryption or locked vault.
- The unsigned artifact can be tampered with; only published checksums and a
  future Developer ID/notarized build mitigate distribution tampering.
- CI and XCTest have not run; release verification is incomplete.
- macOS 10.13 and clean-machine installation are unvalidated.

## 6. Actions completed

- App and test sources do not transmit clipboard content.
- Secrets removed from history before the first successful push; no bypass used.
- Build artifacts and local state ignored.
- License added (MIT, owner-approved).
- Release/signing documentation separates unsigned local verification from the
  future signed distribution.
- Placeholder files that no longer served a purpose were removed.

## 7. Remaining release blockers

1. Developer ID certificate, signing and notarization.
2. Executed CI (build + XCTest) and a clean-machine install test.
3. macOS 10.13 runtime validation or a revised compatibility claim.
4. VoiceOver/keyboard audit.
5. Public-release approval from the owner.

See [`SECURITY_TEST_RESULTS.md`](SECURITY_TEST_RESULTS.md),
[`QA_REPORT.md`](QA_REPORT.md), [`PRIVACY.md`](PRIVACY.md) and
[`Release.md`](Release.md).
