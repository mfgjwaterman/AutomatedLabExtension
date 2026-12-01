# AutomatedLabExtension — Development Status

Checkpoint: 2026-12-01 | Process revision: 1.0

## Repository and current objective

- GitHub: https://github.com/mfgjwaterman/AutomatedLabExtension
- Local: `E:\Github\AutomatedLabExtension`
- Process: `DEVELOPMENT.md`
- Latest software release: [v0.3.1](https://github.com/mfgjwaterman/AutomatedLabExtension/releases/tag/v0.3.1)
- Release merge commit: `bdcc63b5669e5069b035306fe5e55f9e53784c6e`
- PR: [#2](https://github.com/mfgjwaterman/AutomatedLabExtension/pull/2)
- Last reported branch: `main`; final release checks confirmed by maintainer, raw final command output not retained here.

**Next action:** Review and approve both process documents, verify local branch and working tree, and publish via a documentation-only branch and PR. Do not increment the module version or create a release tag.

After documentation merge, initialize v0.4.0: Standalone Root Certification Authority deployment. No implementation or development branch has been confirmed. Function names, CA configuration, key management and test design remain undecided.

## Completed v0.3.1 baseline

| Validation | Result |
|---|---:|
| Module | 7/7 |
| WinGet lifecycle | 14/14 |
| WinGet error handling | 4/4 |
| DNS lifecycle | 12/12 |
| DNS error handling | 16/16 |
| PKI lifecycle | 25/25 |
| PKI error handling | 27/27 |
| Total | 105/105 |
| Final PKI rerun after analyzer corrections | 52/52 |
| Module validation after version increment | 7/7 |

Full suite ran before manifest version increment. No functional production changes in v0.3.1. New PKI scripts reported zero analyzer diagnostics; module runtime analysis passed. PKI and DNS fixture cleanup verified. Final manifest imported as 0.3.1 with seven public exports.

Historical technical debt: 89 diagnostics in five existing test scripts (61 warnings, 28 informational, no errors), reported during v0.3.0; not a fresh repository-wide count.

## Established decisions

Public areas: Software, DNS, PKI. Existing private execution wrapper and standalone regression architecture retained. No new runner or standalone PKI example added in v0.3.1. Root documentation and manifest updates batched at release closure.

PKI publication point prepares IIS HTTP infrastructure, not actual CA certificate, CRL or CPS publication. DNS is configured separately. Existing limitations remain in README.md.

PKI negative suite verifies initial failure using a fresh unpublished hostname, followed by DNS publication and recovery. Earlier tests showed HTTP success despite DNS resolution failure after previous successful access; exact mechanism unproven. Do not claim initial-failure test proves behavior after removal of an already-used record.

## Last validated lab context

AutomatedLab 5.61.0, Hyper-V, ADLab. Host minimum PowerShell 7.3; remote Windows PowerShell 5.1 previously validated. Historical addresses; verify before reuse.

| Machine | Domain | IPv4 |
|---|---|---|
| LAB-DC-01 | corp.michaelwaterman.nl | 192.168.66.3 |
| LAB-DC-02 | dev.corp.michaelwaterman.nl | 192.168.66.4 |
| LAB-DC-03 | resource.michaelwaterman.nl | 192.168.66.5 |
| LAB-CA-01 | corp.michaelwaterman.nl | 192.168.66.6 |
| LAB-SRV-01 | corp.michaelwaterman.nl | 192.168.66.7 |
| LAB-CA-02 | dev.corp.michaelwaterman.nl | 192.168.66.8 |
| LAB-SRV-02 | dev.corp.michaelwaterman.nl | 192.168.66.9 |
| LAB-SRV-03 | dev.corp.michaelwaterman.nl | 192.168.66.10 |
| LAB-CA-03 | resource.michaelwaterman.nl | 192.168.66.11 |
| LAB-CA-04 | resource.michaelwaterman.nl | 192.168.66.12 |
| LAB-SRV-04 | resource.michaelwaterman.nl | 192.168.66.13 |
| LAB-WRK-01 | resource.michaelwaterman.nl | 192.168.66.14 |
| LAB-RootCA-01 | Workgroup | 192.168.66.15 |

## Validated regression commands

Run individually from repository root in an appropriate dedicated active lab. Retained for reuse, not an instruction to rerun now. Confirm package availability and prerequisites. Lifecycle tests intentionally change software, DNS or IIS state.

```powershell
.\Tests\Test-ALEModule.ps1

.\Tests\Test-ALEWinGetLifecycle.ps1 `
    -ComputerName 'LAB-SRV-04', 'LAB-WRK-01' `
    -AllowSoftwareChanges

.\Tests\Test-ALEWinGetErrorHandling.ps1 `
    -ComputerName 'LAB-SRV-04', 'LAB-WRK-01'

.\Tests\Test-ALEDnsRecordLifecycle.ps1 `
    -ComputerName 'LAB-DC-03' `
    -ZoneName 'resource.michaelwaterman.nl' `
    -IPv4Address '192.168.66.13' `
    -AllowDnsChanges

.\Tests\Test-ALEDnsRecordErrorHandling.ps1 `
    -ComputerName 'LAB-DC-03' `
    -StubZoneComputerName 'LAB-DC-01' `
    -NonDnsComputerName 'LAB-SRV-04' `
    -ZoneName 'resource.michaelwaterman.nl' `
    -IPv4Address '192.168.66.13' `
    -ConflictingIPv4Address '192.168.66.99' `
    -AllowDnsChanges

.\Tests\Test-ALEPKIPublicationPointLifecycle.ps1 `
    -ComputerName 'LAB-SRV-03' `
    -DnsServer 'LAB-DC-02' `
    -ZoneName 'dev.corp.michaelwaterman.nl' `
    -ClientComputerName 'LAB-SRV-02' `
    -AllowInfrastructureChanges

.\Tests\Test-ALEPKIPublicationPointErrorHandling.ps1 `
    -ComputerName 'LAB-SRV-03' `
    -DnsServer 'LAB-DC-02' `
    -ZoneName 'dev.corp.michaelwaterman.nl' `
    -ClientComputerName 'LAB-SRV-02' `
    -AllowInfrastructureChanges
```

## Active checkpoint

| Field | Current value |
|---|---|
| Target release | v0.4.0 (planned) |
| Active development branch | Not yet confirmed |
| Baseline commit | Verify after documentation merge |
| Phase / step | Before phase 1 |
| Last completed action | v0.3.1 closure |
| Next action | Approve and publish process documentation |
| Approved scope | Process documentation only |
| Changed/local-only files | Two draft process documents, not yet published |
| Open decisions | v0.4.0 requirements and design |
| Blockers | None reported; local state requires verification |
| Deferred debt | Historical analyzer findings |

Current local Git state and GitHub source were not freshly inspected during drafting; baseline derives from recorded release session and maintainer-provided outputs.

## Subsequent checkpoint instructions

Update the active checkpoint at meaningful milestones. Add approved design decisions, test register or its location, file revisions, exact execution commands, results and cleanup evidence, unresolved failures and next actionable step. Explicitly identify uncommitted work and distinguish confirmed facts from assumptions. Preserve relevant baseline evidence or link its historical revision. Do not publish sensitive environment details without maintainer review.
