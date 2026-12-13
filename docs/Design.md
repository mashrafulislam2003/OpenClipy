# OpenClipy — Product & UI Design Specification

**Document status:** v1.0 — implementation through Phase 25 (pre-release)  
**Design principle:** Fast at the point of capture; powerful when managing history.

> **Implementation status (Phase 25):** the popup, manager and settings are
> implemented in AppKit. Capture covers text, RTF, HTML, URLs, images, files and
> colors with multiple representations; history, search, categories, pins,
> collections, tags, restore, explicit Accessibility-gated paste and configurable
> shortcuts are in place. Settings cover monitoring, history, exclusions, popup
> behavior, shortcuts and privacy controls. Accessibility labels/identifiers are
> implemented across the surfaces; VoiceOver and manual keyboard audits remain
> outstanding.
>
> Phase 23 polish tightened the popup preview, fixed dynamic appearance colors on
> grid cards/separators, and added an exclusions empty state. Phase 24–25 added no
> visual redesign: MIT license, complete documentation, screenshots and an unsigned
> local DMG. Phase 26 redesigned the Full Manager as a dark-tuned dashboard
> (colored category tiles, tag chips, hover row actions, floating preview card and
> paste CTA) while preserving the native split view and accessibility contracts;
> see [`decisions/0011-manager-dark-dashboard.md`](decisions/0011-manager-dark-dashboard.md).
> Phase 27 reworked both primary surfaces against Linkhiv's actual product UI:
> the Manager became a three-column Linkhiv-style Library (type sidebar, metadata
> rows, notes, per-item shortcuts, floating preview) and the Quick Popup became a
> top-centered Clipboard Island rail. Schema v2 adds notes, image/file metadata,
> screenshot history and per-item shortcuts; see
> [`decisions/0012-linkhiv-experience.md`](decisions/0012-linkhiv-experience.md).
> Signed distribution remains pending. See
> [`QA_REPORT.md`](QA_REPORT.md), [`USABILITY_TEST_RESULTS.md`](USABILITY_TEST_RESULTS.md)
> and [`Release.md`](Release.md).

## 1. Product experience

OpenClipy is a native macOS clipboard manager designed to make clipboard history immediately useful without forcing users into a complex workflow.

The experience has two complementary surfaces:

1. **Quick Popup:** a compact floating interface opened by a configurable global keyboard shortcut. It is optimized for finding and reusing a recent item with minimal interruption.
2. **Full Manager:** a separate application window for searching, organizing, reviewing and maintaining a larger clipboard history.

Both surfaces use the same history, organization model and preferences. A change made in one surface must be reflected in the other.

## 2. Design goals

- Fast access with keyboard-first interaction.
- Familiar, native macOS behavior and visual conventions.
- Clear hierarchy between recent items, content previews and organization tools.
- Dense enough for productivity, but not visually crowded.
- Consistent behavior for text, rich text, images, links, files, code, HTML and colors.
- Respect system appearance where supported; exact theme options remain to be confirmed.
- Keep the popup lightweight and focused; put advanced management in the full window.
- Make privacy controls understandable and easy to reach.

## 3. Confirmed functional design requirements

### 3.1 Content types

The product intends to handle:
- Plain text
- Rich text / RTF
- Images
- URLs and links
- Files and folders
- Code snippets
- HTML content
- Colors

A single clipboard entry may expose multiple representations. The UI should present one understandable item while retaining the best available representations for restoration. Avoid duplicating the same copy as separate history entries merely because it has multiple pasteboard types.

### 3.2 History defaults

- Default maximum history size: **500 items**.
- Default retention period: **7 days**.
- Users should be able to understand why an item disappears and what is retained.
- Pinned-item cleanup behavior is not yet approved; do not design a misleading promise such as “pinned forever” until the retention rules are confirmed.

### 3.3 Organization

The confirmed organization system includes both automatic and manual organization:

