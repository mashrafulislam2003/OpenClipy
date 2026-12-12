# Open Questions — Decisions Requiring Approval

**Document status:** v1.0 — updated through Phase 25
**Phase:** 01 discovery, statuses maintained through release preparation
**Date:** 2026-12-12

Resolved items record the owner's decision. Open items are unresolved;
recommendations are engineering suggestions, not decisions. Implementation must
not silently pick an answer ([`../Agents.md`](../Agents.md) §12).

Status values: **Open** · **Blocked** (waiting on external validation) ·
**Closed** (record the decision and link to a `docs/decisions/` record).

| ID | Question | Blocks | Status |
|---|---|---|---|
| Q-01 | License and contribution terms | Public "open source" positioning, contribution intake | **Closed** — MIT approved by the owner (2026-12-12) |
| Q-02 | Search scope and indexing strategy | Search UI, MVP scope | **Closed** — instant, fuzzy and filtered search approved; OCR/code-aware excluded |
| Q-03 | Popup behavior and layout | Popup implementation (phase 11) | Open |
| Q-04 | Restore-only vs auto-paste, and permission UX | Core retrieval flow (phase 12) | **Closed** — `↩` pastes directly, `⌘C` copies, Accessibility-gated paste |
| Q-05 | Content fidelity and payload size limits | Capture limits, attachment policy | Open |
| Q-06 | Monitoring interval, exclusions and sensitive-type handling | Capture policy (phases 3, 26) | **Partially resolved** — exclusions, sensitive filtering, concealed types and pause implemented (0008, 0009); polling interval still a candidate |
| Q-07 | Retention precedence and pinned-item semantics | Cleanup implementation (phase 9) | **Closed** — pins exempt from age and count |
| Q-08 | Backup, export/import and database encryption | Storage settings, documentation | Open |
| Q-09 | Organization scope and category taxonomy | Categories, collections, tags (phases 15–18) | **Mostly resolved** — system taxonomy (0003) and collections/tags (0004) approved; custom categories open |
| Q-10 | Launch at login, menu-bar behavior, appearance and settings structure | Settings design (phase 19) | **Mostly resolved** — Settings window, monitoring, history, exclusions, popup and shortcuts approved (0008); launch at login and themes open |
| Q-11 | Distribution, signing/notarization and updates | Release process (phase 27) | **Partially resolved** — unsigned Intel DMG built for local verification; Developer ID signing, notarization, publishing and updates open |
| Q-12 | Project naming and trademark clearance | Public branding, repository name | Open |
| Q-13 | MVP scope, acceptance criteria and the 10.13 fallback | All implementation phases | Open |
| Q-14 | Default shortcut and shortcut customization | Hotkey + settings (phase 10) | **Closed** — ⌥⌘V popup, ⌥⌘M manager, user-editable |
| Q-15 | Numeric performance and quality targets | Performance claims, exit criteria | Open |
| Q-16 | Localization and first-release accessibility scope | UI text, QA matrix | Open |
| Q-17 | Universal Clipboard capture behavior | Capture policy, privacy | Open |
| Q-18 | Support channels and community configuration | Support docs, repository settings | Open |

---

## Q-01 — License and contribution terms

**Decision (approved by the product owner, 2026-12-12):** MIT License. Copyright
(c) 2026 Md. Ashraful Islam. Contributions are accepted under the same MIT terms;
there is no CLA. See [`../LICENSE`](../LICENSE) and
[`../CONTRIBUTING.md`](../CONTRIBUTING.md).

**Context:** `LICENSE` is a pending notice; default copyright applies. Without a
license the project is not open source in a legal sense and contributions cannot be
accepted under clear terms. Competitors use MIT (Maccy, Clipy).

**Options:**
- A. Permissive (MIT/Apache-2.0) — maximum reuse, familiar to contributors.
- B. Copyleft (GPL/AGPL) — derived work must remain open.
- C. Source-available/custom terms — restricts commercial reuse.
- D. Remain unlicensed — cannot honestly be called open source.

**Recommendation (non-binding):** A permissive license, with an explicit
contributor policy. Requires owner approval and legal sanity check.

**Impact if unresolved:** README/LICENSE caveats stay; no external contributions;
no distribution.

## Q-02 — Search scope and indexing strategy

**Decision (approved by the Phase 11 task, 2026-12-12):** implement instant
case/diacritic-folded text search, fuzzy subsequence matching and content-type,
date, application, tag and collection filters; do not use FTS; do not implement
OCR or code-aware search. Record:
[`decisions/0002-search-scope.md`](decisions/0002-search-scope.md).

