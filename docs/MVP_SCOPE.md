# MVP Scope — Initial Release

**Document status:** Draft v0.1 — **requires product-owner approval** (Q-13)
**Phase:** 01 — Product Discovery & Requirements
**Date:** 2026-12-12

> This document recommends a first-release scope. It is not approved, does not
> change any confirmed requirement, and settles no open decision. Everything in
> "In scope" is **planned work**, not implemented functionality.

## MVP thesis

> A trustworthy, local-only clipboard history with fast keyboard retrieval,
> usable on both older Intel Macs and current macOS, with just enough organization
> to stay useful.

The MVP exists to validate three things before breadth is added:

1. People will trust a local-only history with sensitive content.
2. Keyboard-first retrieval is fast enough to replace the single clipboard slot.
3. The macOS 10.13/Intel target is technically achievable at all.

## Target user for the MVP

The **daily keyboard-driven Mac user** (developer, writer, office worker) who
copies text, links and images many times a day and occasionally needs something
from earlier. The legacy-Mac user is a secondary target whose value depends on
the toolchain validation (R-01).

## In scope (proposed Musts)

### Capture
- Plain text, with multi-representation preservation where free (text/URL types).
- URLs recognized and typed as links.
- Images captured as attachments with a small preview and restored as image data.
- Deduplication and recency ordering.
- Ignore rules for transient/concealed/auto-generated types (Q-06).
- Visible pause/resume.

### History
- Local SQLite persistence with versioned schema and one migration path.
- Defaults of 500 items / 7 days, implemented through a testable retention policy
  once Q-07 is approved.
- Clear-all and delete-single actions with confirmation.
- Attachments stored outside the database with atomic writes.

### Retrieval
- Quick Popup from one global shortcut (default per Q-14), fully keyboard-operable.
- Restore-to-clipboard for the selected entry.
- A **minimal** Full Manager window: list + detail preview + delete + pin.
  (The full sidebar/collections manager ships later; the hybrid surface exists in
  reduced form so the confirmed product shape is not abandoned.)
- Selectable-on-launch state: first item selected, Escape closes without changes.
- Empty, paused, no-results and error states.

### Organization (minimal)
- Pins.
- Basic automatic type classification used for filtering.
- Collections and tags **deferred** (Q-09).

### Search
- Basic text search **if and only if** Q-02 approves a literal/substring scope over
  text and preview content.
- If Q-02 is not resolved, the MVP ships recency ordering plus type/category
  filtering, and search moves to the next milestone. This is an explicit fallback,
  not a silent omission.

### Settings and privacy
- Monitoring status and pause control.
- History limit and retention display/editing (extent per Q-07/Q-08).
- Shortcut display (rebinding per Q-14).
- Storage location and usage information; no payloads anywhere in diagnostics.
- No network access for any core function; no telemetry.

### Compatibility and quality
- Builds with `MACOSX_DEPLOYMENT_TARGET = 10.13` and is manually validated on
  macOS 10.13 Intel, or the claim is withdrawn and Q-13 is revisited.
- Intel build validated; Apple Silicon validated separately.
- Keyboard-only completion of copy → open → find → restore.
- VoiceOver labels on core controls.
- Unit tests for capture normalization, dedupe, ordering, retention boundaries,
  migrations and classification.
- Documentation updated; no unverified claims.

## Explicitly out of scope for the MVP

| Deferred capability | Reason |
|---|---|
| RTF/HTML fidelity, file references, colors | Format breadth milestone (phases 20–22) |
| Collections and tags | Organization depth after basic validation (Q-09) |
| Full multi-pane manager with sidebar/bulk actions | Scope control; popup + minimal manager first |
| Auto-paste into previous app | Depends on Q-04 and Accessibility permission (phase 12+) |
| Shortcut customization | Q-14; display-only is enough until approved |
| OCR, code-aware search, fuzzy matching, advanced filters | Q-02 |
| Backup, export/import, encryption | Q-08 |
| Launch at login, appearance/theming options | Q-10 |
| Localization beyond English | Q-16 |
| Snippets library, text transforms | Not an approved OpenClipy requirement; competitor features |
| Cloud sync, accounts, iOS apps, AI integration | Product non-goals |
| App Store distribution | Q-11 |

