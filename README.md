# AutomatedLabExtension

Modular infrastructure and security extensions for AutomatedLab.

**Version:** 0.3.1\
**Author:** Michael Waterman\
**License:** MIT\
**Status:** Active development

## Introduction

AutomatedLabExtension extends the capabilities of
[AutomatedLab](https://github.com/AutomatedLab/AutomatedLab)
by providing reusable PowerShell functions for infrastructure
deployment, software management, DNS management, PKI publication
infrastructure and security configuration.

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

### PKI Publication Infrastructure

Introduced in version 0.3.0.

- Automated IIS installation and service validation.
- Dedicated website and application pool.
- CRL, AIA and CPS publication directories.
- PKI-specific MIME mappings.
- HTTP cache configuration and ETag support.
- Anonymous read access with directory browsing disabled.
- HTTP GET and HEAD request method restrictions.
- URL double escaping enabled specifically for the CRL directory.
- W3C logging configuration.
- HTTP beacon validation and structured result objects.
- Idempotent configuration and detection of conflicting resources.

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

### PKI Publication Infrastructure Requirements

- A Windows Server target capable of running IIS.
- Administrative permissions to install and configure IIS.
- A DNS hostname resolving to the intended publication server.
- HTTP connectivity to the configured port from the target server
  and intended clients.
- No conflicting IIS website or binding configuration.
- No pending restart that prevents successful installation.

WinGet and App Installer are not required for PKI publication
infrastructure deployment.

### Validated Operating Systems

| Operating system | Software management | DNS management |
| --- | --- | --- |
| Windows Server 2025 Standard (Desktop Experience) | Tested | Tested |
| Windows 11 Enterprise | Tested | Not tested |

Remote execution has been validated using Windows PowerShell 5.1.

PKI publication infrastructure was validated on LAB-SRV-03
in the development lab. The exact operating system edition
for this validation is not recorded here; no additional
operating system compatibility is claimed.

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

### PKI Publication Infrastructure

After creating the appropriate DNS record, deploy the publication point:

```powershell
Install-ALEPKIPublicationPoint `
    -ComputerName 'LAB-SRV-04' `
    -HostName 'pki.resource.michaelwaterman.nl'
```

This prepares the HTTP publication infrastructure. It does not
publish CA certificates, CRLs or CPS documents.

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

### PKI Publication Infrastructure

| Function | Description |
| --- | --- |
| Install-ALEPKIPublicationPoint | Installs, configures and validates an IIS-based PKI publication point |

Detailed help is available through PowerShell:

```powershell
Get-Help Install-ALEWinGetPackage -Full

Get-Help Add-ALEDnsRecord -Full

Get-Help Install-ALEPKIPublicationPoint -Full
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

### PKI Publication Infrastructure

#### Deploy a publication point using default settings

```powershell
Install-ALEPKIPublicationPoint `
    -ComputerName 'LAB-SRV-03' `
    -HostName 'pki.dev.corp.michaelwaterman.nl'
```

#### Configure a custom website, directory and port

```powershell
Install-ALEPKIPublicationPoint `
    -ComputerName 'LAB-SRV-03' `
    -HostName 'pki.dev.corp.michaelwaterman.nl' `
    -SiteName 'Custom PKI Publication Point' `
    -PhysicalPath 'D:\PKI\Publication' `
    -Port 8080
```

This is an illustrative configuration for a suitable target,
not a separately validated deployment scenario. Ensure that
the path, port and IIS configuration are appropriate.

#### Display structured publication point results

```powershell
Install-ALEPKIPublicationPoint `
    -ComputerName 'LAB-SRV-03' `
    -HostName 'pki.dev.corp.michaelwaterman.nl' |
    Format-List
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

## PKI Publication Point Behavior

### Parameters

| Parameter | Required | Default |
| --- | --- | --- |
| ComputerName | Yes | None |
| HostName | Yes | None |
| SiteName | No | PKI Publication Point |
| PhysicalPath | No | C:\inetpub\pki |
| Port | No | 80 |

HostName specifies the fully qualified DNS hostname used in
the HTTP website binding. Port accepts values from 1 to 65535.

### Publication Directory Structure

```text
C:\inetpub\pki\
├── crl/
├── aia/
├── cps/
└── beacon.txt
```

The directories are intended for Certificate Revocation Lists
(CRLs), Authority Information Access (AIA) resources and
Certification Practice Statement (CPS) documents.

The function prepares these directories but does not publish
the corresponding PKI artifacts.

### HTTP Configuration

| Setting | Configuration |
| --- | --- |
| Website binding | HTTP, configured port and hostname |
| Application pool | Dedicated, Integrated, no managed runtime |
| Anonymous authentication | Enabled |
| Directory browsing | Disabled |
| Allowed HTTP methods | GET and HEAD |
| HTTP cache policy | DisableCache |
| ETag | Enabled |
| URL double escaping | Enabled for the CRL directory only |
| Logging | W3C, daily |

The CRL-specific double-escaping configuration supports
publication paths that require encoded characters without
enabling the setting across the entire website.

| Extension | MIME type |
| --- | --- |
| .crl | application/pkix-crl |
| .cer | application/pkix-cert |
| .crt | application/x-x509-ca-cert |
| .html | text/html |
| .txt | text/plain |

### Idempotency

Install-ALEPKIPublicationPoint is designed to be executed
repeatedly. Matching configuration is preserved, required
configuration is established, and conflicting resources are
not silently overwritten.

Action is Updated when configuration changes are made and
Unchanged when the existing configuration already matches.

### HTTP Validation

The function retrieves beacon.txt over HTTP from the target
publication server using the configured hostname and port.

Validation checks HTTP status 200, text/plain content type,
the exact 21-byte ASCII beacon content, the no-cache directive,
and the presence of ETag and Last-Modified headers.

Successful validation confirms the configured endpoint from
the target server. It does not guarantee accessibility from
every machine or network in the lab.

DNS aliases do not automatically create additional IIS
hostname bindings. Use the configured hostname in publication
URLs unless additional bindings have been configured separately.

### Structured Result Objects

| Property | Description |
| --- | --- |
| ComputerName | Target publication server |
| HostName | Configured DNS hostname |
| SiteName | IIS website name |
| PhysicalPath | Website root directory |
| Port | HTTP port |
| ApplicationPoolName | Dedicated application pool name |
| WebsiteBinding | Configured IIS binding |
| WebsiteState | IIS website state |
| BeaconUri | HTTP validation endpoint |
| HttpStatusCode | HTTP beacon response status |
| HttpResponseTimeMs | Measured HTTP request duration in milliseconds |
| Action | Updated or Unchanged |
| Validated | Overall configuration and HTTP validation result |

No successful result object is returned when an operation
fails with an operational error. Additional PowerShell
remoting metadata may be present.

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

# Install and validate the PKI publication infrastructure.
Install-ALEPKIPublicationPoint `
    -ComputerName 'LAB-SRV-04' `
    -HostName 'pki.resource.michaelwaterman.nl'

# Display deployment summary.
Show-LabDeploymentSummary -Summary
```

The DNS record prepares the namespace for the Public Key
Infrastructure (PKI) publication endpoint. The publication
point function then installs and validates the corresponding
HTTP infrastructure.

CA certificate, CRL and CPS publication remain separate
deployment activities.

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

Operational errors in Install-ALEPKIPublicationPoint are
reported through the internal execution wrapper. A failed
operation may leave partially configured infrastructure.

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

| Test script | v0.1.0 | v0.2.0 development | v0.3.1 |
| --- | ---: | ---: | ---: |
| Test-ALEModule.ps1 | 7 | 7 | 7 |
| Test-ALEWinGetLifecycle.ps1 | 14 | 14 | 14 |
| Test-ALEWinGetErrorHandling.ps1 | 4 | 4 | 4 |
| Test-ALEDnsRecordLifecycle.ps1 | - | 12 | 12 |
| Test-ALEDnsRecordErrorHandling.ps1 | - | 16 | 16 |
| Test-ALEPKIPublicationPointLifecycle.ps1 | - | - | 25 |
| Test-ALEPKIPublicationPointErrorHandling.ps1 | - | - | 27 |
| **Total** | **25** | **53** | **105** |

All 25 regression checks passed during version 0.1.0
release validation.

All 53 regression checks passed during version 0.2.0
release validation.

All 105 regression checks passed during version 0.3.1
pre-release validation.

### Version 0.3.1 Validation

| Validation category | Result |
| --- | --- |
| Module validation | 7/7 passed |
| WinGet lifecycle | 14/14 passed |
| WinGet error handling | 4/4 passed |
| DNS lifecycle | 12/12 passed |
| DNS error handling | 16/16 passed |
| PKI lifecycle | 25/25 passed |
| PKI error handling | 27/27 passed |
| **Total regression tests** | **105/105 passed** |
| New PKI test script static analysis | 0 diagnostics |
| Final PKI regression after analyzer corrections | 52/52 passed |
| PKI IIS and DNS fixture cleanup | Successful |

This patch adds reusable PKI regression tests without changing
public function implementations. The full suite was executed
before the manifest version increment. The two new scripts were
rerun after static analysis corrections, with no skipped tests,
execution errors or cleanup errors.

The 89 previously reported diagnostics in five existing test
scripts remain deferred technical debt. Zero diagnostics are
claimed for the two new scripts, not the entire repository.

### Historical v0.2.0 Development Validation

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

### Version 0.3.0 Validation

| Validation category | Result |
| --- | --- |
| PKI publication point functional scenarios | Passed |
| DNS failure and recovery | Passed |
| Independent GET and HEAD requests | Passed |
| Conditional HTTP requests | Passed |
| HTTP method restrictions | Passed |
| Independent HTTP access from another lab machine | Passed |
| Idempotency and output contract | Passed |
| Public function acceptance | 2/2 passed |
| Module runtime static analysis | 0 diagnostics across 11 files |
| Updated module manifest validation | Passed |

The final functional acceptance was performed before the
manifest version increment. The updated v0.3.0 manifest
was subsequently imported and validated independently.

The historical 53 regression checks are not claimed to have
been rerun for v0.3.0. PKI validation was performed using
individual PowerShell console tests; no dedicated reusable
PKI regression script was included in v0.3.0.

A repository-wide PSScriptAnalyzer run reported 89 diagnostics
(61 warnings and 28 informational findings) in five existing
test scripts, with no errors. These findings remain open as
technical debt. Runtime analysis reported zero diagnostics
with documented targeted suppressions.

### Module Validation

Requires PSScriptAnalyzer.

```powershell
.\Tests\Test-ALEModule.ps1
```

Static code analysis covers the module manifest, module
loader, public functions and private functions.

The Tests and Examples directories are outside the runtime
static analysis scope. Repository-wide analysis is a separate
quality check.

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

### PKI Lifecycle Validation

```powershell
.\Tests\Test-ALEPKIPublicationPointLifecycle.ps1 `
    -ComputerName 'LAB-SRV-03' `
    -DnsServer 'LAB-DC-02' `
    -ZoneName 'dev.corp.michaelwaterman.nl' `
    -ClientComputerName 'LAB-SRV-02' `
    -AllowInfrastructureChanges
```

The 25 tests cover deployment, the structured output contract,
IIS roles and services, publication directories, website and
application pool configuration, MIME mappings, caching,
authentication, request filtering, scoped URL double escaping,
logging and beacon integrity. Independent HTTP GET, HEAD and
conditional requests, restricted methods, client accessibility,
idempotency and configuration preservation are also validated.

### PKI Error-Handling Validation

```powershell
.\Tests\Test-ALEPKIPublicationPointErrorHandling.ps1 `
    -ComputerName 'LAB-SRV-03' `
    -DnsServer 'LAB-DC-02' `
    -ZoneName 'dev.corp.michaelwaterman.nl' `
    -ClientComputerName 'LAB-SRV-02' `
    -AllowInfrastructureChanges
```

The 27 tests cover invalid parameters, unknown lab machines,
conflicting paths, application pools, websites, bindings, MIME
mappings, authentication, HTTP methods and beacon resources.
They also validate failure with an initially unpublished DNS
hostname and recovery after publishing the DNS record.

Both scripts require an active lab, an IIS-equipped Windows
Server, a writable primary DNS zone and a separate client
machine. Adjust the example names to match your lab.
The error-handling script intentionally generates errors and
relies on English-language error messages.

### Test Safety

Software lifecycle tests require explicit permission through
the AllowSoftwareChanges parameter.

DNS regression tests require explicit permission through
the AllowDnsChanges parameter.

DNS tests use unique temporary record names and validate
their prerequisites before creating test records.

PKI regression tests require explicit permission through
AllowInfrastructureChanges. They use unique temporary IIS and
DNS resources, validate prerequisites and verify cleanup.
The error-handling test clears the target server DNS client
cache. IIS role services are not uninstalled, and IIS logs
and DNS cache entries may remain after execution.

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

### PKI Publication Infrastructure

- A single target publication server is specified per invocation.
- DNS records must be configured separately.
- Only HTTP publication infrastructure is configured.
- Additional hostname bindings are not created automatically.
- CA certificates, CRLs and CPS documents are not published.
- HTTP validation is performed from the target server.
- Independent client access must be verified where required.
- Custom website paths and ports have not been independently
  validated as deployment scenarios.
- A restart requirement may interrupt deployment.
- Successful infrastructure validation does not establish
  end-to-end PKI availability or certificate revocation behavior.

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
│   ├── DNS/
│   │   └── Add-ALEDnsRecord.ps1
│   └── PKI/
│       └── Install-ALEPKIPublicationPoint.ps1
├── Private/
├── Tests/
│   ├── Test-ALEModule.ps1
│   ├── Test-ALEWinGetLifecycle.ps1
│   ├── Test-ALEWinGetErrorHandling.ps1
│   ├── Test-ALEDnsRecordLifecycle.ps1
│   ├── Test-ALEDnsRecordErrorHandling.ps1
│   ├── Test-ALEPKIPublicationPointLifecycle.ps1
│   └── Test-ALEPKIPublicationPointErrorHandling.ps1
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
- [x] HTTP-based PKI publication infrastructure.
- [x] Automated PKI publication point regression tests.

### Planned Development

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