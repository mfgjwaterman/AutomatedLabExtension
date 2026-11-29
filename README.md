# AutomatedLabExtension

Modular infrastructure and security extensions for AutomatedLab.

**Version:** 0.1.0  
**Author:** Michael Waterman  
**License:** MIT  
**Status:** Initial release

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

AutomatedLabExtension is an independent community project
and is not an official component of AutomatedLab.

## Features

Version 0.1.0 introduces WinGet-based software management:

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

## Requirements

### Deployment host

- PowerShell 7.3 or later.
- AutomatedLab installed.
- An active AutomatedLab environment.

### Target machines

- Windows with WinGet and App Installer available.
- Internet connectivity to the required package sources.
- Appropriate administrative permissions.
- PowerShell remoting connectivity.

The module has been functionally validated against:

| Operating system | Status |
| --- | --- |
| Windows Server 2025 Standard (Desktop Experience) | Tested |
| Windows 11 Enterprise | Tested |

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

## Quick Start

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

## Available Functions

| Function | Description |
| --- | --- |
| Initialize-ALEWinGet | Initializes and validates WinGet sources |
| Install-ALEWinGetPackage | Installs a software package |
| Get-ALEWinGetPackage | Retrieves installed software packages |
| Update-ALEWinGetPackage | Updates an installed software package |
| Uninstall-ALEWinGetPackage | Removes an installed software package |

Detailed help is available through PowerShell:

```powershell
Get-Help Install-ALEWinGetPackage -Full
```

## Usage Examples

### Initialize WinGet

```powershell
Initialize-ALEWinGet -ComputerName 'LAB-SRV-01'
```

### Install a specific package version

```powershell
Install-ALEWinGetPackage `
    -ComputerName 'LAB-SRV-01' `
    -PackageId '7zip.7zip' `
    -Version '26.05' `
    -InstallerType 'wix'
```

### Install PowerShell using an MSI installer

```powershell
Install-ALEWinGetPackage `
    -ComputerName 'LAB-SRV-01' `
    -PackageId 'Microsoft.PowerShell' `
    -InstallerType 'wix'
```

### Retrieve a specific installed package

```powershell
Get-ALEWinGetPackage `
    -ComputerName 'LAB-SRV-01' `
    -PackageId 'Microsoft.PowerShell'
```

### Update a package

```powershell
Update-ALEWinGetPackage `
    -ComputerName 'LAB-SRV-01' `
    -PackageId '7zip.7zip'
```

### Remove a package

```powershell
Uninstall-ALEWinGetPackage `
    -ComputerName 'LAB-SRV-01' `
    -PackageId '7zip.7zip'
```

### Target multiple machines

```powershell
Install-ALEWinGetPackage `
    -ComputerName 'LAB-SRV-01', 'LAB-WRK-01' `
    -PackageId 'Notepad++.Notepad++' `
    -InstallerType 'wix'
```

## Deployment Integration

AutomatedLabExtension is designed to be integrated into existing
AutomatedLab deployment scripts.

```powershell
Import-Module AutomatedLab
Import-Module AutomatedLabExtension -RequiredVersion '0.1.0'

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

# Display deployment summary.
Show-LabDeploymentSummary -Summary
```

## Error Handling

AutomatedLabExtension is designed to maintain deployment
continuity when individual machine operations fail.

Operational errors handled by the internal execution wrapper
are reported as non-terminating PowerShell errors, including
when the caller uses ErrorActionPreference set to Stop.

Each target machine is processed independently.

A failure on one machine does not prevent subsequent machines
from being processed.

Parameter validation errors and errors occurring outside the
execution wrapper may still terminate execution.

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

Version 0.1.0 includes three reusable regression test scripts.

| Test script | Validated tests |
| --- | ---: |
| Test-ALEModule.ps1 | 7 |
| Test-ALEWinGetLifecycle.ps1 | 14 |
| Test-ALEWinGetErrorHandling.ps1 | 4 |
| Total | 25 |

All 25 regression checks passed during release validation.

### Module validation

Requires PSScriptAnalyzer.

```powershell
.\Tests\Test-ALEModule.ps1
```

### WinGet lifecycle validation

```powershell
.\Tests\Test-ALEWinGetLifecycle.ps1 `
    -ComputerName 'LAB-SRV-01', 'LAB-WRK-01' `
    -AllowSoftwareChanges
```

This test installs, updates and removes 7-Zip.
Use dedicated test machines only.

### Error handling validation

```powershell
.\Tests\Test-ALEWinGetErrorHandling.ps1 `
    -ComputerName 'LAB-SRV-01', 'LAB-WRK-01'
```

This test intentionally generates operational errors.

## Known Limitations

- WinGet and App Installer must already be available.
- WinGet source registration applies to the execution user.
- Target machines are processed sequentially.
- Package inventory is returned as text rather than
  structured PowerShell objects.
- Native process output is buffered until execution completes.
- Native process execution has no configurable timeout.
- WhatIf and Confirm are not implemented.
- Machine-wide MSIX installation may be restricted by
  the WinGet execution context.
- Package availability and installer behavior depend on
  external package sources.
- PSScriptAnalyzer reports no remaining diagnostics after
  documented, targeted rule suppressions.
- Operating systems outside the validated test matrix
  have not been formally tested.

## Project Structure

```text
AutomatedLabExtension/
├── AutomatedLabExtension.psd1
├── AutomatedLabExtension.psm1
├── Public/
│   └── Software/
├── Private/
├── Tests/
├── Examples/
├── README.md
├── CHANGELOG.md
└── LICENSE
```

## Roadmap

Future development may include:

- Public Key Infrastructure (PKI).
- Active Directory configuration.
- DNS management.
- Security configuration.
- Additional infrastructure deployment functions.

New functionality will be introduced based on practical
deployment requirements.

## Contributing

Feedback, bug reports and practical feature requests are welcome.

## Author

Michael Waterman

- Website: https://michaelwaterman.nl
- GitHub: https://github.com/mfgjwaterman

## License

This project is licensed under the MIT License.
See the LICENSE file for details.