| Feature | Intended role |
|---|---|
| Automatic categories | Classify clipboard entries by detected content type or useful subtype. |
| Pinned items | Keep important entries easy to access. |
| Collections / folders | Let users create named groups for a purpose or workflow. |
| Tags / labels | Add flexible labels that can be applied across collections and categories. |

Categories should not be presented as user-created folders. Collections and tags should be complementary rather than redundant.

## 4. Information architecture

### 4.1 Quick Popup — proposed structure

The popup should prioritize the latest items and rapid retrieval.

Proposed regions:
1. Header with OpenClipy identity and access to the full manager/settings.
2. Search field.
3. Compact category/filter controls.
4. Recent clipboard item list.
5. Selected-item preview or contextual detail area, if the popup size permits.
6. Clear item actions: restore/copy, pin, add to collection, tag, delete.

The final arrangement, dimensions, placement relative to the pointer or active app, and preview behavior remain discovery decisions.

### 4.2 Full Manager — proposed structure

Proposed regions:
- Sidebar: All Items, automatic categories, Pinned, Collections and Tags.
- Main content: searchable and filterable history list/grid.
- Detail/preview pane: selected item's content and metadata.
- Toolbar: search, sort, filters and bulk actions where approved.
- Settings access: monitoring, shortcuts, storage and privacy controls.

The manager should remain useful at smaller laptop display sizes. Avoid fixed layouts that require a large external monitor.

### 4.3 Settings — proposed groups

- General: launch at login, menu-bar presence and startup behavior.
- Shortcuts: popup shortcut and other configurable commands.
- History: item limit, retention and cleanup.
- Clipboard Monitoring: pause/resume, app exclusions and sensitive-content behavior.
- Appearance: system/light/dark choice, density and preview preferences (subject to final decision).
- Storage: storage location information, export/import and maintenance (subject to final decision).
- About: version, license, open-source links and diagnostics without clipboard payloads.

These are proposed groups, not a finalized settings screen.

## 5. Clipboard item presentation

Each item should communicate its type and content quickly without exposing more data than needed.

Suggested item anatomy:
- Type indicator.
- Human-readable preview (truncated safely).
- Optional source application and copied time.
- Optional category, collection and tag indicators.
- Pin state.
- Contextual actions.

Type-specific previews:
- **Text:** first meaningful lines, with whitespace preserved where useful.
- **RTF/HTML:** readable plain-text preview while retaining the rich representation for restoration.
- **Image:** thumbnail and dimensions when available; do not decode full-resolution images on the main thread.
- **URL:** readable host/title when available, with the original URL retained.
- **File/folder:** filename(s), icon and file-reference details; do not imply that file contents are stored unless they actually are.
- **Code:** monospaced preview; language detection/highlighting is not yet confirmed.
- **Color:** swatch plus a readable color value when reliably detected.

## 6. Interaction principles

- Keyboard navigation must be a first-class path through the popup and manager.
- The currently selected item must be visually distinct and exposed to assistive technology.
- Actions should have clear labels and predictable outcomes.
- Destructive actions should be separated from common restore actions.
- The popup should close or remain open according to an explicit, tested interaction rule; this is still undecided.
- Avoid surprising automatic paste behavior. The distinction between restoring an item to the clipboard and pasting it into another app must be clear.
- Avoid unnecessary animation and heavy visual effects. Motion should communicate state, not decorate every action.

## 7. Accessibility and usability

Design for:
- Keyboard-only operation.
- VoiceOver labels and logical focus order.
- Sufficient contrast in all supported appearances.
- Text scaling and truncation that do not hide essential controls.
- Clear empty, loading, permission, error and first-run states.
- A usable fallback when Accessibility permission is not granted.

## 8. Privacy and trust in the interface

