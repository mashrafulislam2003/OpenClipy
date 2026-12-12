# User Stories — OpenClipy

**Document status:** Draft v0.1 — awaiting product-owner review
**Phase:** 01 — Product Discovery & Requirements
**Date:** 2026-12-12

Priorities use MoSCoW and are **proposals** until approved. Status for every story
is **Planned — not started**. Acceptance criteria describe intended behavior, not
verified behavior; none of this is implemented or tested.

Legend: **Must** = MVP candidate · **Should** = near-term after MVP · **Could** =
later release · **Won't** = explicitly out of scope for the first release.

Related: [`PRD.md`](PRD.md), [`MVP_SCOPE.md`](MVP_SCOPE.md),
[`OPEN_QUESTIONS.md`](OPEN_QUESTIONS.md).

---

## Epic A — Capture

### US-001 — Capture plain text automatically
**As** a daily Mac user, **I want** copied text remembered automatically, **so that** I can reuse something I copied earlier.
**Priority:** Must · **Status:** Planned — not started

- **Given** monitoring is active and I copy text in any app
  **When** the pasteboard change is detected
  **Then** exactly one new history entry appears with a safe, truncated preview.
- **Given** the same text is copied twice
  **When** deduplication runs
  **Then** behavior follows the approved dedupe policy (one entry moved to top, or an accepted alternative).
- **Given** a very large text payload
  **When** it is captured
  **Then** capture does not block the UI and obeys the approved size policy.

### US-002 — Preserve rich text representations
**As** a writer, **I want** copied rich text and HTML kept alongside plain text, **so that** pasting back into a rich editor keeps formatting.
**Priority:** Should · **Status:** Planned — not started

- **Given** an app puts RTF and/or HTML on the pasteboard
  **When** the item is captured
  **Then** the entry stores those representations and shows a plain-text preview.
- **Given** an entry with HTML
  **When** it is previewed
  **Then** the HTML is never rendered as active content.

### US-003 — Capture images
**As** a designer, **I want** copied images in history with a small preview, **so that** I can re-paste an asset without finding the source file.
**Priority:** Should · **Status:** Planned — not started

- **Given** I copy an image representation
  **When** capture completes
  **Then** the binary is stored as an attachment outside SQLite and a thumbnail is shown.
- **Given** multiple image representations for one copy
  **When** captured
  **Then** the entry remains a single history item preserving the best available representation.

### US-004 — Capture links
**As** a researcher, **I want** copied URLs recognized, **so that** I can find and open them later.
**Priority:** Should · **Status:** Planned — not started

- **Given** a copied URL
  **When** displayed
  **Then** it is typed as a link and shows a readable host or title when available.
- **Given** the same URL copied as both text and URL type
  **When** captured
  **Then** it appears once, not twice.

### US-005 — Capture file and folder references
**As** a developer, **I want** copied files shown as references, **so that** I can paste the file again without storing a duplicate copy.
**Priority:** Could · **Status:** Planned — not started

- **Given** a copied file or folder reference
  **When** displayed
  **Then** the UI states it is a reference, not a stored copy of the contents.
- **Given** the source file has moved
  **When** I restore the reference
  **Then** the failure is reported clearly rather than silently doing nothing.

### US-006 — Capture colors
**As** a designer, **I want** copied color values shown as a swatch, **so that** I can identify and reuse them.
**Priority:** Could · **Status:** Planned — not started

- **Given** a supported color pasteboard type
  **When** captured
  **Then** a swatch and readable value are shown; unsupported color types fall back to text.

### US-007 — Ignore transient and concealed content
**As** a privacy-conscious user, **I want** password-manager and transient copies ignored, **so that** secrets do not land in history.
**Priority:** Should · **Status:** Planned — not started
**Depends on:** Q-06 (monitoring and exclusion policy)

- **Given** a pasteboard item marked concealed, transient or auto-generated
  **When** monitoring detects it
  **Then** no history entry is created and no payload is logged.
- **Given** the ignore list is configurable
  **When** I add an app-specific type
  **Then** copies carrying only that type are skipped.
- **Given** this filtering is active
  **When** the UI describes it
  **Then** it does not claim to catch every password or secret.

### US-008 — Pause and resume monitoring
**As** a user handling sensitive work, **I want** a visible pause control, **so that** nothing is captured while I handle confidential material.
**Priority:** Must · **Status:** Planned — not started

- **Given** monitoring is active
  **When** I pause from the menu bar or popup
  **Then** the state is visibly indicated in both surfaces and polling stops.
- **Given** monitoring is paused
  **When** I copy something
  **Then** nothing is added to history.
- **Given** I resume
  **When** the next change occurs
  **Then** capture resumes without duplication of the last pre-pause item.

