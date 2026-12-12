# 0005 — Direct paste on Enter, copy as a separate action

- **Status:** Accepted — approved by the Phase 14 task (2026-12-12); amended
  2026-12-12 to make Enter paste directly
- **Decision owner:** Product owner
- **Related:** Q-04, `PRD.md` FR-RET-04, `Architecture.md` §11, §30

## Context

Restore-to-clipboard versus automatic paste was undecided (Q-04). Phase 14
requires restoration for all formats, copy and paste actions, and automatic paste
"where technically supported", while never simulating paste without explicit user
action and never requesting unnecessary permissions.

Windows-style clipboard history makes the primary key (`Enter`) paste the selected
item straight into the previously active app. Requiring a copy followed by a
second `⌘V` is slower and contradicts that expectation.

## Decision

1. **Enter pastes directly.** In the Quick Popup, `↩` / `Enter` (including keypad
   Enter) writes the selected item's representations to the pasteboard and
   immediately pastes into the previously active application; the popup closes
   after a successful paste.
2. **Copy remains a separate explicit action**: `⌘C` in the popup and the copy
   action in the manager restore to the clipboard only. `⌥↩` is retained as a
   paste alias for muscle memory. Nothing pastes on launch, on double-click or on
   a timer.
3. **Accessibility is requested only when paste is invoked** and not yet trusted,
   via `AXIsProcessTrustedWithOptions` prompt. Failure explains the permission and
   leaves the popup/manager open. The app remains fully usable without it through
   copy-to-clipboard.
4. **Synthetic paste is `⌘V`** posted to the HID event tap after reactivating the
   previously frontmost application (captured before our window activates). An
   80 ms activation delay is used before posting.
5. **Secure input blocks paste.** `IsSecureEventInputEnabled` prevents posting and
   raises a clear error instead of typing into a password field.
6. **Own writes are not re-captured.** The pasteboard writer reports its resulting
   `changeCount`; the monitor adopts it as the last processed value.
7. **Formats are preserved** by writing every representation (inline text and
   attachment bytes) into one pasteboard item. No format conversion is performed.

## Alternatives considered

| Option | Why not chosen |
|---|---|
| Copy only, paste via a second `⌘V` | Slower, surprising for Windows-style users and the behaviour this change replaces |
| No paste action at all | Slower workflow; the brief asks for paste where supported |
| AppleScript/System Events paste | Requires Automation permission and is less reliable |
| Menu-bar-only paste | Poor keyboard ergonomics |

## Consequences

- Paste reliability depends on the target app accepting `⌘V` and on Accessibility
  trust; failures surface as status messages and keep the popup open so copy still
  works.
- The previous-app target is tracked from `NSWorkspace` activation notifications;
  if no external app was previously active, paste still restores and posts.
- The popup always closes after a successful paste, even when the "close after
  selection" setting is disabled, because focus has moved back to the other app.
- Own-write suppression prevents duplicate history entries from our own restores.
- Q-04 is closed for default behaviour; per-user paste preferences remain a
  settings-phase concern.

## Verification

`ClipboardPasteServiceTests` covers write/activate/post ordering, permission
prompting, secure input, restoration paths, representation preservation and the
panel key mapping (`↩`, keypad Enter and `⌥↩` all paste).
`QuickPopupControllerTests` covers Enter-to-paste and closing after a successful
paste.
`ClipboardRestorationIntegrationTests` covers multi-format restoration, change
count reporting, missing attachment failure and monitor suppression. A scratch
harness exercised popup and manager paste actions end to end.
