# QA Report — Phases 22–23

**Date:** 2026-12-12
**Environment:** Intel x86_64 Mac, macOS 13.7.8, Swift 5.8.1, SDK 13.3,
deployment target 10.13, no Xcode installed
**Verdict:** all executable checks pass. XCTest, `xcodebuild`, macOS 10.13 and a
VoiceOver audit remain unexecuted, so this is **not** a release sign-off.

## 1. What was executed

| Suite | Checks | Result |
|---|---|---|
| End-to-end QA harness | 47 | **Pass** |
| Prior-phase regression harnesses (7) | 200 | **Pass** |
| Privacy harness | 25 | **Pass** |
| Performance / accessibility harness | 9 UI checks + benchmarks | **Pass** |
| Compatibility script | 10 static gates | **Pass** |
| UI window capture review | 11 window states, light + dark | Inspected |
| App launch/terminate | 1 | **Pass** |
| Project graph / test parsing / docs links / YAML | all | **Pass** |

### Regression harness breakdown

| Harness | Checks |
|---|---|
| Monitoring engine | 37 |
| Content processing | 45 |
| History management | 28 |
| Storage/SQLite | 31 |
| Organization | 22 |
| Global shortcuts | 21 |
| Settings | 16 |

Four older scratch harnesses (`search`, `category`, `paste`, `advanced`) no
longer compile because their fakes predate the search hydration protocol change
and the removal of `HistorySettingsService`. Those are harness-maintenance
failures, not product failures; the current QA harness covers search,
organization, restoration and privacy.

## 2. QA harness coverage

The 47 checks exercised the compiled app code end to end:

- **Capture:** plain text, RTF, HTML, URL, image, file and color all classified
  correctly; image stored as a readable attachment; duplicate capture updates
  instead of duplicating; empty snapshot rejected; multi-representation item keeps
  both types and prefers HTML.
- **Search:** exact, prefix and subsequence-fuzzy matching; content-type, category,
  application, date, tag and collection filters; tag unassign; collection rename
  and delete.
- **Pin/history:** pin and unpin; database reopen persistence.
- **Retention:** 500-item cap with pinned items exempt and excluded from the cap;
  expired unpinned item removed; pinned old item retained; state persists after
  reopen.
- **Deletion:** deleting an entry removes its row and unreferenced attachment;
  clear-all removes rows and attachment files.
- **Restoration:** text and image written to a separate pasteboard and read back.
- **Privacy:** concealed type skipped; best-effort secret filtering; application
  and content-type exclusions.
- **Shortcuts:** both default Carbon hotkeys register and unregister.

## 3. Bugs found and fixed

| Problem | Fix |
|---|---|
| Grid cards and separators resolved dynamic colors to `CGColor` at creation, so light/dark switches (and light rendering) produced dark cards in light appearance | Card background/border and separators now draw with dynamic `NSColor` at draw time; appearance changes invalidate display (guarded for 10.14+) |
| Popup preview reserved 92 pt but truncated text to one line, leaving a large empty gap | Preview reduced to 72 pt, preview text wraps to two lines with a bottom constraint |
| Exclusions table showed an empty box with no explanation | Added a centered “No excluded applications” label, hidden whenever rows exist |
| QA fuzzy test expected transposition tolerance | Not a bug: fuzzy matching is subsequence-based by decision 0002; the test expectation was corrected |

No crashes, data loss, or incorrect retention behavior were observed.

## 4. UI review (Phase 23)

Reviewed actual window-server captures, not mockups:

- Popup, manager and settings in light and dark appearance.
- Manager at its 1,100×520 minimum and in list and grid modes.
- All five settings tabs: General, History, Exclusions, Popup, Shortcuts.
- Empty exclusions state and selected-item preview.

Result: hierarchy, spacing, typography and control states are consistent with
`Design.md`; standard AppKit controls, restrained surfaces, semantic colors and
no decorative animation. Remaining visual choice (large empty space in low-content
settings tabs) follows native settings behavior and was left unchanged.

## 5. Feature verification matrix

| Area | Verified |
|---|---|
| Clipboard capture (7 types) | Yes — harness |
| Duplicate prevention / multi-representation | Yes — harness |
| History cap, retention, pin exemption | Yes — harness |
| Search and all filters | Yes — harness |
| Collections/tags/pins | Yes — harness |
| Restore to clipboard | Yes — pasteboard round trip |
| Automatic paste | No — requires Accessibility and manual app testing |
| Popup/manager/settings construction and keyboard paths | Yes — harness + prior tests |
| Global shortcut registration | Yes — real Carbon registration |
| Privacy controls | Yes — harness |
| Popup/manager/settings appearance | Yes — rendered light/dark |
| VoiceOver behavior | No |
| macOS 10.13 runtime | No |
| XCTest suites | No — Xcode absent |

## 6. Performance and compatibility

- [`PERFORMANCE_REPORT.md`](PERFORMANCE_REPORT.md): 500-entry search 7–12 ms,
  cleanup 4.2 ms, 20 image thumbnails 28.6 ms in a debug build on macOS 13.7.8.
- [`COMPATIBILITY_MATRIX.md`](COMPATIBILITY_MATRIX.md) §8: 10.13 target, x86_64
  binary with `minos 10.13`, banned APIs absent, launch on 13.7.8 Intel. macOS
  10.13 remains **unvalidated**.

## 7. Known limitations

1. XCTest cannot run without Xcode; the 58 test files parse but are unexecuted.
2. No macOS 10.13/14/15 hardware or VM.
3. No VoiceOver, keyboard-only or multi-display manual pass.
4. No release-build benchmark, Instruments, idle-CPU or memory measurement.
5. Automatic paste and TCC permission flows were not tested end to end.
6. UI captures were taken on one Intel machine at one scale factor.
7. Old phase harnesses require maintenance after protocol changes.

## 8. Sign-off

Conditional. All executable QA checks pass and the three review defects are
fixed. Before a public release: run XCTest and `xcodebuild` in CI, execute the
manual matrix on macOS 10.13, perform a VoiceOver/keyboard audit, and repeat the
performance measurements in a release build.
