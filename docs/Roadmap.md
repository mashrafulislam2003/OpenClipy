# Roadmap

**Status:** Draft. Every phase below is **planned and not started**.

This roadmap sequences the work described in [`Architecture.md`](Architecture.md)
§16, [`Design.md`](Design.md) and the engineering rules in
[`../Agents.md`](../Agents.md). It is sequencing guidance, not a release
commitment: no dates, no version numbers and no promised features. A phase may
shrink, split or be dropped as validation results come in.

Phases that depend on an open product decision are flagged. Those decisions must
be approved by the product owner first — they are listed in
[`../Agents.md`](../Agents.md) §12 and [`Architecture.md`](Architecture.md) §17.

| # | Phase | Milestone | Status |
|---|-------|-----------|--------|
| 1 | Toolchain and macOS 10.13 deployment-target validation | Validation | In progress — toolchain identified; 10.13 runtime validation blocked |
| 2 | Minimal AppKit menu-bar application scaffold | Validation | In progress — scaffold builds; launch on 10.13 unverified |
| 3 | Pasteboard change detection and type enumeration prototype | Validation | In progress — engine implemented; 10.13 runtime validation blocked |
| 4 | Clipboard domain model and capture pipeline skeleton | Core capture & storage | In progress — models, protocols and content processing implemented; capture pipeline and storage not started |
| 5 | SQLite persistence layer and schema migrations | Core capture & storage | In progress — database, migrations, CRUD and attachments implemented; history service wiring pending |
| 6 | Text and URL capture | Core capture & storage | In progress — capture, processing and storage pipeline implemented; UI pending |
| 7 | Deduplication and history ordering | Core capture & storage | In progress — fingerprint dedupe and recency ordering implemented |
| 8 | Attachment store for images and large payloads | Core capture & storage | In progress — attachment store implemented; capture integration pending |
| 9 | Retention framework with configurable policy | Core capture & storage | In progress — approved pin-exempt 500-item/7-day policy implemented; user-editable settings pending |
| 10 | Global hotkey manager | Primary experience | Complete — Carbon registration, defaults, customization, conflict handling and in-app shortcuts implemented |
| 11 | Quick Popup shell | Primary experience | In progress — panel, list, previews, keyboard navigation and restore implemented; shortcut and final placement pending |
| 12 | Restore-to-clipboard behavior | Primary experience | Complete — multi-format restore, explicit paste, permission handling and own-write suppression implemented |
| 13 | Full Manager window shell | Primary experience | In progress — window, list/grid, previews, categories and bulk actions implemented; search and organization panes pending |
| 14 | Keyboard navigation and accessibility baseline | Primary experience | Planned — not started |
| 15 | Automatic category classifier | Organization | In progress — deterministic classifier, manual correction and search integration implemented; custom categories pending |
| 16 | Pinned items | Organization | Complete — pin state, retention exemption, UI indicators and actions implemented |
| 17 | Collections | Organization | In progress — CRUD, membership, filtering and manager UI implemented; manual QA pending |
| 18 | Tags | Organization | In progress — CRUD, normalisation, membership, filtering and manager UI implemented; manual QA pending |
| 19 | Settings window scaffolding | Organization | Complete — Settings window with general, history, exclusions, popup and shortcut tabs; launch-at-login pending |
| 20 | RTF and HTML representations | Format breadth | In progress — processing implemented; storage and restore pending |
| 21 | File and folder references | Format breadth | In progress — processing implemented; storage and restore pending |
| 22 | Color representations | Format breadth | In progress — processing implemented; storage and restore pending |
| 23 | Image thumbnails and preview performance | Format breadth | In progress — processing implemented; storage and restore pending |
| 24 | Search specification and decision record | Search | Complete — decision 0002 approved (no FTS, no OCR/code-aware) |
| 25 | Scoped search and filtering | Search | In progress — instant/fuzzy text, type/date/app/tag/collection filters implemented; tag/collection UI pending |
| 26 | Privacy controls, accessibility audit and performance benchmarks | Hardening & release | In progress — privacy controls, accessibility metadata, QA sweep and UI polish complete; XCTest/CI, macOS 10.13 runtime, VoiceOver and release-build benchmarks pending |
| 27 | Signing, notarization, packaging and compatibility matrix | Hardening & release | Planned — not started |

---

## Milestone 1 — Validation (Phases 1–3)

### Phase 1 — Toolchain and deployment-target validation

**Goal:** Prove the project can build for macOS 10.13 at all, before writing
product code.

- Determine which Xcode/Swift toolchain still supports a 10.13 deployment target.
- Decide and document the build environment in
  [`Development.md`](Development.md).
- Record the decision as an architecture decision record per
  [`Architecture.md`](Architecture.md) §18.

**Outputs:** toolchain notes, a recorded decision, updated CI runner pinning.
**Blockers:** none. **Note:** no claim of 10.13 runtime compatibility is made at
this stage — compiling is not testing.

### Phase 2 — Minimal AppKit menu-bar application scaffold

**Goal:** An AppKit app that runs as a menu-bar utility with no main window.

**Depends on:** Phase 1.

### Phase 3 — Pasteboard change detection and type enumeration prototype

**Goal:** Detect `NSPasteboard` changes safely off the main thread and enumerate
available type identifiers.

**Depends on:** Phase 2.
**Measures:** idle CPU, capture latency and missed changes on older hardware.
**Pending decision:** polling interval is a prototype value, not a requirement.

---

## Milestone 2 — Core capture and storage (Phases 4–9)

### Phase 4 — Clipboard domain model and capture pipeline skeleton

**Depends on:** Phase 3. Implements the logical model from
[`Architecture.md`](Architecture.md) §6 behind protocols (`ClipboardReading`,
later `ClipboardWriting`) so capture is testable.