**Context:** `Architecture.md` §9 lists candidate capabilities (instant text,
fuzzy, filters, OCR, code-aware) but none are approved. SQLite FTS availability
varies by macOS version and must be validated on 10.13.

**Options:**
- A. Literal substring search over text/preview at MVP scale (simple, proven).
- B. SQLite FTS with tokenizer validation across supported OS versions.
- C. Fuzzy matching and ranked relevance.
- D. Add OCR and code-aware filtering (high cost, availability-gated).

**Recommendation (non-binding):** A for the MVP, B as the next step, and treat
C/D as separate approved increments.

**Outcome:** implemented in `SearchMatcher`, `ClipboardSearchService` and the
repository candidate query. Tag/collection filter UI remains deferred with the
organization features (Q-09).

## Q-03 — Popup behavior and layout

**Context:** `Design.md` §4.1/§11 leaves size, placement, preview pane and
dismissal undecided; `Architecture.md` §4.2 leaves `NSPanel` vs `NSPopover` open.

**Options:**
- A. `NSPanel`, centered near the active screen, fixed width, preview toggle.
- B. `NSPanel` anchored to the pointer.
- C. `NSPopover` anchored to the menu-bar item.
- Each with dismissal variants (Escape only, outside click, focus loss).

**Recommendation (non-binding):** Prototype A and B on 10.13–current before
deciding; default to outside-click + Escape dismissal.

**Impact if unresolved:** phase 11 cannot start; keyboard-first promise is
underspecified.

## Q-04 — Restore-only vs automatic paste

**Decision (approved by the Phase 14 task, amended 2026-12-12):** `↩`/`Enter` in
the popup pastes the selected item into the previous app directly (Windows-style);
`⌘C` copies to the clipboard only. The manager exposes paste through its context
menu. Paste requests Accessibility only when invoked and is blocked under secure
input. Record:
[`decisions/0005-paste-behavior.md`](decisions/0005-paste-behavior.md).

**Context:** Two distinct operations exist (restore to clipboard; paste into the
previous app). Automatic paste requires Accessibility permission and can fail in
secure input contexts. `Design.md` §6 warns against surprising behavior.

**Options:**
- A. Restore-only by default; paste available as an explicit action.
- B. Auto-paste by default; restore available as a modifier.
- C. User-selectable default behavior.

**Recommendation (non-binding):** A for the MVP, with C later; never prompt for
Accessibility until the user requests paste.

**Outcome:** implemented in `ClipboardPasteService`, both UI surfaces and the
own-write suppression path.

## Q-05 — Content fidelity and payload size limits

**Context:** The product intends broad format support, but "support" must define
what is stored, restored and rejected. No limits are approved.

**Options:**
- A. Text 1 MB, images 25 MB, files referenced only (example shape, not a proposal
  of exact numbers).
- B. Higher limits with attachment streaming and disk-space checks.
- C. No hard limits; rely on retention cleanup.

**Recommendation (non-binding):** explicit per-type limits with clear user feedback
and a documented rejection path; exact values to be set with measurement.

**Impact if unresolved:** capture can fill disk or silently drop content; US-001,
US-003 and NFR-DATA-01 stay untestable.

## Q-06 — Monitoring interval, exclusions and sensitive content

**Partial decision (approved by the Phase 17–18 tasks, 2026-12-13):** application
and content-type exclusions, always-ignored concealed/transient types, best-effort
secret filtering and pause/resume controls (decisions 0008, 0009). The 0.5 s
polling interval remains a candidate, not a final requirement.

**Context:** A polling interval was suggested (0.5–1.0 s) but is not a requirement.
Competitors ignore `TransientType`/`ConcealedType`/`AutoGeneratedType` and specific
password-manager types; app exclusions need a defined mechanism.

**Options:**
- A. 500 ms default, user-adjustable; ignore-list seeded with standard types.
- B. Adaptive interval based on activity.
- C. Event-driven where the OS permits, polling otherwise.

**Recommendation (non-binding):** A for the MVP, benchmarked on old hardware;
exclusions by bundle identifier; never claim complete secret detection.

**Impact if unresolved:** privacy behavior is undefined; phase 3 and 26 blocked.

## Q-07 — Retention precedence and pinned-item semantics

**Decision (approved by the product owner, 2026-12-12):** pinned items are exempt
from both age and count cleanup; the 500-item cap applies to unpinned entries
only. Record: [`decisions/0001-pinned-item-retention.md`](decisions/0001-pinned-item-retention.md).

