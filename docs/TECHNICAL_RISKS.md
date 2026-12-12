# Technical Risks — OpenClipy

**Document status:** Draft v0.1 — awaiting product-owner approval
**Phase:** 02 — Technical Research & Feasibility Validation
**Date:** 2026-12-12

This register covers **technical** risks discovered during feasibility work. It
complements — and cross-references — the product-level
[`RISK_REGISTER.md`](RISK_REGISTER.md) (IDs `R-xx`). Ratings are engineering
assessments, not measured probabilities.

| ID | Technical risk | Likelihood | Impact | Exposure | Related |
|---|---|---|---|---|---|
| TR-01 | No macOS 10.13 runtime environment to test against | High | High | **Critical** | R-01 |
| TR-02 | Required toolchain (Xcode 16.4) ages out before release | Medium | High | **High** | R-01 |
| TR-03 | Embedded Swift runtime raises bundle size / launch cost on old Macs | Medium | Medium | Medium | R-03 |
| TR-04 | Pasteboard access outside the main thread is undocumented and may be unsafe | Medium | High | **High** | R-02 |
| TR-05 | Lazy or proprietary pasteboard providers make capture lossy | High | Medium | **High** | R-02 |
| TR-06 | System SQLite on 10.13 lacks FTS5/WAL or is too old | Medium | Medium | Medium | Q-02 |
| TR-07 | Non-activating panel focus/dismissal fails on 10.13 or full-screen apps | Medium | High | **High** | Q-03 |
| TR-08 | Carbon hotkey API is legacy; conflicts and future removal | Low | Medium | Medium | R-19 |
| TR-09 | `LIKE` search misses Unicode case folding, ranking and OCR | High | Low | Medium | Q-02 |
| TR-10 | Two-phase DB/attachment writes diverge on crash | Medium | High | **High** | R-05 |
| TR-11 | Accessibility/TCC behaviour breaks the paste flow or re-prompts constantly | Medium | Medium | Medium | R-06 |
| TR-12 | Large payloads cause memory spikes or main-thread stalls | Medium | Medium | Medium | R-03 |
| TR-13 | CI runner image/Xcode availability changes (macos-13 already removed) | High | Medium | **High** | R-10 |
| TR-14 | Contributors silently raise the OS floor with newer APIs | Medium | Medium | Medium | R-13 |
| TR-15 | Notarization/signing requirements conflict with old-OS compatibility | Low | High | Medium | Q-11 |
| TR-16 | Universal Clipboard items captured without user expectation | Medium | Medium | Medium | R-16 |
| TR-17 | Performance claims made without measurement on old hardware | Medium | High | **High** | R-03, R-20 |

## Critical and high-exposure risks

### TR-01 — No 10.13 test environment

**Description:** the development machine runs macOS 13.7.8. Without 10.13
hardware or a VM, a 10.13 build can be produced but never launched.

**Trigger:** any "works on High Sierra" statement without a launch record.

**Mitigation:** acquire test hardware/VM before release claims; keep all public
wording at "builds for" until V-03 passes; gate the compatibility claim in
`README.md` and `docs/Installation.md` on evidence.

**Verification:** V-03 in [`COMPATIBILITY_MATRIX.md`](COMPATIBILITY_MATRIX.md) §6.
**Residual:** the claim remains unproven until hardware exists — a product
decision (Q-13).

### TR-04 — Pasteboard thread safety

**Description:** Apple does not document `NSPasteboard` as thread-safe. TDR-004
proposes a main-thread `changeCount` check with a background payload read.

**Trigger:** intermittent crashes, `NSInternalInconsistencyException`, stale or
duplicated captures under rapid copying.

**Mitigation:** serial capture queue; no concurrent reads; keep reads short;
provide a fallback configuration that performs the full read on the main thread;
stress test with 200+ rapid copies (V-06); isolate all access behind
`ClipboardReading`.

**Residual:** if off-main reads prove unstable on 10.13, the design changes to
main-thread reads with strict payload limits.

