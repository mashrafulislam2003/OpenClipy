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

- [ ] `./scripts/build.sh`
- [ ] `./scripts/test.sh`
- [ ] SwiftLint (`swiftlint lint`)
- [ ] Manual verification (describe)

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

## Documentation

- [ ] Documentation updated (`docs/`, `README.md`, `CHANGELOG.md` as required).
- [ ] Decision record added under `docs/decisions/` if this is a consequential
      architectural decision.

## Notes for reviewers

Anything risky, unusual or worth extra attention.
