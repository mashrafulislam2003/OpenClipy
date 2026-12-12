# Product Requirements Document (PRD) — OpenClipy

**Document status:** Draft v0.1 — awaiting product-owner review
**Phase:** 01 — Product Discovery & Requirements
**Date:** 2026-12-12
**Sources of truth:** [`../Agents.md`](../Agents.md), [`Architecture.md`](Architecture.md),
[`Design.md`](Design.md), [`Roadmap.md`](Roadmap.md)
**Companion documents:** [`USER_STORIES.md`](USER_STORIES.md),
[`COMPETITIVE_ANALYSIS.md`](COMPETITIVE_ANALYSIS.md),
[`MVP_SCOPE.md`](MVP_SCOPE.md), [`RISK_REGISTER.md`](RISK_REGISTER.md),
[`OPEN_QUESTIONS.md`](OPEN_QUESTIONS.md)

> This PRD restates confirmed requirements from the project specifications and
> marks everything else as proposed, planned or unresolved. It does **not** settle
> any open product decision. Priorities (MoSCoW) are proposals requiring approval.
> No feature here is implemented, and no compatibility claim has been validated.

---

## 1. Problem statement

macOS has no built-in clipboard history. Users who copy repeatedly — code,
links, credentials, snippets, images, file references — lose earlier items and
re-copy them by hand. Existing solutions largely target recent macOS releases and
either require a subscription/account ecosystem, or are minimal utilities with
little organization beyond a flat recency list. Users on older Intel Macs are
increasingly excluded as tools raise their minimum OS.

OpenClipy addresses three gaps:

1. **Continuity** — a searchable, durable local history instead of one clipboard slot.
2. **Organization** — automatic categories plus deliberate collections, tags and pins.
3. **Accessibility of tooling** — a native, private, lightweight app that still
   targets macOS 10.13 and Intel hardware.

## 2. Vision

A clipboard manager that is fast at the point of capture and powerful when
managing history — local-first, native to macOS, and usable on the hardware
people actually own.

Two surfaces share one history and one preferences store:

| Surface | Role |
|---|---|
| **Quick Popup** | Compact floating window opened by a global shortcut; keyboard-first retrieval of recent items |
| **Full Manager** | Separate window for searching, reviewing, organizing and maintaining history |

## 3. Target audiences

Derived from the confirmed audience in [`../Agents.md`](../Agents.md) §2.

| Segment | Primary need | Likely pain with alternatives |
|---|---|---|
| Developers | Code snippets, commands, logs, multi-format text | Losing snippet context; tools demanding modern OS |
| Designers | Colors, assets, links, copy variations | Weak color/image preview and organization |
| Office / productivity users | Repeated phrases, addresses, links, tables | Re-typing; flat history lists |
| Business professionals | Templates, references, client details | Privacy concerns with cloud histories |
| Students & researchers | Citations, URLs, long passages | Weak search and tagging |
| Legacy Mac owners (Intel, macOS 10.13–13) | Any clipboard history at all | Modern competitors require newer macOS |

## 4. Goals

| ID | Goal | Evidence of success |
|---|---|---|
| G-01 | Retrieve a recent copy in seconds via keyboard | Usability testing on popup flows |
| G-02 | Capture faithfully and restore predictably | Format fidelity tests per content type |
| G-03 | Organize beyond a flat list | Categories, pins, collections and tags usable without friction |
| G-04 | Stay lightweight on older hardware | Measured idle CPU, memory and latency |
| G-05 | Be trustworthy with sensitive data | Visible monitoring, no payload logging, no network transmission |
| G-06 | Support the stated OS floor | Build and manual validation on macOS 10.13/Intel |
| G-07 | Be contributor-ready and auditable | Clear docs, tests and reviewable code |

**Non-goals:** cloud clipboard, user accounts, iOS/iPadOS clients, Windows/Linux
clients, AI/LLM features, telemetry or analytics, and auto-upload of any content.

