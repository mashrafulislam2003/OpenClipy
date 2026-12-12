# 0009 — Privacy protections and sensitive-content policy

- **Status:** Accepted — approved by the Phase 18 task (2026-12-12)
- **Decision owner:** Product owner
- **Related:** Q-06, `Agents.md` §9–10, `Architecture.md` §14, §34, `PRIVACY.md`

## Context

The product requires visible, controllable monitoring, app exclusions, honest
sensitive-data handling, local-only storage and safe deletion. Q-06 remained open
for monitoring/exclusion/sensitive-type behavior.

## Decision

1. **Always ignore concealed/transient/auto-generated pasteboard types** and
   known password-manager types. This is not user-configurable and is documented.
2. **Application and content-type exclusions** are user-configurable and enforced
   before history recording.
3. **Best-effort secret filtering** is on by default and can be disabled. It
   recognizes private-key headers, AWS keys, password assignments, bearer tokens,
   provider tokens, JWTs and high-entropy tokens. It is documented as heuristic;
   no completeness claim is made.
4. **Storage hardening:** directories `0700`, database and sidecars `0600`,
   attachments written atomically and `0600`. No database encryption in this
   phase (Q-08 remains open).
5. **Deletion:** deleting entries removes rows and unreferenced attachments;
   clearing history removes all entries and attachment files. Logical deletion
   only — no secure-erase guarantee.
6. **Pause/resume** is available from the menu bar and Settings; pausing stops
   capture without touching history.
7. **Logging stays payload-free** by construction (typed log values only).
8. **No new permissions or network code.** Accessibility remains optional and
   paste-only.

## Alternatives considered

| Option | Why not chosen |
|---|---|
| Trust all pasteboard content | Contradicts privacy requirements |
| Require a setting to ignore concealed types | Password managers rely on it; default must be safe |
| Encrypt the database now | Needs a key-management decision and migration; Q-08 open |
| Secure erase on delete | Not reliable on SSDs and would create false promises |
| ML-based secret detection | Heavy, non-deterministic, incompatible with constraints |

## Consequences

- Some legitimate clips may be filtered as suspected secrets; the toggle exists.
- Some secrets will still be captured; documentation says so explicitly.
- Exclusions are manual bundle identifiers; no app picker yet.
- File permission hardening depends on the volume supporting POSIX permissions.

## Verification

A 25-check runtime harness covered detection, pasteboard-type ignoring, pipeline
filtering, log payload absence, file permissions, deletion and settings
persistence. Automated tests were added for the detector, pipeline privacy and
permissions. See `SECURITY_TEST_RESULTS.md` for gaps, including the untested 10.13
runtime.