Clipboard history may contain sensitive material. The interface must:
- Clearly indicate when monitoring is active or paused.
- Make pause/resume easy to find.
- Explain app exclusions and any sensitive-content filtering accurately.
- Avoid claims that sensitive data detection is perfect.
- Never expose clipboard contents in diagnostic logs.
- Explain why Accessibility permission is requested if automatic paste is implemented.
- Make clear that clipboard data remains local unless the product owner later approves a different model.

## 9. Visual direction — implemented for the Manager

The visual system should feel like a polished native macOS utility rather than a web dashboard.

Approved guidance:
- Use standard AppKit controls and platform conventions where they improve familiarity and accessibility.
- Use restrained surfaces, separators and typography to establish hierarchy.
- Avoid excessive shadows, gradients, decorative effects and oversized cards.
- Make the popup compact and information-dense; allow the full manager more room for previews and organization.
- Respect system appearance as a baseline.

**Phase 26 Full Manager implementation:**
- Adaptive light/dark palette with a dark-tuned dashboard: a shared sidebar/list
  panel and a floating elevated preview card.
- Colored category/content tiles (SF Symbols tinted white; drawn-letter fallback
  below macOS 11), native source-list sidebar selection, and inset rounded
  hover/selection rows.
- Tag chips in the header (filters) and preview (assignment), hover copy/delete
  row actions, and a blue "Click to paste" action in the preview card.
- Row heights remain 46/38; the Quick Popup keeps its compact native
  appearance, with its borderless window frame, vibrancy backdrop and content
  clipped to a consistent 12 pt rounded shape (no rectangular outline).
- The palette lives in `AppPalette` (`UI/Design/DesignSystem.swift`); see decision
  record 0011.

**Phase 27 Linkhiv-inspired surfaces:**
- Manager sidebar order and colors: All, Screenshots, Text, Links, Colors, Email,
  Phone, Images, Videos, Snippets, Folders, Files, Shortcuts, Notes, Pinned, then
  collections and tags; all categories are backed by captured data.
- Soft neutral light palette, layered charcoal dark palette, soft blue row
  selection, metadata rows, notes editor, per-item shortcut recorder and a
  floating preview card with a prominent paste action.
- Quick Popup is a separate 780×300 top-centered island: tag/type pills, a
  horizontal card rail, selected preview, arrow-key navigation, direct paste and
  an Open Library action.

Remaining unapproved visual decisions: a user-selectable theme (System/Light/Dark),
custom accent colors, localization of the new labels, and OCR/search inside images.

## 10. Design states to cover

Every surface should account for:
- First launch with empty history.
- Monitoring paused.
- No search results.
- Unsupported or partially readable clipboard content.
- Image/file attachment unavailable or failed to load.
- Permission denied or hotkey registration conflict.
- Database unavailable or migration failure.
- History at capacity and retention cleanup.
- Pinned item, categorized item, collection membership and multiple tags.
- Very long text, large images, multiple files and multi-item pasteboard payloads.

## 11. Open design decisions

1. Search scope and controls: instant/fuzzy search, filters, advanced search, OCR and code-aware search.
2. Popup position, dimensions, list density, preview pane and dismissal rules.
3. Selecting an item: restore only, auto-paste, or user-selectable behavior.
4. List versus grid presentation and sorting defaults.
5. Bulk selection and batch actions.
6. Collection and tag creation/editing flows.
7. Whether users can edit clipboard text or transform items.
8. Code language detection and syntax highlighting.
9. URL metadata previews, image OCR and color inspection.
10. Exact appearance options and visual tokens.
11. Accessibility/localization scope for the first release.
12. Settings navigation and onboarding.

## 12. Design acceptance criteria

A design is ready for implementation when:
- The intended task and user outcome are clear.
- Quick Popup and Full Manager have distinct, complementary roles.
- Keyboard and accessibility behavior are specified.
- Loading, empty, error and permission states are included.
- The design does not promise unsupported clipboard fidelity or unapproved retention behavior.
- Related interactions are consistent across the popup and manager.
- The design has been checked at realistic MacBook window sizes and with both short and long clipboard content.