## 5. Confirmed product decisions (do not re-litigate)

| Area | Decision |
|---|---|
| Platform | Native Swift + AppKit |
| Minimum OS | macOS 10.13 High Sierra (target, unvalidated) |
| Interaction | Hybrid: quick popup + full management window |
| Content goals | Text, RTF, images, URLs/links, files/folders, code snippets, HTML, colors |
| History defaults | 500 items maximum, 7-day retention |
| Organization | Automatic categories + manual pins, collections and tags |

Everything below is a requirement **to build**, not a statement that it exists.

## 6. Functional requirements

Status key: **C** = confirmed in project specs · **P** = proposed (derived from the
specs, needs owner sign-off) · **U** = unresolved decision (see
[`OPEN_QUESTIONS.md`](OPEN_QUESTIONS.md)).

### 6.1 Monitoring and capture

| ID | Requirement | Status |
|---|---|---|
| FR-CAP-01 | Monitor the general pasteboard for changes using change-count detection on a background-capable loop; never poll while monitoring is paused. | C |
| FR-CAP-02 | Capture all pasteboard items in a single copy, preserving multiple representations of the same logical item as one history entry. | C |
| FR-CAP-03 | Support plain text, RTF, HTML, images, URLs, file/folder references, code (as text) and colors where the source app exposes readable representations. | C |
| FR-CAP-04 | Preserve original pasteboard type identifiers when practical for future restoration fidelity. | C |
| FR-CAP-05 | Ignore transient/concealed/auto-generated pasteboard types and a user-extendable ignore list. | C — always ignored, plus best-effort secret filtering (0009) |
| FR-CAP-06 | Provide visible pause/resume of monitoring. | C |
| FR-CAP-07 | Support per-app exclusions. | C — bundle identifiers in Settings, enforced before capture (0008) |
| FR-CAP-08 | Keep decoding, hashing, database writes and thumbnailing off the main thread. | C |
| FR-CAP-09 | Tolerate pasteboard data that becomes unavailable or changes mid-capture without crashing or corrupting history. | C |
| FR-CAP-10 | Never claim complete detection of passwords or secrets. | C |

### 6.2 History and storage

| ID | Requirement | Status |
|---|---|---|
| FR-HIS-01 | Persist history locally in SQLite with a versioned schema and sequential migrations. | C |
| FR-HIS-02 | Store binary payloads as files outside the database, written atomically. | C |
| FR-HIS-03 | Default limits: 500 items and 7 days; cleanup performed by a dedicated, testable policy. Pinned entries are exempt from both limits (Q-07 closed 2026-12-12). | C |
| FR-HIS-04 | Deduplicate by content fingerprint; ordering by recency with stable behaviour for repeats. | C |
| FR-HIS-05 | Show what is stored, where, and how to delete it. | C |
| FR-HIS-06 | Survive database/attachment failures without silently deleting user data. | C |
| FR-HIS-07 | Support backup/export/import. | U |
| FR-HIS-08 | Encrypt the database at rest. | U (not promised) |

### 6.3 Organization

| ID | Requirement | Status |
|---|---|---|
| FR-ORG-01 | Assign deterministic, explainable automatic categories from detected content. | C — system taxonomy approved (0003); custom categories open |
| FR-ORG-02 | Allow pinning entries. | C (retention interaction U) |
| FR-ORG-03 | Allow user-created collections with many-to-many membership. | C |
| FR-ORG-04 | Allow user-created tags with many-to-many relationships and consistent normalization. | C |
| FR-ORG-05 | Preserve entry identity when moving between category/collection/tag. | C |

### 6.4 Search and filtering

| ID | Requirement | Status |
|---|---|---|
| FR-SRC-01 | Instant text search over history. | C (decision 0002) |
| FR-SRC-02 | Filter by content type, date, source app, collection and tag. | C — service and SQL; tag/collection UI pending |
| FR-SRC-03 | Advanced combined filters, fuzzy matching, code-aware search, OCR. | C for fuzzy/combined filters; U for OCR and code-aware (excluded) |

