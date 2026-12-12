# Changelog

All notable changes to OpenClipy are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).
Versioning will follow [Semantic Versioning](https://semver.org/) once releases
exist. No release has been published yet, so no version numbers or release links
are listed here.

## [Unreleased]

### Added

- Repository scaffolding: modular source folder skeleton for the app and tests.
- Project documentation: architecture and design specifications, roadmap,
  installation, development and troubleshooting guides.
- GitHub community files: contributing guide, code of conduct, security policy,
  support guide, issue templates, pull request template and changelog.
- GitHub Actions workflows that build and test the project once an Xcode project
  and test targets exist, and skip with an explicit notice until then.
- Development scripts (`scripts/build.sh`, `scripts/test.sh`) with prerequisite
  detection and clear failure messages.
- SwiftLint configuration and macOS/Xcode/Swift git configuration.

### Notes

- No application functionality is implemented yet. Clipboard capture, history,
  organization, search and the user interface remain planned work.
- No license has been selected. See `LICENSE` and the open decisions listed in
  `Agents.md` and `docs/Architecture.md`.
