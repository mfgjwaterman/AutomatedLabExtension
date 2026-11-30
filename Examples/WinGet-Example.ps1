<#
.SYNOPSIS
    Demonstrates AutomatedLabExtension WinGet functionality.

.DESCRIPTION
    Initializes WinGet and demonstrates package installation,
    inventory, updating and removal on AutomatedLab machines.

.NOTES
    Requires an active AutomatedLab environment.
    Run against dedicated lab machines.
    This example installs, updates and removes 7-Zip.
#>

#Requires -Version 7.3

[CmdletBinding()]
param (
    [Parameter(Mandatory)]
    [string[]]$ComputerName
)

Import-Module AutomatedLab -ErrorAction Stop
Import-Module AutomatedLabExtension -ErrorAction Stop

# Initialize WinGet.
Initialize-ALEWinGet -ComputerName $ComputerName

# Install 7-Zip.
Install-ALEWinGetPackage `
    -ComputerName $ComputerName `
    -PackageId '7zip.7zip' `
    -InstallerType 'wix'

# Retrieve installed packages.
Get-ALEWinGetPackage -ComputerName $ComputerName

# Update 7-Zip.
Update-ALEWinGetPackage `
    -ComputerName $ComputerName `
    -PackageId '7zip.7zip' `
    -InstallerType 'wix'

# Retrieve the installed 7-Zip version.
Get-ALEWinGetPackage `
    -ComputerName $ComputerName `
    -PackageId '7zip.7zip'

# Uninstall 7-Zip.
Uninstall-ALEWinGetPackage `
    -ComputerName $ComputerName `
    -PackageId '7zip.7zip'
