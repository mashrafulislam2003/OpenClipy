# 0012 — Linkhiv-inspired Library and Clipboard Island

- **Status:** Accepted — approved by the product owner (2026-12-13)
- **Decision owner:** Product owner
- **Related:** `Design.md`, `Architecture.md`, `Storage.md`, `0011-manager-dark-dashboard.md`

## Context

The product owner asked OpenClipy to follow Linkhiv's actual Clipboard Library and
Clipboard Island experience while keeping OpenClipy's identity, native AppKit
implementation, local-first privacy model and macOS 10.13 deployment target.

Linkhiv is macOS 14+ and its marketing pages are not the application UI. We
inspected the official product image and tutorial recordings
(`assets/product/linkhiv-product-ui-explainer-v6.png`,
`assets/tutorials/clipboard-island.webm`, `search.webm`, the type/tag clusters and
source icons) before implementing.

## Decision

### Main Library
- Three-column layout: colored type sidebar, searchable history list, floating
  preview card.
- Sidebar order: All, Screenshots, Text, Links, Colors, Email, Phone, Images,
  Videos, Snippets, Folders, Files, Shortcuts, Notes, Pinned, then collections and
  tags. Type icons use Linkhiv's saturated tile colors; light mode uses a soft
  neutral canvas with white surfaces, dark mode uses charcoal layered surfaces.
- The center list shows a thumbnail/type tile, title, metadata line (file kind,
  size or image dimensions, relative time, source app, note/shortcut indicators),
  pinned state and hover copy/delete actions. Selection uses a soft blue fill,
  not the strong system blue.
- Header carries List/Grid and tag pills; the bottom bar carries the item count,
  search, date/application filters and utility actions.
- Preview contains a large media/text card, metadata, tag chips, a persistent
  per-item note, a per-item shortcut recorder, copy/pin/delete/organize/clear
  actions and a prominent paste button.

### Clipboard Island
- The Quick Popup becomes a separate top-centered horizontal island (780×300)
  with brand/count/search/open-library header, tag and type filter pills, a
  horizontal rail of recent clip cards, a selected-item preview strip and the
  keyboard hint footer.
- Keyboard: left/right moves the rail, Return pastes, ⌘C copies, ⌘P pins, ⌘F
  searches, ⌘O opens the Library, Escape closes. Double-click pastes.
- Cards and the list support drag-out; file/image/text drops import new history
  items.

### Data model
- Schema version 2 adds persisted notes, image dimensions, folder/file/extension/
  size metadata, a screenshot flag and per-item shortcut fields.
- Capture consumes the image/file metadata that the processor already computed.
- Screenshot detection uses the source app, known capture tools and file-name
  markers; an FSEvents-backed `ScreenshotFolderMonitor` imports new files from the
  configured macOS screenshot folder while monitoring is enabled. A setting
  exposes the behavior; data stays local.
- Per-item shortcuts use a separate Carbon hot-key registrar keyed by item UUID,
  validated against the two global shortcuts and other items, re-registered after
  history changes and executed through the existing paste service.
- Search folds notes into its haystack. `ManagerCategory` classifies folders,
  videos, screenshots, snippets, notes and shortcut-bearing items from real data.

### Compatibility and contracts
- Only 10.13-safe APIs are used: no SwiftUI, UTType, LPMetadataProvider or WebView.
  Appearance-dependent drawing is guarded to 10.14+; 10.13 uses the light palette.
- The Library keeps the three-item `NSSplitViewController`, non-nil toolbar,
  `manager.*` identifiers, `NSTableView` list/sidebar types and 46/38 row heights.
- The popup rail is an `NSCollectionView` now (`popup.list`); paste/copy/pin/delete
  behavior, status strings and `popup.*` identifiers are preserved.

## Consequences

- Every requested sidebar category is backed by data, including notes and
  shortcuts, instead of being decorative.
- Users can annotate clips, assign per-item paste shortcuts, capture screenshots
  locally and drag clips in/out.
- Linkhiv's extra type categories that do not exist in OpenClipy's data model
  (for example “groups”) are not shown.
- The Quick Popup is now visually distinct from the Library but still a compact,
  separate surface.

## Verification

- Migration v2, notes/metadata/shortcut round-trips, screenshot import/dedupe,
  notes search, taxonomy, island layout and drag payloads are covered by tests.
- The full suite and a Release build with `MACOSX_DEPLOYMENT_TARGET = 10.13` are
  run after the redesign.
- Dark and light renders of the Library and Island are compared against the
  Linkhiv reference assets; macOS 10.13 runtime and VoiceOver remain unverified.
