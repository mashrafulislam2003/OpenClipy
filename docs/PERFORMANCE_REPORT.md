# Performance Report — Phase 19

**Date:** 2026-12-12
**Hardware:** Intel x86_64 Mac (MacBook class), macOS 13.7.8
**Toolchain:** Swift 5.8.1, SDK 13.3, deployment target 10.13
**Build mode:** `swiftc -Onone` (debug-style; not a release benchmark)
**Verdict:** the optimized paths are fast at the 500-item cap on this machine.
Numbers do **not** represent macOS 10.13, older Intel hardware, or an
optimized release build.

## Changes

| Change | Rationale |
|---|---|
| `fetchRetentionCandidates()` | Cleanup no longer loads representations or organization data for every entry; it selects entries only |
| Lightweight search candidates + `fetchItems(ids:)` hydration | Search scans rows without loading representations; only the limited result set is hydrated |
| Bounded popup preview cache (20 images) | Re-selecting an entry avoids repeated attachment reads and thumbnail generation |
| Debounced popup/manager reloads (150/200 ms) | Bursts of captures coalesce into one reload; pending reloads are cancelled on hide/close |
| Existing timer tolerance (20%) | Allows macOS to coalesce wakeups |

No algorithm, schema or UI behavior changed.

## Method

- Fresh temporary store per run.
- 500 synthetic text entries (the configured cap), each with one inline
  representation.
- 20 generated PNG attachments for image load/thumbnail timing.
- Averages over 5 runs (insert: 1 run; image work: 3 runs).
- Timed with `DispatchTime.now().uptimeNanoseconds` around the operation.

## Results

| Operation | Average |
|---|---|
| Insert 500 entries (one transaction each) | 184.48 ms |
| `fetchRecent(100)` | 2.95 ms |
| `fetchAll(500)` with representations and organization | 20.56 ms |
| `fetchRetentionCandidates(500)`, lightweight | 2.55 ms |
| Retention cleanup with no removals | 4.23 ms |
| Search empty query, limit 50, hydrate results | 7.25 ms |
| Search matching text, limit 50, hydrate results | 12.44 ms |
| Search with content-type filter, limit 50 | 6.24 ms |
| Hydrate 50 entries by id | 1.71 ms |
| Load and thumbnail 20 image attachments | 28.64 ms |

## Observations

- Capture-time database work is dominated by cleanup, now about 4 ms per capture
  at the cap in a debug build.
- A search that returns 50 items costs roughly 6–12 ms including hydration at 500
  entries. Before optimization, every candidate loaded representations and
  organization rows; the savings grow with history size and filters.
- Attachment preview work is per-image dominated (about 1.4 ms per small PNG
  including I/O and thumbnail generation); the popup cache removes repeat cost.

## Memory and background work

- Popup preview cache is bounded at 20 entries; the manager thumbnail cache is
  bounded at 120.
- Reload work items are cancelled when a window hides or closes.
- Monitoring runs on a main-run-loop timer only while enabled; no background
  queues remain active after stop.
- Attachments are content-addressed; identical content is stored once.

Not measured: idle CPU, resident memory, energy impact, allocation churn, and
leaks under Instruments. These require an optimized build and a profiling session
that this environment cannot produce without Xcode.

## Limitations

1. **Debug build.** `-Onone` inflates CPU-heavy paths; release results should be
   better but were not measured.
2. **One machine.** Results are from a single Intel Mac on macOS 13.7.8.
3. **No macOS 10.13.** Old Intel CPUs, slower disks and 10.13 system SQLite were
   not exercised.
4. **Synthetic data.** Real images, RTF/HTML payloads and very large text clips
   differ from the generated samples.
5. **No UI latency measurement.** Popup/manager timings include data work only,
   not window presentation or drawing.
6. **No Instruments.** Leaks and energy regressions are not ruled out by this
   report.

## Recommended follow-up

- Build with `xcodebuild -configuration Release` and repeat with Instruments
  (Time Profiler, Allocations, Leaks) once Xcode is available.
- Run the same harness on macOS 10.13 Intel hardware.
- Measure idle CPU and memory with 500 entries and a 50 MB attachment.
- Profile first-open latency for large images.
