# Security Test Results — Privacy Phase

**Date:** 2026-12-12
**Scope:** local privacy protections implemented through Phase 18
**Environment:** macOS 13.7.8 (Intel), Command Line Tools Swift 5.8.1,
deployment target 10.13
**Verdict:** protections are implemented and exercised locally; the build has
**not** been tested on macOS 10.13 and this is **not** an independent audit.

## What was executed

| Check | Method | Result |
|---|---|---|
| Always-ignored pasteboard types | Runtime harness with real pipeline | Pass |
| Sensitive text filtering | Runtime harness with password/private-key/AWS/bearer samples | Pass |
| Ordinary text still captured | Runtime harness | Pass |
| No clipboard payload in logs | Runtime harness inspecting all log events | Pass |
| Storage directories `0700` | Runtime filesystem check | Pass |
| Database `0600` | Runtime filesystem check | Pass |
| Attachment files `0600` | Runtime filesystem check | Pass |
| Clear history removes entries and attachments | Runtime harness | Pass |
| Pause/resume state persists | Runtime harness through `SettingsService` | Pass |
| No network APIs in source | Static grep for URLSession/NSURLConnection/NWConnection/Socket | Pass (none found) |
| Sensitive detector unit cases | `SensitiveContentDetectorTests` | Written, not executed locally |
| Privacy pipeline cases | `PrivacyPipelineTests` | Written, not executed locally |
| Settings privacy toggle | `SettingsServiceTests` | Written, not executed locally |

Harness summary: 25 checks passed at runtime against the compiled source.

## Not executed / gaps

1. **macOS 10.13 runtime.** No 10.13 hardware or VM is available. File
   permissions, pasteboard types and SQLite behavior are unverified there.
2. **XCTest.** Xcode is not installed, so the automated test suites cannot run in
   this environment; test files parse and compile-check only indirectly.
3. **External volumes.** POSIX permission calls are best-effort on filesystems
   that do not support them; behavior was not tested.
4. **Backups and snapshots.** Time Machine and APFS snapshots may contain
   plaintext history; no mitigation is implemented.
5. **Database encryption.** Not implemented (Q-08).
6. **Secret detection quality.** Heuristics were tested with representative
   samples only. False-positive/negative rates are not measured; detection is
   best-effort and documented as such.
7. **Pasteboard timing.** Copies made and replaced between polls may be missed.
8. **Malware/same-user access.** File permissions do not defend against a process
   running as the same user.
9. **Notarization and hardened runtime.** Distribution signing is pending (Q-11);
   no signed/notarized build was inspected.

## Manual tests still required before release

- Verify permissions on a clean 10.13 install and on an external volume.
- Copy from common password managers and confirm nothing is captured.
- Confirm pause/resume from the menu bar and Settings while copying.
- Confirm Clear History removes files from `Attachments/`.
- Inspect `log stream` during capture for any payload leakage.
- Verify no outbound connections with a network monitor.
- Test secure-input behavior around the paste action.

## Evidence handling

- Logs from tests contain no clipboard payloads by design; harness output includes
  messages only.
- No real user clipboard content was used for testing; synthetic strings were
  used.

## Related

- [`PRIVACY.md`](PRIVACY.md)
- [`../SECURITY.md`](../SECURITY.md)
- [`Architecture.md`](Architecture.md) §34
