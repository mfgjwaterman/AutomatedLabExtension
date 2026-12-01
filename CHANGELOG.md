# Changelog

All notable changes to AutomatedLabExtension will be
documented in this file.

The format is based on
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to
[Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.3.1] - 2026-12-01

### Added

#### Testing

- Added `Test-ALEPKIPublicationPointLifecycle.ps1` with 25 regression tests.
- Added `Test-ALEPKIPublicationPointErrorHandling.ps1` with 27 regression tests.
- Added independent IIS, HTTP and DNS verification, conflict preservation,
  DNS failure and recovery, and automatic test fixture cleanup validation.
- Expanded the automated regression suite from 53 to 105 tests.

### Changed

- Updated README test documentation, execution examples, project structure
  and roadmap.
- Updated module version and release notes.
- Added targeted analyzer suppressions for remote parameter transfer
  and mandatory test fixture cleanup.
- No changes to public or private function implementations.

### Validation

- Module validation: 7/7 passed.
- WinGet lifecycle regression: 14/14 passed.
- WinGet error-handling regression: 4/4 passed.
- DNS lifecycle regression: 12/12 passed.
- DNS error-handling regression: 16/16 passed.
- PKI lifecycle regression: 25/25 passed.
- PKI error-handling regression: 27/27 passed.
- Total automated regression tests: 105/105 passed.
- New PKI test scripts: zero PSScriptAnalyzer diagnostics.
- Final PKI regression after analyzer corrections: 52/52 passed.
- PKI test fixture cleanup: successful.
- Regression validation was performed before the manifest version increment.

### Known Limitations

- Existing runtime limitations remain unchanged.
- The 89 previously reported diagnostics in five existing test scripts
  remain deferred technical debt.
- PKI tests validate publication infrastructure, not end-to-end certificate
  revocation behavior or every possible IIS configuration.

## [0.3.0] - 2026-12-01

### Added

#### PKI Publication Infrastructure

- Added `Install-ALEPKIPublicationPoint` for installing and
  configuring IIS-based PKI publication infrastructure.
- Added IIS role and service validation.
- Added dedicated website and application pool configuration.
- Added CRL, AIA and CPS publication directories.
- Added configurable hostname, website name, physical path and port.
- Added PKI-specific MIME mappings.
- Added HTTP cache configuration and entity tag support.
- Added anonymous access and disabled directory browsing.
- Added HTTP request method restrictions allowing GET and HEAD.
- Added URL double-escaping configuration scoped to the CRL directory.
- Added W3C logging configuration.
- Added HTTP beacon creation and validation.
- Added idempotent configuration and protection against
  conflicting existing configuration.
- Added structured result objects containing 13 operational properties.
- Integrated PKI operations with the existing remote execution
  and error-handling architecture.

#### Documentation

- Added comprehensive comment-based help for
  `Install-ALEPKIPublicationPoint`.
- Added PKI requirements, usage examples, configuration behavior,
  output contract and known limitations to the README.

### Changed

- Extended the public module structure with a dedicated PKI directory.
- Updated the module manifest to export `Install-ALEPKIPublicationPoint`.
- Increased the number of public functions from six to seven.
- Updated module version, description, discovery tags and release notes.
- Updated README deployment integration and development roadmap.
- Removed unused diagnostic variables from the PKI function and
  documented targeted analyzer suppressions for remote parameter transfer.

### Validation

- PKI functional, negative, recovery and idempotency tests: passed
  within the tested lab configuration.
- DNS failure detection and recovery: passed.
- Independent HTTP GET and HEAD validation: passed.
- Conditional HTTP requests using ETag and Last-Modified: passed.
- HTTP request method restrictions: passed.
- Independent HTTP accessibility from another lab machine: passed.
- Final public function acceptance: 2/2 executions passed,
  without dot-sourcing.
- Final output contract: 13/13 properties validated.
- PSScriptAnalyzer 1.25.0: zero reported diagnostics across all
  11 module runtime source files, including documented targeted
  suppressions.
- Updated module manifest and version 0.3.0 import: passed.
- All seven public function exports validated.
- Historical version 0.2.0 regression results are retained below;
  the complete 53-test suite was not rerun as part of this validation.

### Known Limitations

- PKI publication infrastructure does not publish actual CRLs,
  CA certificates or CPS documents.
- DNS records must be configured separately before HTTP validation.
- HTTP validation from the target server does not establish
  accessibility from every network or client.
- Custom ports and physical paths were not independently tested
  during final acceptance.
- Repository-wide static analysis identified 89 diagnostics in
  five existing test scripts (61 warnings and 28 informational
  findings, with no errors). These remain deferred technical debt.
- PKI validation was performed using individual console-based tests;
  a reusable PKI regression test script has not yet been added.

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
