---
name: Bug report
about: Report a defect in OpenClipy, its documentation, scripts or CI
title: "[Bug]: "
labels: bug
assignees: ''
---

## Summary

A clear, short description of the defect.

## Area

- [ ] Documentation
- [ ] Scripts (`scripts/`)
- [ ] GitHub Actions workflow
- [ ] Repository configuration (git, SwiftLint)
- [ ] Application code (capture, history, search, organization, UI, privacy)
- [ ] Other

## Environment

- OpenClipy version/build (if known):
- Packaging (unsigned DMG / Xcode build / source run):
- macOS version (`sw_vers`):
- Hardware architecture (Intel / Apple Silicon):
- Xcode version (`xcodebuild -version`):
- Swift version (`swift --version`):
- How you ran it (`scripts/build.sh`, `scripts/test.sh`, Xcode, other):

## Steps to reproduce

1.
2.
3.

## Expected behavior

What you expected to happen.

## Actual behavior

What happened instead. Include the exact command and full output.

```
<command and output here>
```

## Additional context

Screenshots, logs or related links. **Do not include clipboard contents,
credentials, database files or personal paths.**

## Checklist

- [ ] I reproduced this with the latest `main` or the latest release artifact.
- [ ] I searched existing issues, including closed ones.
- [ ] I read `docs/Troubleshooting.md`.
- [ ] This is not a security vulnerability (those go through `SECURITY.md`).
- [ ] This report contains no clipboard payloads or personal data.
