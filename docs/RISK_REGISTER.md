# Risk Register — OpenClipy

**Document status:** Draft v0.1 — awaiting product-owner review
**Phase:** 01 — Product Discovery & Requirements
**Date:** 2026-12-12

Likelihood and impact are **initial engineering assessments**, not measured
probabilities. Exposure is the combination used for prioritisation. Owners are
roles; the project currently has one maintainer.

| Scale | Likelihood | Impact |
|---|---|---|
| High | Expected or already observed | Blocks the release or breaks trust/data |
| Medium | Plausible within the first release cycle | Significant rework or degraded promise |
| Low | Unlikely or easily detected | Minor inconvenience |

## Register

| ID | Category | Risk | Likelihood | Impact | Exposure | Owner | Status |
|---|---|---|---|---|---|---|---|
| R-01 | Compatibility | No available Xcode/SDK can still target macOS 10.13 | High | High | **Critical** | Engineering | Open |
| R-02 | Product | Pasteboard fidelity is worse in practice than the content-type goal implies (proprietary, transient or lazily-provided types) | High | Medium | **High** | Engineering | Open |
| R-03 | Performance | Idle CPU, memory or popup latency is unacceptable on older Intel hardware | Medium | High | **High** | Engineering | Open |
| R-04 | Data safety | Retention cleanup runs with an unapproved interpretation of pin/limit semantics and deletes user data | Medium | High | **High** | Product + Engineering | Mitigated — Q-07 approved; policy implemented and tested |
| R-05 | Data safety | Database corruption or failed migration makes history unreadable or destroys it | Low | High | **High** | Engineering | Open |
| R-06 | Permissions | Auto-paste requires Accessibility; users deny or cannot grant it, and the flow appears broken | Medium | Medium | Medium | Product | Open (Q-04) |
| R-07 | Privacy | Clipboard payload leaks into logs, crash reports, diagnostics, fixtures or backups | Medium | High | **High** | Engineering | Open |
| R-08 | Legal | No license selected; code cannot be reused or contributed to under clear terms | Certain | High | **Critical** | Owner | Open (Q-01) |
| R-09 | Security process | GitHub private vulnerability reporting not enabled; reports arrive publicly | Medium | High | **High** | Owner | Open |
| R-10 | CI | Pinned macOS runner (`macos-13`) or Xcode version becomes unavailable | Medium | Medium | Medium | Engineering | Open |
| R-11 | Sustainability | Single maintainer; review and maintenance capacity insufficient | Medium | High | **High** | Owner | Open |
| R-12 | Storage | Attachment growth or orphaned files exhaust disk space | Medium | Medium | Medium | Engineering | Open |
| R-13 | Compatibility | Contributors introduce newer-runtime APIs or Swift concurrency, silently raising the OS floor | Medium | Medium | Medium | Engineering | Open |
| R-14 | Platform | App Store sandboxing (if chosen) constrains pasteboard monitoring or paste simulation | Low | Medium | Low | Product | Open (Q-11) |
| R-15 | Legal/brand | "OpenClipy" conflicts with existing clipboard-tool names or trademarks | Low | High | Medium | Owner | Open (Q-12) |
| R-16 | Privacy | Universal Clipboard copies from other Apple devices are captured unexpectedly | Medium | Medium | Medium | Product | Open (Q-17) |
| R-17 | Scope | Competitor feature parity pressure drives scope creep before MVP validation | High | Medium | **High** | Product | Open |
| R-18 | Accessibility | Accessibility regressions ship because VoiceOver/keyboard testing is manual and optional | Medium | Medium | Medium | Engineering | Open |
| R-19 | Reliability | Global hotkey conflicts or failed re-registration leave the popup unreachable | Medium | Low | Low | Engineering | Open |
| R-20 | Trust | Users believe sensitive-data filtering is complete because the UI is not precise enough | Medium | High | **High** | Product | Open |

## Detail and mitigation

### R-01 — Toolchain cannot target macOS 10.13

**Why it matters:** the minimum OS is a confirmed requirement and the clearest
competitive differentiator. If no workable toolchain exists, the product premise
changes.

**Mitigation:**
1. Resolve in Roadmap phase 1 before writing product code.
2. Test `xcodebuild` with `MACOSX_DEPLOYMENT_TARGET=10.13` on candidate Xcode versions.
3. Record the decision in `docs/decisions/`; do not quietly raise the target.
4. Fallback path (requires owner approval, Q-13): raise the minimum to the oldest
   supported with modern tooling and update all claims.

