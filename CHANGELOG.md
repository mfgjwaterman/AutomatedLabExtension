# Changelog

All notable changes to AutomatedLabExtension will be
documented in this file.

The format is based on
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to
[Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.1.0]

Initial release of AutomatedLabExtension.

### Added

- Modular PowerShell module architecture.
- WinGet source initialization and recovery.
- Unattended software installation.
- Installed software inventory.
- Software package updates.
- Software package removal.
- Multiple target machine support.
- Version-specific package management.
- Installer type, architecture and scope selection.
- Centralized remote execution wrapper.
- Per-machine operational error isolation.
- UTF-8 native process output decoding.
- Windows command-line argument escaping.
- Native process exit code preservation.
- WinGet progress indicator filtering.
- Temporary source package cleanup.
- Comment-based PowerShell help.
- Module validation regression tests.
- WinGet lifecycle regression tests.
- Error handling regression tests.
- WinGet usage example.
- Project documentation.
- MIT license.

### Validation

- Windows Server 2025 Standard (Desktop Experience).
- Windows 11 Enterprise.
- Windows PowerShell 5.1 remote execution.
- Final smoke test: 12 of 12 activities successful.
- Regression tests: 25 of 25 checks passed.
- Static code analysis: no remaining diagnostics after
  documented rule suppressions.

### Known Limitations

- Sequential machine execution.
- No configurable native process timeout.
- No ShouldProcess support.
- Text-based package inventory.
- WinGet and App Installer must be available on target machines.

See README.md for additional requirements and limitations.