## Entry gates (must be closed before MVP implementation starts)

| Gate | Question | Why it blocks |
|---|---|---|
| G-01 | Q-01 license and contribution terms | Public repo and contribution intake |
| G-02 | Q-07 retention precedence and pin semantics | Destructive cleanup cannot be guessed |
| G-03 | Q-06 monitoring/exclusion/sensitive-type policy | Privacy behavior and ignore rules |
| G-04 | Q-04 restore vs auto-paste | Defines the core retrieval flow |
| G-05 | Q-02 search scope | Determines whether search is in the MVP |
| G-06 | Phase 1 toolchain result | Determines whether 10.13 is achievable (Q-13 fallback) |
| G-07 | Q-03 popup behavior | Popup is the primary surface |
| G-08 | Q-13 MVP approval | Scope itself |

## Exit criteria (MVP acceptance)

The MVP is accepted only when all of the following are demonstrated **with
recorded evidence**:

1. Every in-scope Must user story passes its acceptance criteria
   ([`USER_STORIES.md`](USER_STORIES.md)).
2. Copy → open popup → filter → restore works keyboard-only, including on a
   small laptop display.
3. History survives: normal quit, force quit, reboot, and a simulated crash during
   a write.
4. Retention behavior matches the approved policy (Q-07), including pinned cases.
5. A 500-item history opens and filters without a visible stall on the oldest
   supported test hardware (budget per Q-15 once approved).
6. No clipboard payload appears in logs, crash reports, diagnostics or network
   traffic (verified by inspection and a network-idle check).
7. Accessibility pass: VoiceOver labels, focus order, contrast, and no
   keyboard traps.
8. Compatibility matrix executed and recorded:
   macOS 10.13 Intel (or documented withdrawal), one later Intel release, one
   Apple Silicon release.
9. Test suite green on the supported toolchain; migrations covered by tests.
10. README/docs describe only what exists; unresolved items remain labeled.

## Release gates (after MVP acceptance)

The MVP can be an **internal alpha** before these are closed, but not a public
release:

- Q-01 license approved and installed.
- Q-11 signing/notarization and distribution decided.
- Q-12 project naming and trademark check completed.
- Security reporting path enabled on GitHub.
- Support documentation matches reality.

## Risks that most affect this scope

| Risk | Effect on MVP |
|---|---|
| R-01 toolchain cannot target 10.13 | Forces Q-13 fallback to a newer minimum OS |
| R-02 pasteboard fidelity/permissions | Limits what "supported content types" means in practice |
| R-03 performance on older Intel | Invalidates the lightweight promise |
| R-04 unresolved retention semantics | Blocks cleanup implementation (G-02) |
| R-05 storage corruption | Undermines trust in the only durable value |

Full register: [`RISK_REGISTER.md`](RISK_REGISTER.md).

## Roadmap mapping

| MVP area | Roadmap phases |
|---|---|
| Validation | 1–3 |
| Capture + storage | 4–9 |
| Popup, restore, minimal manager, accessibility | 10–14 |
| Pins and basic classification | 15–16 |
| Basic search (if approved) | 24–25 |
| Privacy monitoring controls, performance evidence | 26 |
| Distribution readiness | 27 |

Phases 17–23 (collections, tags, format breadth, thumbnails performance) are
deliberately after the MVP.

## What the MVP is not

- It is not a 1.0. It has no sync, no ecosystem, no import/export, no AI.
- It is not a replacement for the full design; it is the smallest slice that
  validates trust, speed and compatibility.
- It is not approved yet. Q-13 records the decision.