**Context:** Defaults are 500 items / 7 days. Undecided: delete on either limit or
both; whether pins bypass age cleanup; whether pins count toward the cap; whether
limits are user-editable.

**Options:**
- A. Delete when **either** limit is exceeded; pins exempt from both age and count.
- B. Delete when **both** limits are exceeded; pins exempt from age only.
- C. Pins exempt from age, still counted toward the cap.
- D. No pin exemptions; pins only affect ordering.

**Outcome:** implemented in `RetentionManager` and enforced by the history
service on capture and on explicit cleanup. Risk R-04 is mitigated.

**Impact if unresolved:** (historical) risk R-04; destructive cleanup could not
ship; US-011/US-016 untestable.

## Q-08 — Backup, export/import and encryption

**Context:** Users may want to move or back up history; SQLite may contain
sensitive text. No encryption is promised.

**Options:**
- A. No export in the first release; document the data directory.
- B. Plain JSON/archive export with explicit warnings.
- C. Encrypted export and/or encrypted database.

**Recommendation (non-binding):** A initially, then B with clear warnings; do not
claim encryption unless implemented and tested (C requires its own decision).

**Impact if unresolved:** settings storage section stays informational; support
load for "how do I move my history".

## Q-09 — Organization scope and category taxonomy

**Partial decision (approved by the Phase 12 task, 2026-12-12):** fixed system
categories Text, Rich Text, HTML, Image, Link, File, Color, Code, Email and
Phone, with automatic assignment and manual correction (decision 0003).
Collections and tags were approved by the Phase 13 task (decision 0004):
many-to-many membership, manual assignment, normalised unique tags, deletion
keeps items. Records:
[`decisions/0003-category-taxonomy.md`](decisions/0003-category-taxonomy.md),
[`decisions/0004-organization-model.md`](decisions/0004-organization-model.md).
Only custom categories remain open.

**Context:** Categories are system-managed; collections and tags are user-managed.
The final taxonomy, custom-category support, and collection/tag UX are open.

**Options:**
- A. Fixed taxonomy (Text, Rich Text, Image, Link, File, Code, Color); no custom
  categories; collections and tags both present.
- B. Fixed taxonomy plus user-created categories.
- C. Collections only (skip tags) to reduce complexity.

**Recommendation (non-binding):** A; validate tag usage in usability testing before
expanding to B.

**Outcome:** automatic categorization, collections and tags are implemented;
only custom categories remain open.

## Q-10 — Launch at login, menu-bar behavior, appearance and settings structure

**Partial decision (approved by the Phase 15 task, 2026-12-12):** history item
limit and retention days are user-editable from the manager Organize menu and
persisted in preferences (decision 0006). Launch at login, appearance and the
full settings window remain open.

**Partial decision (approved by the Phase 17 task, 2026-12-12):** a native
Settings window with General, History, Exclusions, Popup and Shortcuts tabs,
persisted and validated (decision 0008). Launch at login, full appearance themes
and storage-location editing remain open.

**Context:** Menu-bar utility behavior is assumed but not finalized; settings
groups and the light/dark/custom appearance model are proposed only
(`Design.md` §9, §11).

**Options:**
- A. Menu-bar only, launch at login optional, six settings groups as proposed,
  system appearance only.
- B. Menu-bar plus Dock icon option; explicit light/dark override.
- C. Minimal settings (history, shortcut, privacy) and system appearance for the MVP.

**Recommendation (non-binding):** C for the MVP, then A.

**Impact if unresolved:** settings shell and first-run experience undefined.

## Q-11 — Distribution, signing/notarization and updates

**Partial decision (Phase 25, 2026-12-12):** an unsigned, ad-hoc-signed Intel DMG
is built and launch-verified locally for testing; the signed/notarized process is
documented but not executed. CI has a manual unsigned packaging workflow. Developer
ID signing, notarization, publishing and updates remain open.

**Context:** No channel is chosen. Maccy warns about impersonation sites; Clipy
documents signing/Accessibility implications. Unsigned builds trigger Gatekeeper
and repeated permission prompts.

**Options:**
- A. Developer ID signing + notarization, direct download, manual updates.
- B. Mac App Store (sandbox constraints).
- C. Homebrew cask distribution alongside direct download.

**Recommendation (non-binding):** A before any public binary; decide updates
separately; App Store only after sandbox validation.

**Impact if unresolved:** no public release; R-15/R-06 worsen.