---

## Epic B — History and storage

### US-009 — Browse recent history
**As** a user, **I want** a chronological list of copies, **so that** I can find the item I copied moments ago.
**Priority:** Must · **Status:** Planned — not started

- **Given** history contains entries
  **When** I open the popup
  **Then** the most recent entry is selected and the list shows type, preview and time.
- **Given** history is empty
  **When** I open either surface
  **Then** an empty state explains how capture works.

### US-010 — Retain history across restarts
**As** a user, **I want** history to survive quitting and rebooting, **so that** yesterday's copy is still available.
**Priority:** Must · **Status:** Planned — not started

- **Given** entries exist on disk
  **When** the app relaunches
  **Then** history is available before monitoring starts and capture waits for storage readiness.
- **Given** the database is corrupt
  **When** the app starts
  **Then** it reports the problem without deleting recoverable data.

### US-011 — Apply default limits
**As** a typical user, **I want** sensible limits, **so that** history does not grow forever.
**Priority:** Must · **Status:** Planned — not started
**Depends on:** Q-07 (cleanup precedence and pins)

- **Given** the defaults (500 items, 7 days)
  **When** limits are exceeded
  **Then** cleanup follows the approved rule set, not an invented one.
- **Given** an item was removed by retention
  **When** I look for it
  **Then** the app can explain that it aged out or exceeded the cap.
- **Given** pinned items exist
  **When** cleanup runs
  **Then** their treatment matches the approved policy.

### US-012 — Clear history deliberately
**As** a user, **I want** to clear all or selected history, **so that** I can remove sensitive material.
**Priority:** Must · **Status:** Planned — not started

- **Given** I choose to clear everything
  **When** I confirm
  **Then** entries and unreferenced attachments are removed, and the action is not easily done by accident.
- **Given** I delete one entry
  **When** it is referenced by a collection
  **Then** relationships are cleaned up consistently.

### US-013 — Understand storage use
**As** a privacy-focused user, **I want** to see where data lives and how much space it takes, **so that** I can manage or remove it.
**Priority:** Should · **Status:** Planned — not started

- **Given** the settings storage section
  **When** opened
  **Then** it shows the resolved data directory and approximate usage without exposing payloads.

### US-014 — Recover from storage failure
**As** a user, **I want** clear recovery guidance, **so that** a disk or database problem does not silently destroy history.
**Priority:** Should · **Status:** Planned — not started

- **Given** insufficient disk space or an unwritable attachment directory
  **When** capture fails
  **Then** the failure is surfaced with an actionable message and history remains readable.

---

## Epic C — Organization

### US-015 — See automatic categories
**As** a user, **I want** entries classified by type, **so that** I can narrow the list without manual work.
**Priority:** Should · **Status:** Planned — not started
**Depends on:** Q-09 (organization scope and taxonomy)

- **Given** a captured text, link, image or file item
  **When** it is persisted
  **Then** a deterministic category is assigned and visible in both surfaces.
- **Given** classification uncertainty
  **When** no rule matches
  **Then** the item falls back to a generic category rather than disappearing.

### US-016 — Pin important items
**As** a user, **I want** to pin entries, **so that** frequently used snippets stay reachable.
**Priority:** Must · **Status:** Planned — not started
**Depends on:** Q-07

- **Given** an unpinned entry
  **When** I pin it
  **Then** it appears in a Pinned section and keeps its pin state across restarts.
- **Given** retention cleanup runs
  **When** a pinned item is considered
  **Then** it is handled exactly as the approved retention policy states.

### US-017 — Group items into collections
**As** a designer, **I want** named collections, **so that** I can keep project assets together.
**Priority:** Should · **Status:** Planned — not started

- **Given** existing entries
  **When** I create a collection and add items
  **Then** membership is many-to-many and entry identity is preserved.
- **Given** a collection is deleted
  **When** I confirm
  **Then** entries remain in history unless I also delete them.

### US-018 — Tag items
**As** a researcher, **I want** flexible tags, **so that** I can cross-reference items across collections.
**Priority:** Could · **Status:** Planned — not started

- **Given** an entry
  **When** I add tags with different casing
  **Then** names normalize consistently while display casing is preserved.
- **Given** a tag is removed
  **When** it has no remaining entries
  **Then** it disappears from filters without affecting entries.

### US-019 — Find a known item quickly
**As** a user, **I want** to filter by category or pin state, **so that** I can jump to a group without searching text.
**Priority:** Should · **Status:** Planned — not started

- **Given** the popup filter control
  **When** I choose a category
  **Then** the list shows only matching entries and keyboard navigation still works.

### US-020 — Work across surfaces consistently
**As** a user, **I want** changes in one surface reflected in the other, **so that** I do not have to redo organization work.
**Priority:** Must · **Status:** Planned — not started

