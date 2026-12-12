# 0005 — Restore-only default with an explicit paste action

- **Status:** Accepted — approved by the Phase 14 task (2026-12-12)
- **Decision owner:** Product owner
- **Related:** Q-04, `PRD.md` FR-RET-04, `Architecture.md` §11, §30

## Context

Restore-to-clipboard versus automatic paste was undecided (Q-04). Phase 14
requires restoration for all formats, copy and paste actions, and automatic paste
"where technically supported", while never simulating paste without explicit user
action and never requesting unnecessary permissions.

## Decision

1. **Default behaviour is restore-only.** Selecting an item writes its
   representations to the pasteboard and nothing else.
2. **Paste is an explicit secondary action**: `⌥↩` in the popup and "Paste into
   Previous App" in the manager context menu. Nothing pastes on launch, on a
   plain Return, on double-click or on a timer.
3. **Accessibility is requested only when paste is invoked** and not yet trusted,
   via `AXIsProcessTrustedWithOptions` prompt. Failure explains the permission and
   leaves the popup/manager open. The app remains fully usable without it through
   restore-only.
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
| Automatic paste as default | Surprising, permission-dependent and risky in secure fields |
| No paste action at all | Slower workflow; the brief asks for paste where supported |
| AppleScript/System Events paste | Requires Automation permission and is less reliable |
| Menu-bar-only paste | Poor keyboard ergonomics |

## Consequences

- Paste reliability depends on the target app accepting `⌘V` and on Accessibility
  trust; failures surface as status messages.
- The previous-app target is tracked from `NSWorkspace` activation notifications;
  if no external app was previously active, paste still restores and posts.
- Own-write suppression prevents duplicate history entries from our own restores.
- Q-04 is closed for default behaviour; per-user paste preferences remain a
  settings-phase concern.

## Verification

`ClipboardPasteServiceTests` covers write/activate/post ordering, permission
prompting, secure input, restore-only paths and the panel key mapping.
`ClipboardRestorationIntegrationTests` covers multi-format restoration, change
count reporting, missing attachment failure and monitor suppression. A scratch
harness exercised popup and manager paste actions end to end.