### 6.5 Retrieval and restoration

| ID | Requirement | Status |
|---|---|---|
| FR-RET-01 | Open the Quick Popup from a configurable global shortcut. | C — ⌥⌘V default, user-editable (0007) |
| FR-RET-02 | Support complete keyboard navigation of popup and manager. | C |
| FR-RET-03 | Restore the selected entry's available representations to the general pasteboard. | C |
| FR-RET-04 | Paste the selected entry into the previously active app, requiring Accessibility permission, only after an explicit user action. | C — `↩`/`⌥↩` in the popup, context action in the manager; `⌘C` copies only (decision 0005) |
| FR-RET-05 | Provide a Full Manager window with sidebar, list and detail pane. | C |
| FR-RET-06 | Render type-appropriate previews from plain representations (no active HTML rendering, small thumbnails). | C |
| FR-RET-07 | Surface hotkey registration conflicts clearly; never silently rebind. | C — conflicts logged and shown in the recorder sheet (0007) |

### 6.6 Settings, privacy and lifecycle

| ID | Requirement | Status |
|---|---|---|
| FR-SET-01 | Configure history limits and retention. | C — editable from manager, persisted, applied immediately (0006) |
| FR-SET-02 | Configure the popup shortcut. | C — manager keyboard shortcuts sheet (0007) |
| FR-SET-03 | Control monitoring: pause/resume and exclusions. | C — Settings window; capture pipeline filters exclusions (0008) |
| FR-SET-04 | Choose appearance (system/light/dark, density). | Partial — compact rows implemented; themes open (0008) |
| FR-SET-05 | Inspect storage location and maintenance actions. | U |
| FR-SET-06 | Show version/about and diagnostics that never include clipboard payloads. | C |
| FR-SET-07 | Launch at login, menu-bar presence. | U — monitoring-on-launch implemented; login-item helper pending |
| FR-SET-08 | Provide empty, loading, permission, paused, error and first-run states. | C |
| FR-A11Y-01 | All core actions reachable by keyboard, with VoiceOver labels and logical focus order. | C |
| FR-A11Y-02 | Sufficient contrast and usable truncation at small laptop sizes. | C |

## 7. Non-functional requirements

| ID | Requirement |
|---|---|
| NFR-PERF-01 | Low idle CPU while monitoring; polling interval must be benchmarked, not assumed. |
| NFR-PERF-02 | Popup opens and filters within a fraction of a second under a full 500-item history on older Intel hardware. Numeric budget unapproved. |
| NFR-PERF-03 | No pasteboard reads, image decoding, hashing, database or index work on the main thread. |
| NFR-PERF-04 | Bounded memory use; no unbounded queues or duplicate processing of one change. |
| NFR-COMPAT-01 | The app builds with a 10.13 deployment target and is manually validated on macOS 10.13/Intel before any compatibility claim. |
| NFR-COMPAT-02 | Intel and Apple Silicon artifacts are produced and tested separately where the OS range permits. |
| NFR-COMPAT-03 | Every newer API is guarded with `#available` and a functional fallback. |
| NFR-COMPAT-04 | No Swift concurrency APIs that require newer runtimes in the baseline. |
| NFR-PRIV-01 | Core functionality requires no network access; clipboard content never leaves the device. |
| NFR-PRIV-02 | Clipboard payloads never appear in logs, crash reports, diagnostics or committed fixtures. |
| NFR-PRIV-03 | Monitoring state is visible; pausing is easy to find. |
| NFR-PRIV-04 | Storage location and retention behaviour are documented and discoverable in-app. |
| NFR-REL-01 | Capture, storage and migration failures degrade gracefully and never crash the menu-bar app. |
| NFR-REL-02 | All multi-step writes are transactional; migrations are recoverable. |
| NFR-REL-03 | Errors are classified at service boundaries and actionable for users where recovery is possible. |
| NFR-DATA-01 | Orphaned attachments are removed only after reference checks; no silent data deletion. |
| NFR-MAINT-01 | Prefer Apple frameworks; any third-party dependency requires justification, license and compatibility review. |
| NFR-MAINT-02 | Tests, docs and lint configuration accompany behavior changes. |

