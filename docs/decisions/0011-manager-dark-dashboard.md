# 0011 — Manager dark dashboard redesign

- **Status:** Accepted — approved by the manager visual redesign task (2026-12-13)
- **Decision owner:** Product owner
- **Related:** `Design.md` §9, `Architecture.md` manager sections, `0010-native-ui-redesign.md`

## Context

The Full Manager had been reworked into a native HIG-style split view, but the
product owner supplied a specific dark dashboard mockup: a compact window with a
colored-icon category sidebar, a dense clipboard list with per-row copy/delete
actions, tag chips, and a floating preview card with a prominent paste button.

The deployment target remains macOS 10.13, and the existing accessibility/UI
tests pin the manager's structure: a 3-item `NSSplitViewController`, a non-nil
toolbar, specific `manager.*` identifiers, `NSTableView` sidebar/list types,
`manager.status` semantics, and 46/38 row heights.

## Decision

1. **Manager only.** The Quick Popup, Settings window, menu bar and all services
   are unchanged. The mockup's extra categories (Screenshots, Videos, Snippets,
   Notes, Shortcuts) were not adopted because they are not part of the approved
   data model; the real categories and collections/tags are rendered in the same
   visual language.
2. **Adaptive, dark-tuned palette.** `AppPalette` defines paired light/dark
   role colors (window base, panel surface, elevated card, inset preview, row
   hover/selection, chips, separators, text). Custom views resolve colors in
   `draw(_:)` from `effectiveAppearance`; `viewDidChangeEffectiveAppearance` is
   guarded to macOS 10.14+. macOS 10.13 has no dark appearance and therefore
   uses the light palette.
3. **Shared panel + floating card.** The sidebar and list share one rounded
   panel (left/right outer corners, same fill, thin divider); the preview is a
   separate rounded elevated card with a gap.
4. **Sidebar tiles.** Category rows use 26×26 tinted tiles with white SF Symbols
   (drawn letter fallback below macOS 11). Native source-list selection is used;
   selected text adapts to key/inactive state via `backgroundStyle`.
5. **List rows.** Each row shows a 26×26 source-app icon (resolved through
   `NSWorkspace`) or a tinted content-type tile, a single-line preview, an accent
   pin glyph, and copy/delete actions that appear on hover or selection. Rows use
   an inset rounded hover/selection fill via `SourceRowView`; row heights remain
   46/38 driven by `compactRows`.
6. **Header and footer.** The header carries the List/Grid toggle, tag-filter
   chips, search, date/application filters and icon actions. The footer carries
   the selection summary, clear-selection control, source application and utility
   icon buttons.
7. **Preview card.** The detail pane contains a title/meta header, a rounded
   preview card with a copy affordance, tag chips (active when assigned, tap to
   toggle, plus "New tag"), a pin/delete action row and a full-width blue
   "Click to paste" button that pastes into the previous application.
8. **Preserved contracts.** Every existing `manager.*` identifier remains in the
   content hierarchy; the sidebar stays an `NSTableView` labeled "Library"; the
   list stays an `NSTableView` with 46/38 row heights; `manager.status` remains
   hidden when items exist so `statusMessage` semantics are unchanged; the split
   view still has exactly three items and the window still owns a toolbar (now
   hidden to match the chrome-less mockup).

## Consequences

- The Manager now follows the supplied dark dashboard design in Dark Mode and an
  equivalent light palette in Light Mode, without new assets or dependencies.
- Adding controls was limited to existing source files; no Xcode project graph
  changes were required.
- New identifiers (`manager.tags`, `manager.detailTags`, `manager.paste`,
  `manager.footer`, `manager.previewCopy`) extend the accessibility smoke test.
- The Quick Popup keeps its existing compact native appearance, so the two
  surfaces intentionally differ in visual weight.

## Verification

- `xcodebuild build-for-testing` and Release build with
  `MACOSX_DEPLOYMENT_TARGET = 10.13`.
- Full suite: 303 unit + 112 integration tests passing.
- Dark and Light renders inspected for the sidebar, list selection, hover
  actions, preview card, tags and paste CTA. Runtime macOS 10.13 and VoiceOver
  remain unvalidated.
