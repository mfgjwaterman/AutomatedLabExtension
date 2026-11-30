# AutomatedLabExtension

Modular infrastructure and security extensions for AutomatedLab.

**Version:** 0.2.0\
**Author:** Michael Waterman\
**License:** MIT\
**Status:** Active development

## Introduction

AutomatedLabExtension extends the capabilities of
[AutomatedLab](https://github.com/AutomatedLab/AutomatedLab)
by providing reusable PowerShell functions for infrastructure
deployment, software management and security configuration.

The project follows a simple design philosophy:

- Keep deployment scripts simple and readable.
- Provide reusable, modular functionality.
- Maintain deployment continuity when operational errors occur.
- Minimize external dependencies.
- Introduce complexity only when it provides practical value.
- Validate functionality through reproducible regression tests.

AutomatedLabExtension is an independent community project
and is not an official component of AutomatedLab.

## Features

### Software Management

Introduced in version 0.1.0.

- WinGet source initialization and recovery.
- Unattended software installation.
- Installed software inventory.
- Software updates.
- Software removal.
- Multiple target machine support.
- Version-specific package management.
- Installer type, architecture and scope selection.
- Per-machine error isolation.
- UTF-8 output processing.
- Native process exit code handling.

### DNS Management

Introduced on the version 0.2.0 development branch.

- DNS A record creation.
- DNS CNAME record creation.
- Idempotent record management.
- Protection against conflicting record values.
- Protection against incompatible record types.
- Optional custom Time to Live (TTL).
- Preservation of existing record TTL values.
- DNS Server service validation.
- DNS zone suitability validation.
- DNS resolution validation against the target DNS server.
- Support for CNAME records with non-existent targets.
- Self-referencing CNAME detection.
- Structured PowerShell result objects.
- Deployment continuity when operational errors occur.

## Requirements

### Deployment Host

- PowerShell 7.3 or later.
- AutomatedLab installed.
- An active AutomatedLab environment.

### General Target Machine Requirements

- Appropriate administrative permissions.
- PowerShell remoting connectivity.

### Software Management Requirements

- Windows with WinGet and App Installer available.
- Internet connectivity to the required package sources.

### DNS Management Requirements

- A running Windows DNS Server service.
- An existing writable primary forward lookup zone.
- Sufficient permissions to manage DNS records.

WinGet and App Installer are not required when using
DNS management functionality.

### Validated Operating Systems

| Operating system | Software management | DNS management |
| --- | --- | --- |
| Windows Server 2025 Standard (Desktop Experience) | Tested | Tested |
| Windows 11 Enterprise | Tested | Not tested |

Remote execution has been validated using Windows PowerShell 5.1.

## Installation

Download or clone this repository.

From the repository root, run:

```powershell
Import-Module .\AutomatedLabExtension.psd1 -Force
```

Alternatively, copy the AutomatedLabExtension module directory
to a location included in your PowerShell module path.

The module can then be imported using:

```powershell
Import-Module AutomatedLabExtension
```

To use functionality currently under development, check out
the corresponding development branch before importing the module.

Development branches may contain functionality that has not
yet been included in an official release.

## Quick Start

### Software Management

After deploying an AutomatedLab environment, retrieve the
target machines and initialize WinGet:

```powershell
$computers = @(Get-LabVM | Select-Object -ExpandProperty Name)

Initialize-ALEWinGet -ComputerName $computers
```

Install software:

```powershell
Install-ALEWinGetPackage `
    -ComputerName $computers `
    -PackageId '7zip.7zip' `
    -InstallerType 'wix'
```

Retrieve installed packages:

```powershell
Get-ALEWinGetPackage -ComputerName $computers
```

### DNS Management

Create and validate a DNS A record:

```powershell
Add-ALEDnsRecord `
    -ComputerName 'LAB-DC-03' `
    -ZoneName 'resource.michaelwaterman.nl' `
    -Name 'pki' `
    -RecordType A `
    -IPv4Address '192.168.66.13'
```

Create and validate a DNS CNAME record:

```powershell
Add-ALEDnsRecord `
    -ComputerName 'LAB-DC-03' `
    -ZoneName 'resource.michaelwaterman.nl' `
    -Name 'cdp' `
    -RecordType CNAME `
    -TargetFQDN 'pki.resource.michaelwaterman.nl'
```

Adjust machine names, DNS zones and IP addresses to match
your AutomatedLab environment.

## Available Functions

### Software Management

| Function | Description |
| --- | --- |
| Initialize-ALEWinGet | Initializes and validates WinGet sources |
| Install-ALEWinGetPackage | Installs a software package |
| Get-ALEWinGetPackage | Retrieves installed software packages |
| Update-ALEWinGetPackage | Updates an installed software package |
| Uninstall-ALEWinGetPackage | Removes an installed software package |

### DNS Management

| Function | Description |
| --- | --- |
| Add-ALEDnsRecord | Creates and validates DNS A and CNAME records |

Detailed help is available through PowerShell:

```powershell
Get-Help Install-ALEWinGetPackage -Full

Get-Help Add-ALEDnsRecord -Full
```

## Usage Examples

### Software Management

#### Initialize WinGet

```powershell
Initialize-ALEWinGet -ComputerName 'LAB-SRV-01'
```

#### Install a specific package version

```powershell
Install-ALEWinGetPackage `
    -ComputerName 'LAB-SRV-01' `
    -PackageId '7zip.7zip' `
    -Version '26.05' `
    -InstallerType 'wix'
```

#### Install PowerShell using an MSI installer

```powershell
Install-ALEWinGetPackage `
    -ComputerName 'LAB-SRV-01' `
    -PackageId 'Microsoft.PowerShell' `
    -InstallerType 'wix'
```

#### Retrieve a specific installed package

```powershell
Get-ALEWinGetPackage `
    -ComputerName 'LAB-SRV-01' `
    -PackageId 'Microsoft.PowerShell'
```

#### Update a package

```powershell
Update-ALEWinGetPackage `
    -ComputerName 'LAB-SRV-01' `
    -PackageId '7zip.7zip'
```

#### Remove a package

```powershell
Uninstall-ALEWinGetPackage `
    -ComputerName 'LAB-SRV-01' `
    -PackageId '7zip.7zip'
```

#### Target multiple machines

```powershell
Install-ALEWinGetPackage `
    -ComputerName 'LAB-SRV-01', 'LAB-WRK-01' `
    -PackageId 'Notepad++.Notepad++' `
    -InstallerType 'wix'
```

### DNS Management

#### Create an A record

```powershell
Add-ALEDnsRecord `
    -ComputerName 'LAB-DC-03' `
    -ZoneName 'resource.michaelwaterman.nl' `
    -Name 'pki' `
    -RecordType A `
    -IPv4Address '192.168.66.13'
```

#### Create a CNAME record

```powershell
Add-ALEDnsRecord `
    -ComputerName 'LAB-DC-03' `
    -ZoneName 'resource.michaelwaterman.nl' `
    -Name 'cdp' `
    -RecordType CNAME `
    -TargetFQDN 'pki.resource.michaelwaterman.nl'
```

#### Create a record with a custom TTL

```powershell
Add-ALEDnsRecord `
    -ComputerName 'LAB-DC-03' `
    -ZoneName 'resource.michaelwaterman.nl' `
    -Name 'aia' `
    -RecordType CNAME `
    -TargetFQDN 'pki.resource.michaelwaterman.nl' `
    -TimeToLive (New-TimeSpan -Minutes 30)
```

#### Retrieve an IP address dynamically from AutomatedLab

```powershell
$ipAddress = (
    Get-LabVM -ComputerName 'LAB-SRV-04'
).IpV4Address.ToString()

Add-ALEDnsRecord `
    -ComputerName 'LAB-DC-03' `
    -ZoneName 'resource.michaelwaterman.nl' `
    -Name 'pki' `
    -RecordType A `
    -IPv4Address $ipAddress
```

This avoids hardcoding IP addresses in deployment scripts
when AutomatedLab assigns addresses dynamically.

#### Display structured DNS results

```powershell
Add-ALEDnsRecord `
    -ComputerName 'LAB-DC-03' `
    -ZoneName 'resource.michaelwaterman.nl' `
    -Name 'pki' `
    -RecordType A `
    -IPv4Address '192.168.66.13' |
    Select-Object FQDN, RecordType, TimeToLive, Action, Validated
```

## DNS Management Behavior

### Idempotency

Add-ALEDnsRecord is designed to be executed repeatedly
without modifying existing matching records.

If a record already exists with the requested IPv4 address
or CNAME target, the existing record is preserved.

| Scenario | Behavior |
| --- | --- |
| Record does not exist | Create and validate |
| Existing record matches | Preserve and validate |
| Existing record has a conflicting value | Report an error |
| Existing record has an incompatible type | Report an error |
| Multiple A records exist | Report an error |
| Existing record has a different TTL | Preserve existing TTL |

Existing DNS records are never intentionally overwritten.

### Time to Live

The TimeToLive parameter is optional.

If omitted, the DNS server determines the default TTL
for newly created records.

When a matching record already exists, its configured TTL
is preserved, even if a different TTL is explicitly requested.

The returned result object contains the actual configured
TTL rather than the requested TTL or the remaining lifetime
of a cached DNS response.

### DNS Validation

DNS records are validated by querying the local DNS service
on the specified target DNS server.

For A records, validation confirms that the DNS server
returns the expected IPv4 address.

For CNAME records, validation confirms that the DNS server
returns the expected alias target.

The CNAME target itself does not need to resolve to an
IP address.

This allows DNS aliases to be created before their target
systems or records become available during phased deployments.

Successful validation confirms the DNS response from the
specified server. It does not guarantee DNS resolution from
every machine or network in the lab.

### Structured Result Objects

Add-ALEDnsRecord returns a structured PowerShell object
when record creation and validation, or validation of an
existing matching record, succeeds.

| Property | Description |
| --- | --- |
| ComputerName | DNS server hosting the record |
| ZoneName | DNS zone containing the record |
| Name | Relative hostname |
| FQDN | Fully qualified domain name |
| RecordType | A or CNAME |
| IPv4Address | IPv4 address for an A record |
| TargetFQDN | Target hostname for a CNAME record |
| TimeToLive | Actual configured TTL |
| Action | Created or Unchanged |
| Validated | Indicates successful DNS validation |

The Action property indicates whether a record was created
or an existing matching record was preserved.

No successful result object is returned when an operation fails.

Additional PowerShell remoting metadata may be present
in the returned object.

## Deployment Integration

AutomatedLabExtension is designed to be integrated into existing
AutomatedLab deployment scripts.

The following example assumes that the lab definition has
already been created and contains the referenced machines
and DNS infrastructure.

```powershell
Import-Module AutomatedLab
Import-Module AutomatedLabExtension

# Deploy the lab.
Install-Lab

# Retrieve target machines.
$computers = @(Get-LabVM | Select-Object -ExpandProperty Name)

# Initialize WinGet.
Initialize-ALEWinGet -ComputerName $computers

# Install additional software.
Install-ALEWinGetPackage `
    -ComputerName $computers `
    -PackageId 'Microsoft.PowerShell' `
    -InstallerType 'wix'

# Retrieve the IP address of the PKI publication server.
$pkiServerAddress = (
    Get-LabVM -ComputerName 'LAB-SRV-04'
).IpV4Address.ToString()

# Create the DNS A record.
Add-ALEDnsRecord `
    -ComputerName 'LAB-DC-03' `
    -ZoneName 'resource.michaelwaterman.nl' `
    -Name 'pki' `
    -RecordType A `
    -IPv4Address $pkiServerAddress

# Create the CDP DNS alias.
Add-ALEDnsRecord `
    -ComputerName 'LAB-DC-03' `
    -ZoneName 'resource.michaelwaterman.nl' `
    -Name 'cdp' `
    -RecordType CNAME `
    -TargetFQDN 'pki.resource.michaelwaterman.nl'

# Create the AIA DNS alias.
Add-ALEDnsRecord `
    -ComputerName 'LAB-DC-03' `
    -ZoneName 'resource.michaelwaterman.nl' `
    -Name 'aia' `
    -RecordType CNAME `
    -TargetFQDN 'pki.resource.michaelwaterman.nl'

# Display deployment summary.
Show-LabDeploymentSummary -Summary
```

The DNS records in this example prepare the namespace for
future Public Key Infrastructure (PKI) publication endpoints.

Creating DNS records does not install or configure the
corresponding HTTP services.

## Error Handling

AutomatedLabExtension is designed to maintain deployment
continuity when individual machine operations fail.

Operational errors handled by the internal execution wrapper
are reported as non-terminating PowerShell errors, including
when the caller uses ErrorActionPreference set to Stop.

For functions supporting multiple target machines, each
target machine is processed independently.

A failure on one machine does not prevent subsequent machines
from being processed.

Explicit local validation errors in Add-ALEDnsRecord are
also reported as non-terminating errors.

PowerShell parameter binding errors and other errors occurring
outside the execution wrapper may still terminate execution.

Deployment continuity does not guarantee deployment success.

Always review reported errors and verify the resulting
system configuration.

## Default Package Settings

| Setting | Default |
| --- | --- |
| Package source | winget |
| Architecture | x64 |
| Installation scope | machine |
| Installation mode | Silent |
| Interactivity | Disabled |
| Package agreements | Automatically accepted |
| Source agreements | Automatically accepted |
| Machine execution | Sequential |

Architecture and scope defaults apply to installation and
update operations. Uninstallation defaults to machine scope.

Installer availability depends on the package manifest.

Not all packages support every installer type, architecture
or installation scope.

## Testing

AutomatedLabExtension includes reusable PowerShell regression
test scripts without requiring an external test framework.

PSScriptAnalyzer is required for static code analysis and
module validation, but is not a runtime dependency.

### Regression Test Results

| Test script | v0.1.0 | v0.2.0 development |
| --- | ---: | ---: |
| Test-ALEModule.ps1 | 7 | 7 |
| Test-ALEWinGetLifecycle.ps1 | 14 | 14 |
| Test-ALEWinGetErrorHandling.ps1 | 4 | 4 |
| Test-ALEDnsRecordLifecycle.ps1 | - | 12 |
| Test-ALEDnsRecordErrorHandling.ps1 | - | 16 |
| **Total** | **25** | **53** |

All 25 regression checks passed during version 0.1.0
release validation.

All 53 regression checks passed during version 0.2.0
release validation.

### Current Development Validation

| Validation category | Result |
| --- | --- |
| Module validation | 7/7 passed |
| WinGet lifecycle | 14/14 passed |
| WinGet error handling | 4/4 passed |
| DNS lifecycle | 12/12 passed |
| DNS error handling | 16/16 passed |
| Static code analysis | 0 reported findings |
| DNS lifecycle test cleanup | Successful |
| DNS error-handling test cleanup | Successful |

These results represent the validated test scenarios
within the tested AutomatedLab environment.

They do not imply compatibility with every possible
operating system, DNS configuration or software package.

### Module Validation

Requires PSScriptAnalyzer.

```powershell
.\Tests\Test-ALEModule.ps1
```

Static code analysis covers the module manifest, module
loader, public functions and private functions.

The Tests and Examples directories are outside the current
static analysis scope.

### WinGet Lifecycle Validation

```powershell
.\Tests\Test-ALEWinGetLifecycle.ps1 `
    -ComputerName 'LAB-SRV-04', 'LAB-WRK-01' `
    -InitialVersion '26.05' `
    -TargetVersion '26.06' `
    -AllowSoftwareChanges
```

This test installs, updates and removes 7-Zip.

Use dedicated test machines only.

The specified package versions must remain available from
the configured WinGet source.

### WinGet Error-Handling Validation

```powershell
.\Tests\Test-ALEWinGetErrorHandling.ps1 `
    -ComputerName 'LAB-SRV-04', 'LAB-WRK-01'
```

This test intentionally generates operational errors.

### DNS Lifecycle Validation

```powershell
.\Tests\Test-ALEDnsRecordLifecycle.ps1 `
    -ComputerName 'LAB-DC-03' `
    -ZoneName 'resource.michaelwaterman.nl' `
    -IPv4Address '192.168.66.13' `
    -AllowDnsChanges
```

This test validates:

- A and CNAME record creation.
- Independent DNS record verification.
- Idempotency.
- Custom TTL configuration.
- Preservation of existing TTL values.
- CNAME records with non-existent targets.

Temporary DNS records use unique names and are
automatically removed after test execution.

Record removal is independently verified.

### DNS Error-Handling Validation

```powershell
.\Tests\Test-ALEDnsRecordErrorHandling.ps1 `
    -ComputerName 'LAB-DC-03' `
    -StubZoneComputerName 'LAB-DC-01' `
    -NonDnsComputerName 'LAB-SRV-04' `
    -ZoneName 'resource.michaelwaterman.nl' `
    -IPv4Address '192.168.66.13' `
    -ConflictingIPv4Address '192.168.66.99' `
    -AllowDnsChanges
```

This test validates:

- Conflicting IPv4 addresses.
- Conflicting CNAME targets.
- Multiple existing A records.
- Incompatible DNS record types.
- Self-referencing CNAME records.
- Non-existent DNS zones.
- Stub zone rejection.
- Missing DNS Server services.
- Invalid parameter values.
- Deployment continuity.
- Existing DNS record integrity.

The test requires:

- A writable primary forward lookup zone.
- A corresponding stub zone on another DNS server.
- A target machine without the DNS Server service.

Test fixtures are created independently using native
Windows DNS Server cmdlets.

The original test record state is compared against the
resulting state after the negative tests.

Temporary records are automatically removed and their
removal is independently verified.

The error-handling tests currently rely on English-language
error messages.

### Test Safety

Software lifecycle tests require explicit permission through
the AllowSoftwareChanges parameter.

DNS regression tests require explicit permission through
the AllowDnsChanges parameter.

DNS tests use unique temporary record names and validate
their prerequisites before creating test records.

Always execute regression tests in a dedicated lab
environment.

## Known Limitations

### General

- WhatIf and Confirm are not implemented.
- Operating systems outside the validated test matrix
  have not been formally tested.
- PSScriptAnalyzer reports no remaining diagnostics within
  the configured analysis scope, including documented,
  targeted rule suppressions.
- Deployment continuity does not guarantee successful
  completion of every individual operation.

### Software Management

- WinGet and App Installer must already be available.
- WinGet source registration applies to the execution user.
- Target machines are processed sequentially.
- Package inventory is returned as text rather than
  structured PowerShell objects.
- Native process output is buffered until execution completes.
- Native process execution has no configurable timeout.
- Machine-wide MSIX installation may be restricted by
  the WinGet execution context.
- Package availability and installer behavior depend on
  external package sources.

### DNS Management

- Only A and CNAME records are supported.
- A single target DNS server is specified per invocation.
- Multiple A records for the same hostname are not supported.
- PTR records are not created.
- DNS record modification and removal are not implemented.
- Existing record TTL values are not modified.
- DNS zones are not created or modified.
- Stub, secondary, reverse lookup and read-only zones
  are not supported.
- Self-referencing CNAME records are rejected.
- Indirect CNAME loops are not explicitly detected.
- CNAME target resolution to an IP address is not required.
- DNS validation is limited to the specified target server.
- Automatic rollback is not performed if DNS validation
  fails after record creation.
- Concurrent DNS record modifications are not explicitly
  coordinated.

## Project Structure

```text
AutomatedLabExtension/
├── AutomatedLabExtension.psd1
├── AutomatedLabExtension.psm1
├── Public/
│   ├── Software/
│   │   ├── Initialize-ALEWinGet.ps1
│   │   ├── Install-ALEWinGetPackage.ps1
│   │   ├── Get-ALEWinGetPackage.ps1
│   │   ├── Update-ALEWinGetPackage.ps1
│   │   └── Uninstall-ALEWinGetPackage.ps1
│   └── DNS/
│       └── Add-ALEDnsRecord.ps1
├── Private/
├── Tests/
│   ├── Test-ALEModule.ps1
│   ├── Test-ALEWinGetLifecycle.ps1
│   ├── Test-ALEWinGetErrorHandling.ps1
│   ├── Test-ALEDnsRecordLifecycle.ps1
│   └── Test-ALEDnsRecordErrorHandling.ps1
├── Examples/
├── README.md
├── CHANGELOG.md
└── LICENSE
```

## Roadmap

### Implemented

- [x] Modular PowerShell architecture.
- [x] Shared remote execution and error handling.
- [x] WinGet-based software management.
- [x] Automated module validation.
- [x] Automated WinGet regression tests.
- [x] DNS A and CNAME record management.
- [x] Automated DNS regression tests.

### Planned Development

- [ ] HTTP-based PKI publication infrastructure.
- [ ] Standalone Root Certification Authority deployment.
- [ ] Root CA certificate and CRL publication.
- [ ] Enterprise Issuing Certification Authority deployment.
- [ ] Certification Authority request processing.
- [ ] PKI infrastructure validation.

### Future Development

- Active Directory configuration.
- Additional DNS management functionality.
- Security configuration.
- Additional infrastructure deployment functions.

New functionality will be introduced based on practical
deployment requirements.

The roadmap represents development direction rather than
a commitment to specific release dates.

## Contributing

Feedback, bug reports and practical feature requests are welcome.

When reporting an issue, include the relevant operating system,
PowerShell version, AutomatedLab version, AutomatedLabExtension
version and error messages where possible.

## Author

Michael Waterman

- Website: https://michaelwaterman.nl
- GitHub: https://github.com/mfgjwaterman

## License

This project is licensed under the MIT License.

See the LICENSE file for details.