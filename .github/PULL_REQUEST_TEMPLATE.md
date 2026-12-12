# Pull request

## Summary

What does this change do, and why?

## Related issues

Closes #

## Type of change

- [ ] Bug fix
- [ ] Documentation
- [ ] Tooling / CI / repository configuration
- [ ] Refactor (no behavior change)
- [ ] Application feature (requires an approved design/decision)

## Scope check

- [ ] This change does not silently settle an open product decision (see
      `Agents.md` §12 and `docs/Architecture.md` §17).
- [ ] This change stays within the stated scope of the linked issue.
- [ ] No application functionality was added unless explicitly approved.

## Testing

Describe what you ran and what you could not run.

- [ ] `./scripts/check-compatibility.sh`
- [ ] `./scripts/build.sh`
- [ ] `./scripts/test.sh`
- [ ] `./scripts/package.sh --unsigned` (if packaging/release related)
- [ ] SwiftLint (`swiftlint lint`)
- [ ] Manual verification (describe macOS version and Intel model)

If no tests were added or run, explain why:

## Compatibility and privacy checklist

- [ ] Every new production API is available on macOS 10.13, or guarded with
      `#available` plus a fallback.
- [ ] No clipboard payloads, secrets or personal data appear in logs, errors,
      test fixtures or this pull request.
- [ ] No network transmission of clipboard content was introduced.
- [ ] Database or migration changes are transactional and reversible where
      possible.
- [ ] UI work does not block the main thread and remains keyboard-operable.
- [ ] Dynamic colors are not cached as `CGColor` where appearance changes matter.
- [ ] No certificate, provisioning profile, private key or notarization secret is
      included.

## Documentation

- [ ] Documentation updated (`docs/`, `README.md`, `CHANGELOG.md`, `docs/Release.md`
      as required).
- [ ] Contribution is provided under the project’s MIT License.
- [ ] Decision record added under `docs/decisions/` if this is a consequential
      architectural decision.

## Notes for reviewers

Anything risky, unusual or worth extra attention.
