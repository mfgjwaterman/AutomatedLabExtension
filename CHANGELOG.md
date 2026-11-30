# Changelog

All notable changes to AutomatedLabExtension will be
documented in this file.

The format is based on
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to
[Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.2.0] - 2026-11-30

### Added

#### DNS Management

- Added `Add-ALEDnsRecord` for creating and validating
  DNS A and CNAME records.
- Added idempotent DNS record creation.
- Added protection against conflicting record values
  and incompatible record types.
- Added optional custom Time to Live (TTL) configuration.
- Added preservation of existing record TTL values.
- Added DNS Server service and DNS zone validation.
- Added DNS resolution validation against the target DNS server.
- Added support for CNAME records with non-existent targets.
- Added self-referencing CNAME detection.
- Added structured DNS result objects containing the actual
  configured TTL, performed action and validation status.
- Integrated DNS operations with the existing remote execution
  and error-handling architecture.

#### Testing

- Added `Test-ALEDnsRecordLifecycle.ps1` with 12 regression tests.
- Added `Test-ALEDnsRecordErrorHandling.ps1` with 16 regression tests.
- Added independent DNS record verification.
- Added automatic DNS test fixture cleanup and verification.
- Expanded the automated regression suite from 25 to 53 tests.

#### Documentation

- Added comprehensive comment-based help for `Add-ALEDnsRecord`.
- Added `Examples/DNS-Example.ps1`.
- Added DNS usage and deployment integration examples.
- Added DNS requirements, behavior and known limitations.

### Changed

- Extended the public module structure with a dedicated DNS directory.
- Updated the module manifest to export `Add-ALEDnsRecord`.
- Updated README documentation to distinguish software
  management and DNS management functionality.
- Updated the development roadmap.

### Validation

- Module validation: 7/7 passed.
- WinGet lifecycle regression: 14/14 passed.
- WinGet error-handling regression: 4/4 passed.
- DNS lifecycle regression: 12/12 passed.
- DNS error-handling regression: 16/16 passed.
- Total automated regression tests: 53/53 passed.
- Static code analysis: zero reported findings within
  the configured analysis scope.
- DNS regression test cleanup: successful.
- Manual DNS test record cleanup: successful.
- DNS example script: creation and repeated execution
  successfully validated.
- No regressions identified in the existing tested
  WinGet functionality.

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