- **Given** I pin an item in the popup
  **When** I open the manager
  **Then** the item is pinned there too, without a refresh action.

---

## Epic D — Search

### US-021 — Search history by text
**As** a user, **I want** to type a few characters and see matches, **so that** I can find something without scrolling.
**Priority:** Must (scope pending Q-02) · **Status:** Planned — not started

- **Given** a search query
  **When** I type
  **Then** results update without blocking the UI, showing preview and type.
- **Given** no matches
  **When** the query is complete
  **Then** an empty-result state explains that nothing matched.

### US-022 — Filter results
**As** a developer, **I want** to combine a query with type, date and source filters, **so that** I can isolate the item I mean.
**Priority:** Should · **Status:** Planned — not started

- **Given** an active query
  **When** I add a type filter
  **Then** the result set narrows consistently and filters are visibly removable.

### US-023 — Search images and code
**As** a power user, **I want** OCR and code-aware search, **so that** I can find screenshots and snippets by content.
**Priority:** Could · **Status:** Planned — not started
**Depends on:** Q-02

- **Given** OCR is enabled
  **When** an image is captured
  **Then** recognized text is indexed on-device and remains local.
- **Given** OCR is disabled or unavailable on the OS
  **When** searching
  **Then** image entries still appear by metadata without errors.

---

## Epic E — Retrieval and restoration

### US-024 — Open the popup with a shortcut
**As** a keyboard user, **I want** one global shortcut, **so that** history is always one keystroke away.
**Priority:** Must · **Status:** Planned — not started
**Depends on:** Q-14 (default shortcut and customization)

- **Given** the app is running
  **When** I press the shortcut from any app
  **Then** the popup appears over the current context and receives keyboard focus.
- **Given** the shortcut is already taken by the system
  **When** registration fails
  **Then** I am told clearly and no unexpected shortcut is substituted.

### US-025 — Navigate entirely by keyboard
**As** a keyboard user, **I want** arrows, typing, Enter and Escape to work predictably, **so that** I never need the mouse.
**Priority:** Must · **Status:** Planned — not started

- **Given** the popup is open
  **When** I use arrow keys, type to filter, press Enter
  **Then** selection moves, filtering applies, and the chosen item is restored per approved behavior.
- **Given** I press Escape
  **When** the popup is focused
  **Then** it closes without changing the clipboard.

### US-026 — Restore an item to the clipboard
**As** a user, **I want** the selected item back on the clipboard, **so that** I can paste it myself.
**Priority:** Must · **Status:** Planned — not started

- **Given** an entry with several representations
  **When** I restore it
  **Then** the available representations are written so the target app can choose the richest one.
- **Given** only some representations can be restored
  **When** I restore it
  **Then** the app still restores what it can and does not corrupt the pasteboard.

### US-027 — Paste into the previous app (optional)
**As** a power user, **I want** an explicit paste action, **so that** I can skip the extra keystroke.
**Priority:** Could · **Status:** Planned — not started
**Depends on:** Q-04 (restore vs auto-paste), Q-06 (sensitive-content handling)

- **Given** Accessibility permission is granted
  **When** I choose the paste action
  **Then** the item is restored and paste is triggered in the previously active app.
- **Given** permission is denied
  **When** I choose the paste action
  **Then** the app explains the requirement, offers restore-only, and never prompts implicitly.
- **Given** secure input is active
  **When** paste is attempted
  **Then** the failure is reported rather than silently misdirected.

### US-028 — Manage history in the full window
**As** a user, **I want** a larger window with sidebar and preview, **so that** I can review and organize comfortably.
**Priority:** Must · **Status:** Planned — not started

- **Given** a large history
  **When** I open the manager
  **Then** the list remains responsive and the detail pane shows the selected item's metadata.
- **Given** a small laptop display
  **When** I resize the window
  **Then** essential controls remain reachable.

### US-029 — Identify items by type at a glance
**As** a user, **I want** type-appropriate previews, **so that** I can distinguish entries without opening them.
**Priority:** Should · **Status:** Planned — not started

- **Given** image, link, file, code or color entries
  **When** listed
  **Then** each shows the preview described in Design.md §5 without decoding full-resolution images on the main thread.

### US-030 — Reuse the last copied item after clearing
**As** a user, **I want** restoration not to re-capture my own restores into duplicate entries, **so that** history stays clean.
**Priority:** Should · **Status:** Planned — not started

- **Given** I restore an existing entry
  **When** the pasteboard changes
  **Then** the change is attributed correctly and does not create a confusing duplicate.

---

## Epic F — Privacy, settings and lifecycle

