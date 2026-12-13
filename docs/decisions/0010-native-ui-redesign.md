# 0010 — Native macOS interface redesign

- **Status:** Accepted — approved by the native UI redesign task (2026-12-12)
- **Decision owner:** Product owner
- **Related:** HIG, Q-03, `Design.md`, `Architecture.md` §25–§33

## Context

The Phase 11–17 implementation was functionally complete but visually bespoke: a
fixed three-pane manager with hand-filled separators, custom-drawn grid cards,
text-only status-item label, no application menu, and a five-tab settings window
with hardcoded typography. The product brief now requires a native macOS feel,
native controls, correct keyboard behavior and accessibility.

The deployment target remains macOS 10.13, so newer AppKit conveniences (SF
Symbols, source-list table styles, window toolbar styles) cannot be required.

## Decision

1. **Shared design foundation.** Add `UI/Design/DesignSystem.swift` and
   `UI/Design/NativeComponents.swift` for semantic spacing, system typography,
   semantic colors, metrics, guarded icons, reduced-motion handling, hover rows,
   content-type badges and empty states.
2. **Native window structure.** The Manager uses `NSSplitViewController`
   (sidebar/center/detail), an `NSToolbar` with a sidebar toggle, and an
   `NSVisualEffectView` sidebar. The list remains an `NSTableView`, the sidebar
   remains an `NSTableView` (source-list style on macOS 11+).
3. **All test-asserted controls stay in `contentView`.** Accessibility smoke tests
   recurse only through `window.contentView`, so search, filters, actions, status
   and the settings panes remain content-view controls; the toolbar is chrome.
4. **Settings panes.** General, Appearance, Clipboard History, Keyboard
   Shortcuts, Privacy & Security and Advanced. All six pane views stay in the
   content hierarchy (shown/hidden by a native segmented control) so accessibility
   identifiers are always discoverable. Panes are populated by existing settings
   plus read-only version/storage/permission information; no new persisted
   settings are introduced.
5. **Native menus.** Build `NSApp.mainMenu` in code with App/Edit/View/Window/Help
   menus, Settings… (`⌘,`), About, and standard responder-chain text actions.
6. **Status item icon.** Use a template SF Symbol on macOS 11+ and a drawn
   clipboard template on 10.13–10.15; keep the accessible label.
7. **Keyboard routing.** Window-level shortcut handling forwards to the manager
   only when the first responder is not a text editor, so text fields regain
   standard editing shortcuts while list shortcuts keep working.
8. **Compatibility gates.** Guard `NSImage(systemSymbolName:)`,
   `NSTableView.style`, `NSWindow.toolbarStyle`, `NSColor.controlAccentColor`,
   `hasDestructiveAction`, and `viewDidChangeEffectiveAppearance`; provide
   fallbacks for each. Compilation with the 10.13 deployment target is the
   verification gate; runtime 10.13 remains unverified.

## Consequences

- The UI now follows system appearance, typography and control conventions; no
  custom colors or web-style cards remain except the intentional hover/selection
  drawing.
- Accessibility identifiers, `NSTableView` types, 46/38 row heights, status
  strings and `QuickPopupPanel` behavior are preserved.
- The Settings Apply/validation model is retained deliberately (macOS preferences
  commonly apply instantly); changing it is a follow-up.
- The unrelated test failures noted when this work landed (category classifier,
  retention, SQLite search, type detector, sensitive-content heuristics and a
  timestamp-equality failure in `ManagerOrganizationTests`) were subsequently
  fixed; the full suite now passes.

## Verification

- `DesignSystemTests`, `MainMenuControllerTests`, extended
  `AccessibilitySmokeTests`, popup pin tests, Settings tests and Manager tests.
- `xcodebuild build-for-testing` and a Release build with
  `MACOSX_DEPLOYMENT_TARGET = 10.13`.