### TR-05 — Pasteboard fidelity

**Description:** source apps may expose types lazily, only for the duration of the
copy, or in proprietary formats. Restoring "the same" content is best-effort.

**Trigger:** empty representations, provider callbacks failing later, screenshots
missing PNG but present as TIFF, rich text degrading to plain.

**Mitigation:** snapshot data eagerly during capture; tolerate `nil`; preserve
original type identifiers; document a per-app fidelity matrix (V-11); never market
guaranteed fidelity.

### TR-07 — Popup focus and dismissal

**Description:** a non-activating `NSPanel` that must accept typing is a
well-known source of focus bugs, especially over full-screen apps and on
multi-display setups.

**Trigger:** keystrokes going to the previous app, panel not dismissing on outside
click, wrong screen placement.

**Mitigation:** prototype both `NSPanel` and `NSPopover` before choosing (TDR-006);
test with the V-07 script; keep presentation behind `PopupPresenting`.

### TR-10 — DB/attachment consistency

**Description:** a row can reference a file that failed to write, or a file can be
orphaned after a crash.

**Trigger:** disk full, kill during capture, failed rename.

**Mitigation:** write file first, then insert the row transactionally; verify by
hash on read; orphan sweep only after reference checks; never delete on read
failure; tests for interrupted writes.

### TR-13 — CI availability

**Description:** the repository currently pins `macos-13`, which GitHub no longer
lists. This was already observed in this phase. Xcode 16.4 could disappear from
future images.

**Trigger:** workflow never starts; `xcodebuild -version` reports 26+.

**Mitigation:** TDR-013 (move to `macos-15-intel`, select Xcode 16.4 explicitly);
print and assert toolchain versions in CI; document a self-hosted fallback.

### TR-17 — Unmeasured performance claims

**Description:** a clipboard manager's value depends on being invisible. Without
measurements on older hardware, any "lightweight" statement is unverified.

**Trigger:** marketing copy or docs asserting latency/CPU numbers.

**Mitigation:** define metrics (Phase 01 PRD §8), set targets only after
measurement (Q-15), publish measured results with hardware context or say nothing.

## Other risks — mitigation summary

| ID | Mitigation |
|---|---|
| TR-02 | Pin Xcode 16.4 in CI and document its end-of-life plan; record the exact Swift compiler version; keep the build reproducible |
| TR-03 | Measure app size and launch time; strip unused runtime pieces; consider `-Osize` if size matters; document the difference |
| TR-06 | Probe `/usr/bin/sqlite3` on 10.13 (V-04); runtime feature detection; `LIKE` fallback; bundling SQLite is the escalation path |
| TR-08 | Abstract behind `GlobalHotKeyManaging`; report conflicts; menu-bar fallback; revisit if Apple removes Carbon |
| TR-09 | Normalize with `lowercased()`/`folding(options: .caseInsensitive)`; document search semantics; defer ranking/OCR |
| TR-11 | Never request Accessibility at launch; detect `AXIsProcessTrusted` and secure input; document re-prompts with ad-hoc builds; test V-09/V-10 |
| TR-12 | Enforce payload limits (Q-05); stream large data to disk; hash off-main; bounded queues; reject oversized items with feedback |
| TR-14 | CI deployment-target check, banned-symbol grep, PR checklist, `Availability.swift` wrappers (TDR-015) |
| TR-15 | Validate signing identity, hardened runtime and notarization early on a current OS; keep unsigned development builds local-only |
| TR-16 | Detect `com.apple.is-remote-clipboard`; default behavior awaits Q-17; document it |

## Monitoring plan

- Re-check after each of the V-01…V-15 verifications; update likelihood with
  evidence rather than intuition.
- Re-review the CI runner inventory and Xcode support table at every release and
  quarterly, because both changed during this phase.
- Any new third-party dependency adds a row here before it is approved.
- A risk may only be closed with recorded evidence (probe output, test run, or a
  decision record).