### US-031 — See monitoring status
**As** a privacy-conscious user, **I want** a persistent, honest indicator, **so that** I know when capture is active.
**Priority:** Must · **Status:** Planned — not started

- **Given** monitoring is on, paused or failed
  **When** I look at the menu bar or popup header
  **Then** the state is distinguishable in text, not color alone.

### US-032 — Exclude applications
**As** a user, **I want** to exclude specific apps, **so that** their copies never enter history.
**Priority:** Should · **Status:** Planned — not started
**Depends on:** Q-06

- **Given** an excluded app
  **When** I copy from it
  **Then** no entry appears and no payload is logged.
- **Given** I remove an exclusion
  **When** I copy again
  **Then** capture resumes normally.

### US-033 — Configure history limits
**As** a user, **I want** to change limits and retention, **so that** I can trade history depth against disk use.
**Priority:** Should · **Status:** Planned — not started
**Depends on:** Q-07, Q-08

- **Given** the settings screen
  **When** I change the limit
  **Then** the new policy applies consistently to both surfaces and cleanup.

### US-034 — Change the shortcut
**As** a user, **I want** to rebind the popup shortcut, **so that** it does not conflict with my tools.
**Priority:** Could · **Status:** Planned — not started
**Depends on:** Q-14

- **Given** the shortcut settings
  **When** I record a new combination
  **Then** registration failure is reported and the old shortcut stays valid.

### US-035 — Reach on-device help and about info
**As** a user, **I want** version and data-location information, **so that** I can troubleshoot locally.
**Priority:** Should · **Status:** Planned — not started

- **Given** the About/diagnostics area
  **When** I inspect it
  **Then** it shows app version, OS build, storage path and no clipboard content.

### US-036 — Start with the app at login
**As** a daily user, **I want** OpenClipy available after login, **so that** capture is never missed.
**Priority:** Could · **Status:** Planned — not started
**Depends on:** Q-10

- **Given** launch-at-login is enabled
  **When** I log in
  **Then** the menu-bar app starts without showing a window.
- **Given** it is disabled
  **When** I log in
  **Then** nothing starts automatically.

---

## Epic G — Quality, compatibility and accessibility

### US-037 — Use OpenClipy on macOS 10.13
**As** a legacy Mac owner, **I want** the app to run on High Sierra, **so that** I am not excluded by a modern-OS requirement.
**Priority:** Must (validated or the claim is withdrawn) · **Status:** Planned — not started
**Depends on:** Phase 1 toolchain validation (R-01)

- **Given** a supported 10.13 installation
  **When** I launch the app
  **Then** core capture, popup and restore work without newer-API crashes.
- **Given** a capability is unavailable on 10.13
  **When** the feature is used
  **Then** a documented fallback or a clear "unavailable" state is shown.

### US-038 — Complete core tasks with VoiceOver
**As** a VoiceOver user, **I want** labelled controls and logical focus, **so that** I can manage history independently.
**Priority:** Must · **Status:** Planned — not started

- **Given** VoiceOver is running
  **When** I open the popup
  **Then** entries announce type, preview and pin state, and actions are reachable.
- **Given** a destructive action
  **When** focused
  **Then** it is announced distinctly from restore.

### US-039 — Trust that no clipboard data leaves the Mac
**As** a business user, **I want** zero network transmission of content, **so that** confidential material stays confidential.
**Priority:** Must · **Status:** Planned — not started

- **Given** the app is running normally
  **When** clipboard content is captured, stored or restored
  **Then** no outbound network request carries it, and diagnostics contain no payload.

### US-040 — Recover from permission and hotkey failures
**As** a user, **I want** clear messages when something is blocked, **so that** I can fix it myself.
**Priority:** Should · **Status:** Planned — not started

- **Given** a denied permission or a hotkey conflict
  **When** the condition is detected
  **Then** the app explains what is needed and how to change it, with a usable fallback (restore-only, menu-bar access).

---

## Priorities summary

| Priority | Story IDs |
|---|---|
| Must (MVP candidates) | US-001, 008, 009, 010, 011, 012, 016, 020, 021*, 024, 025, 026, 028, 031, 037, 038, 039 |
| Should | US-002, 003, 004, 007, 013, 014, 015, 017, 019, 022, 029, 030, 032, 033, 035, 040 |
| Could | US-005, 006, 018, 023, 027, 034, 036 |
| Won't (first release) | Cloud sync, accounts, iOS apps, AI/LLM features, telemetry, OCR-by-default, import/export before Q-08 is approved |

\* US-021 is a Must **only if** the owner approves a basic search scope (Q-02).
Otherwise the first release ships recency + category filtering and search moves to
the next milestone. See [`MVP_SCOPE.md`](MVP_SCOPE.md).