### Phase 5 — SQLite persistence layer and schema migrations

**Depends on:** Phase 4. Serialized database queue, prepared statements,
transactional writes, versioned migrations, corruption handling. Database
placement under `~/Library/Application Support/OpenClipy/` per
[`Architecture.md`](Architecture.md) §7.

### Phase 6 — Text and URL capture

**Depends on:** Phases 4–5. First end-to-end slice: detect, normalize, persist,
display in a plain list.

### Phase 7 — Deduplication and history ordering

**Depends on:** Phase 6. Content fingerprinting, ordering and repeated-copy
behavior with tests at the policy boundaries.

### Phase 8 — Attachment store for images and large payloads

**Depends on:** Phase 5. Content-addressed filenames, atomic writes, orphan
cleanup only after reference checks.
**Pending decision:** maximum payload sizes and format fidelity
([`Agents.md`](../Agents.md) §12 item 4).

### Phase 9 — Retention framework with configurable policy

**Depends on:** Phases 7–8. Defaults are 500 items and 7 days, but the cleanup
precedence is **undecided**:
- delete on either limit or only both;
- whether pinned items bypass age cleanup;
- whether pinned items count toward the cap;
- whether users can change or disable limits.

Implement the policy as injectable, testable inputs — do not hard-code an
unapproved interpretation.

---

## Milestone 3 — Primary experience (Phases 10–14)

### Phase 10 — Global hotkey manager

**Depends on:** Phase 2. Carbon `RegisterEventHotKey` behind
`GlobalHotKeyManaging`, with conflict surfacing and clean unregistration.
**Pending decision:** the default shortcut (the earlier ⌘⇧V suggestion is only a
candidate) and whether shortcuts are user-configurable.

### Phase 11 — Quick Popup shell

**Depends on:** Phases 6, 9, 10. `NSPanel` versus `NSPopover` must be decided by
prototyping focus, outside-click dismissal, multiple displays and full-screen
behavior on 10.13+.
**Pending decisions:** size, placement, preview layout, dismissal rules,
list density.

### Phase 12 — Restore-to-clipboard behavior

**Depends on:** Phase 11. Writes available representations back to the general
pasteboard. Automatic paste into the previous app is a **separate, optional**
operation requiring Accessibility permission; it must not be the default and its
behavior is undecided.

### Phase 13 — Full Manager window shell

**Depends on:** Phases 9, 12. Split view with sidebar, searchable list and detail
pane, sharing services with the popup.

### Phase 14 — Keyboard navigation and accessibility baseline

**Depends on:** Phases 11, 13. Focus order, VoiceOver labels, contrast, keyboard
reachability of every core action.

---

## Milestone 4 — Organization (Phases 15–19)

### Phase 15 — Automatic category classifier

**Depends on:** Phases 6–7. Deterministic, explainable classification.
**Pending decision:** the final category taxonomy, and whether users can create
custom categories.

### Phase 16 — Pinned items

**Depends on:** Phase 9. Pin semantics must match retention behavior once decided.

### Phase 17 — Collections

**Depends on:** Phase 13. Many-to-many membership unless discovery proves
otherwise.

### Phase 18 — Tags

**Depends on:** Phase 17. Many-to-many, normalized names, preserved display
casing, optional color tokens.

### Phase 19 — Settings window scaffolding

**Depends on:** Phases 9, 10, 12. Groups for general, shortcuts, history,
monitoring, appearance, storage and about.
**Pending decision:** which settings exist is not finalized.

---

## Milestone 5 — Format breadth (Phases 20–23)

### Phase 20 — RTF and HTML representations

**Depends on:** Phase 6. Preserve rich representations, render safe plain previews,
never render untrusted HTML as active content.

### Phase 21 — File and folder references

**Depends on:** Phase 6. Store references, not file contents; state this clearly
in the interface.

### Phase 22 — Color representations

**Depends on:** Phase 6. Normalize colors across source apps and color spaces
where reliable.

### Phase 23 — Image thumbnails and preview performance

**Depends on:** Phase 8. Off-main-thread decoding, caching and measured memory
behavior on older Intel hardware.

---

## Milestone 6 — Search (Phases 24–25)

### Phase 24 — Search specification and decision record

**Depends on:** Phases 6–9, 15–18. Decide the search scope: instant text search,
fuzzy matching, filters, advanced queries, OCR and code-aware search. Record the
decision; do not add dependencies before it is approved.

### Phase 25 — Scoped search and filtering

**Depends on:** Phase 24. Candidate implementation: SQLite queries over an
indexed text column, with FTS availability and tokenizer behavior validated
against the SQLite versions present on supported macOS releases.

---

## Milestone 7 — Hardening and release (Phases 26–27)

### Phase 26 — Privacy controls, accessibility audit and performance benchmarks

**Depends on:** all prior phases. Pause/resume monitoring, app exclusions,
sensitive-content policy (no claim of perfect detection), full accessibility
audit, and measured CPU/memory/latency budgets.

### Phase 27 — Signing, notarization, packaging and compatibility matrix

**Depends on:** Phase 26.
**Pending decisions:** distribution channel, update strategy, signing identity,
supported OS matrix and final MVP acceptance criteria.

---

## How this roadmap is maintained

- Update a phase's status when work starts and when it is accepted.
- Add an entry to [`../CHANGELOG.md`](../CHANGELOG.md) for user-visible changes.
- Record consequential decisions in [`decisions/`](decisions/) before implementing
  them.
- Do not mark a phase complete on the basis of a compiling build alone; acceptance
  criteria in [`Architecture.md`](Architecture.md) §19 and
  [`Design.md`](Design.md) §12 apply.