**Early warning:** deployment-target validation step fails in CI; SDK minimum
warnings.

### R-02 — Pasteboard fidelity

**Mitigation:** preserve original type identifiers; treat unsupported content as
text or metadata; document limitations per source app; never promise proprietary
restoration; build the type-fidelity test matrix early (Roadmap phases 3, 20–22).

### R-03 — Performance

**Mitigation:** measure in phase 3 and again in phase 26; profile with 500 items;
keep decoding/hashing off the main thread; enforce bounded queues; publish no
performance claim before Q-15 targets are set and measured.

### R-04 — Retention semantics

**Mitigation (implemented):** Q-07 was approved on 2026-12-12 (pins exempt from
age and count). `RetentionManager` is injectable and covered by tests, including
pinned-item cases. Residual risk is misconfiguration of user-editable limits,
which remains a settings-phase concern.

### R-05 — Storage integrity

**Mitigation:** transactional writes, sequential migrations, startup integrity
check, recoverable error paths, no silent deletion; test migration rollback and
interrupted writes.

### R-06 — Accessibility permission

**Mitigation:** restore-only must be fully functional without permission; explain
the permission only when the user requests auto-paste; detect secure input and
report failures.

### R-07 — Payload leakage

**Mitigation:** logging API that forbids payloads at the type level where possible;
review every log statement; no payload in diagnostics or crash metadata; test
fixtures synthetic; document backup implications (unencrypted SQLite may contain
sensitive text).

### R-08 — No license

**Mitigation:** keep the pending notice; do not advertise the project as open
source until Q-01 is closed; do not merge external contributions before terms
exist; add a license check to the release checklist.

### R-09 — Security reporting

**Mitigation:** owner enables GitHub Security Advisories; SECURITY.md already
documents the path; confirm before public release.

### R-10 — CI runner/Xcode pin

**Mitigation:** keep workflows simple and detection-based; document the pin
rationale; review quarterly and when a project exists; consider a
self-hosted/legacy macOS environment if the Intel image disappears.

### R-11 — Maintainer capacity

**Mitigation:** keep scope small; require decision records; label "help wanted";
avoid promising timelines; use issue templates to reduce triage load.

### R-12 — Disk growth

**Mitigation:** enforce the approved payload limit (Q-05); content-addressed
attachments; orphan cleanup after reference checks; show storage usage.

### R-13 — Accidental OS-floor increase

**Mitigation:** availability review in the PR template; compiler deployment-target
check in CI; a lint/CI rule to reject `async/await`, actors and newer-runtime APIs
in baseline targets; reviewer checklist item.

### R-14 — App Store sandboxing

**Mitigation:** decide distribution before implementation (Q-11); if App Store is
required, validate pasteboard monitoring and paste simulation under sandbox early.

### R-15 — Naming

**Mitigation:** complete a trademark and package-name search before public
release; keep the repository name as a working title; avoid naming that implies
affiliation with Clipy/ClipMenu/Maccy.

### R-16 — Universal Clipboard

**Mitigation:** default behavior must be decided (Q-17); offer an ignore type for
`com.apple.is-remote-clipboard`; document the choice; never silently capture
cross-device content if the user expects otherwise.

### R-17 — Scope creep

**Mitigation:** MVP scope approved and frozen (Q-13); every new feature requires a
decision record and an explicit trade-off; competitor features are not
requirements.

### R-18 — Accessibility regressions

**Mitigation:** accessible labels and keyboard paths are acceptance criteria, not
nice-to-haves; manual VoiceOver run-through in the MVP exit checklist; add
accessibility notes to the PR template.

### R-19 — Hotkey registration

**Mitigation:** surface conflicts; keep menu-bar access as a fallback; test
modifier combinations and keyboard layouts on 10.13+; never silently substitute.

### R-20 — False trust in sensitive-data filtering

**Mitigation:** precise UI copy ("ignored types", not "passwords are protected");
document that clipboard monitoring is timing-dependent; no marketing claim of
complete secret detection; pause control is prominent.

## Review cadence

- Review at every milestone boundary and before any release.
- Update status only with evidence (validation result, decision record, test).
- Add new risks from security reports, competitor changes and platform updates.
- Risks may be closed or downgraded only with owner sign-off.