## Q-12 — Project naming and trademark clearance

**Context:** "OpenClipy" resembles an existing product name (Clipy) and the
ClipMenu lineage. Naming validation was already flagged as open in `Agents.md` §12.

**Options:**
- A. Keep "OpenClipy" after a trademark search.
- B. Rename before publishing binaries and marketing.
- C. Keep the repository name but use a distinct product name.

**Recommendation (non-binding):** perform the search now, before branding assets
and domains are bought.

**Impact if unresolved:** renamed artifacts, broken links and wasted branding work.

## Q-13 — MVP scope, acceptance criteria and the 10.13 fallback

**Context:** [`MVP_SCOPE.md`](MVP_SCOPE.md) proposes the first release. Q-13 also
covers what happens if the 10.13 toolchain proves impossible (R-01).

**Options:**
- A. Approve the proposed MVP as written.
- B. Approve a smaller MVP (text/URL only, popup only).
- C. Approve a larger MVP (add collections/tags/format breadth).
- D. If 10.13 is unachievable: raise the minimum to the oldest buildable version
  and update the positioning, or pause until a toolchain is available.

**Recommendation (non-binding):** A now; resolve D only after phase 1 evidence.

**Impact if unresolved:** no implementation phase can start responsibly.

## Q-14 — Default shortcut and shortcut customization

**Decision (approved by the Phase 16 task, 2026-12-12):** `⌥⌘V` opens the popup
and `⌥⌘M` the manager; both are configurable and persisted. Record:
[`decisions/0007-shortcuts.md`](decisions/0007-shortcuts.md).

**Context:** ⌘⇧V is only a candidate and conflicts are common (Clipy uses ⇧⌘V for
its main menu; system shortcuts vary).

**Options:**
- A. ⌘⇧V default, configurable.
- B. ⌥⌘V default, configurable.
- C. No default; prompt on first launch.

**Recommendation (non-binding):** A with a first-run conflict check and a clear
fallback to the menu bar.

**Outcome:** implemented with Carbon hotkeys, a recorder sheet, conflict handling
and menu-bar fallback.

## Q-15 — Numeric performance and quality targets

**Context:** PRD §8 defines metrics without targets. Without numbers, exit criteria
and marketing claims are subjective.

**Options:**
- A. Set budgets after phase 3 measurements (recommended ordering).
- B. Adopt competitor-derived numbers now (no verified baseline).
- C. Keep targets qualitative.

**Recommendation (non-binding):** A — measure first, then approve budgets.

**Impact if unresolved:** MVP exit criterion 5 is unverifiable; performance claims
are unsubstantiated.

## Q-16 — Localization and accessibility scope

**Context:** Accessibility is a confirmed requirement; localization is not defined.
VoiceOver coverage and language support affect UI structure and testing.

**Options:**
- A. English UI, full keyboard + VoiceOver labels for core flows.
- B. English + one or two languages at launch.
- C. String catalog prepared for localization but untranslated.

**Recommendation (non-binding):** A with C's structure in place.

**Impact if unresolved:** UI copy and QA scope unclear; accessibility regressions
likely (R-18).

## Q-17 — Universal Clipboard capture

**Context:** Copies from other Apple devices may arrive via Universal Clipboard.
Raycast saves them only after paste by default and offers explicit handling; Maccy
documents an ignore type.

**Options:**
- A. Capture immediately like local copies.
- B. Save only after the item is used (Raycast-like).
- C. Ignore by default, with an opt-in.

**Recommendation (non-binding):** C or B; do not surprise users with cross-device
history.

**Impact if unresolved:** privacy expectations and capture policy unclear.

## Q-18 — Support channels and community configuration

**Context:** SUPPORT.md states Discussions is not enabled; issue templates exist.
Maintainer capacity is limited (R-11).

**Options:**
- A. Issues only.
- B. Enable Discussions for questions, issues for defects.
- C. Issues + a lightweight FAQ page.

**Recommendation (non-binding):** A until there is review capacity; add B later.

**Impact if unresolved:** support documentation promises nothing, which is
acceptable short-term but should be revisited before public release.

---

## Closing a question

1. Record the decision and rationale in `docs/decisions/NNNN-*.md`
   ([`Architecture.md`](Architecture.md) §18).
2. Update the affected documents (`PRD`, `MVP_SCOPE`, `USER_STORIES`, `Roadmap`).
3. Change the status here to **Closed** with a link to the record.
4. Do not close a question retroactively to match code that already assumed an
   answer.
