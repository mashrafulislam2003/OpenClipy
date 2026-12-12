# Maintenance and community strategy

This document defines how OpenClipy is triaged and maintained after launch. It
describes a process, not a service-level commitment. OpenClipy has no public
release yet, so maintenance is currently dormant.

## 1. Current support status

| Item | Status |
|---|---|
| Public stable release | None — v1.0.0 is intentionally held |
|Published binaries | None |
| Local verification artifact | Unsigned Intel DMG, build-only |
| Supported OS claim | macOS 10.13 target; tested only on 13.7.8 Intel |
| Security contact | GitHub private advisories; see [`../SECURITY.md`](../SECURITY.md) |
| Maintainer | Product owner (no additional maintainers have been appointed) |

No response time, patch guarantee or disclosure deadline is promised. Published
statements must not imply vendor support that does not exist.

## 2. Ownership and decision-making

- The product owner approves public releases, signing/notarization, license or
  distribution changes, and changes to product decisions in [`../Agents.md`](../Agents.md) §12.
- Maintainers review contributions for correctness, compatibility, privacy and
  scope. There is no automatic merge path and no self-approval.
- A contribution that changes an approved product decision needs an issue and
  owner approval before implementation.
- Maintainer access is limited to people who have accepted the code of conduct and
  the release/security rules.

## 3. Versioning and support policy

- Semantic Versioning for published tags: `vMAJOR.MINOR.PATCH`.
- Pre-1.0 releases may change behavior; breaking changes still require a changelog
  entry and a decision record when consequential.
- After v1.0.0: the latest minor release receives fixes. Security fixes are
  prioritized; backporting to older minors is decided case by case and documented.
- Every release updates [`CHANGELOG.md`](../CHANGELOG.md), the version in
  `Info.plist` and the Xcode settings, and [`docs/Release.md`](Release.md).
- Do not tag or publish from an unverified build. The v1.0.0 gates in
  [`release-notes.html`](release-notes.html) must pass first.

## 4. Issue intake and triage

Use the repository issue templates. Security issues must use the private advisory
channel, never a public issue.

### Suggested labels

| Label | Use |
|---|---|
| `bug` | Reproducible defect in shipped or source behavior |
| `enhancement` | Feature proposal; requires scope/owner review |
| `question` | Usage or development question |
| `documentation` | Docs-only correction |
| `security` | Never used publicly for active reports; track privately |
| `needs-repro` | Missing environment or reproduction steps |
| `compatibility` | macOS version, Intel/Apple Silicon, packaging or Gatekeeper |
| `p0-critical` | Data loss, code execution, credential exposure, crash on launch |
| `p1-high` | Core workflow broken with no workaround |
| `p2-normal` | Non-blocking defect or polish |
| `p3-low` | Cosmetic or future idea |
| `blocked` | Depends on signing credentials, Xcode, hardware or an owner decision |

### Triage flow

1. Confirm the report contains no clipboard payloads, credentials or personal data.
2. Reproduce with a synthetic example. Ask for macOS version, architecture,
   OpenClipy version/build and how the build was obtained.
3. Reproduce on the newest build available, then on the oldest supported environment
   when the report is compatibility-related.
4. Label severity and area. Close duplicates with a link; do not silently delete
   reports.
5. For security reports, follow [`../SECURITY.md`](../SECURITY.md) and keep details
   private until coordinated disclosure.

There is no promised first-response time; prioritize by severity and reproducibility.

## 5. Pull request review

Before merging:

- [ ] Scope matches the linked issue; no unapproved product decision is settled.
- [ ] CI build, `scripts/check-compatibility.sh` and XCTest pass (once CI is active).
- [ ] Tests cover changed deterministic behavior; manual steps are documented.
- [ ] macOS 10.13 API availability is respected or guarded.
- [ ] No clipboard payloads, credentials, certificates, provisioning profiles or
      environment files are committed.
- [ ] Storage/migration changes are transactional and have a rollback story.
- [ ] UI is keyboard-operable, uses semantic colors and does not block the main thread.
- [ ] README/docs/changelog are updated where behavior or process changed.
- [ ] No direct pushes to `main`; review is required.

Squash-merge is acceptable when the resulting history is clear. Release commits are
made only by the release owner.

## 6. Security maintenance

- Enable private vulnerability reporting, secret scanning and push protection.
- Triage security reports privately; do not reproduce payloads in issues.
- Patch releases for confirmed high-severity issues are prepared off the same
  signed/notarized pipeline as normal releases.
- Publish a concise advisory after a fix is available, without exposing user data.
- Never commit signing keys or notarization credentials; rotate them if exposed.
- Keep the security policy, audit and supported-version table current.

## 7. Release workflow

1. Finish the v1.0.0 gates: Developer ID signature, notarization/stapling,
   XCTest/CI green, macOS 10.13 validation, clean-machine install, VoiceOver audit
   and owner approval.
2. Freeze scope; update changelog, release notes and version metadata.
3. Build, sign, notarize, staple and verify with `codesign`, `spctl`, `stapler`
   and a checksum.
4. Publish the GitHub Release with signed assets and checksums; never upload an
   unsigned build as a stable release.
5. Verify the public download end to end on a clean machine.
6. Monitor issues and CI after release; prepare a patch release for critical
   regressions.

Maintenance releases follow the same process with a smaller scope.

## 8. Monitoring and quality signals

OpenClipy has **no telemetry**. Do not add analytics or upload crash payloads.
Quality signals come from:

- GitHub issues and reproductions;
- CI build/test status;
- compatibility reports from users on macOS 10.13 and newer;
- the local QA, privacy and performance harnesses;
- release verification on clean machines.

Track recurring failures in the risk register or roadmap rather than inventing
usage metrics. Performance work must state the build mode, hardware and macOS
version; do not generalize benchmark numbers.

## 9. Documentation and roadmap

- Keep README, Installation, Development, Troubleshooting, Privacy, QA, Release and
  Security documents current with each release.
- Maintain [`Roadmap.md`](Roadmap.md) as intent, not a promise. Mark items complete
  only when verified.
- Feedback themes should be summarized in issues or the roadmap. Do not create
  public promises or dates without owner approval.
- The draft landing page is [`index.html`](index.html) and the release-status page
  is [`release-notes.html`](release-notes.html). Enabling GitHub Pages is a separate
  owner action.

## 10. Post-launch checklist

- [ ] Private vulnerability reporting, secret scanning and branch protection enabled.
- [ ] CI green on `macos-15-intel` with Xcode 16.4.
- [ ] Signed, notarized v1.0.0 assets published with checksums.
- [ ] Clean-machine install verified; Gatekeeper acceptance confirmed.
- [ ] macOS 10.13 result recorded (pass or explicit unsupported statement).
- [ ] Support and security documentation linked from the release.
- [ ] Issue labels/triage process in use.
- [ ] Roadmap and changelog current.
- [ ] First maintenance review scheduled (no automated monitoring promised).