## 8. Success metrics

Metrics are **defined** here; numeric targets are deliberately not approved yet
(see [`OPEN_QUESTIONS.md`](OPEN_QUESTIONS.md) Q-15). Measurement is required before
any performance claim.

| Metric | Definition | Target |
|---|---|---|
| Capture-to-history latency | Copy → entry queryable, measured at the p50/p95 | Unapproved |
| Idle CPU | 10-minute average with monitoring on and no copies | Unapproved |
| Memory footprint | Resident memory with 500-item history loaded | Unapproved |
| Popup latency | Hotkey → interactive list | Unapproved |
| Restore fidelity | % of tested content-type cases restored with expected representations | Unapproved |
| Crash-free sessions | Sessions without crash over a test period | Unapproved |
| Data-loss incidents | Entries lost outside approved retention | Zero (proposed) |

Product-level outcomes (documented, not numeric): users can complete a
copy → retrieve → restore loop without touching the mouse; users can find a
week-old item without remembering its exact text.

## 9. Constraints

1. **Toolchain risk:** a compiler/SDK that still targets macOS 10.13 must be
   identified before implementation ([`RISK_REGISTER.md`](RISK_REGISTER.md) R-01).
2. **AppKit-only baseline:** no SwiftUI dependency for core functionality.
3. **No network:** no sync, telemetry or remote diagnostics.
4. **Local-first storage** under Application Support, resolved via Foundation APIs.
5. **License undecided** — contributions cannot be accepted under clear terms yet.
6. **Source app limits:** some pasteboard representations are proprietary,
   transient or unavailable; full fidelity is not guaranteed.
7. **CI environment:** Intel macOS runners may disappear; Xcode pinning is unresolved.

## 10. Assumptions

| ID | Assumption | Validation needed |
|---|---|---|
| A-01 | Users tolerate a copy appearing in history within roughly a second. | Usability test |
| A-02 | A 500-item/7-day default is adequate for typical use. | Instrumented trial |
| A-03 | Users prefer explicit restore over silent auto-paste. | User research; decision pending |
| A-04 | Local-only storage is acceptable; no sync is a feature, not a gap. | Positioning test |
| A-05 | Older Intel hardware remains a meaningful audience. | Market check |
| A-06 | Menu-bar-only presence is acceptable for daily use. | Usability test |

## 11. Dependencies

- Xcode project, shared schemes and test targets (not created).
- Decision records for toolchain, storage and retention policy.
- macOS 10.13 test hardware or an equivalent environment.
- Confirmed license before public contribution intake.

## 12. Release strategy

Sequenced by [`Roadmap.md`](Roadmap.md) in 27 phases across six milestones:
validation → core capture/storage → primary experience → organization → format
breadth → search/hardening/release. The first release scope is defined in
[`MVP_SCOPE.md`](MVP_SCOPE.md); no dates or version numbers are committed.

## 13. Traceability

| Requirement group | User stories | Roadmap phases |
|---|---|---|
| Capture | US-001 … US-008 | 3, 4, 6, 8, 20–23 |
| History/storage | US-009 … US-014 | 5, 7, 9 |
| Organization | US-015 … US-020 | 15–19 |
| Search | US-021 … US-023 | 24–25 |
| Retrieval/restoration | US-024 … US-030 | 10–14 |
| Privacy/settings | US-031 … US-036 | 19, 26 |
| Quality/compat | US-037 … US-040 | 1, 14, 26, 27 |

Full detail: [`USER_STORIES.md`](USER_STORIES.md).
