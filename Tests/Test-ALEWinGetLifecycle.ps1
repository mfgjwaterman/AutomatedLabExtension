<#
.SYNOPSIS
    Validates the AutomatedLabExtension WinGet package lifecycle.

.DESCRIPTION
    Tests WinGet initialization, installation, inventory,
    upgrade and removal on AutomatedLab virtual machines.

    Uses 7-Zip as the reference package and independently
    validates installed versions through the Windows registry.

.EXAMPLE
    .\Tests\Test-ALEWinGetLifecycle.ps1 `
        -ComputerName 'LAB-SRV-04', 'LAB-WRK-01' `
        -AllowSoftwareChanges

.NOTES
    Requires an active AutomatedLab environment.
    Removes 7-Zip from the target machines after testing.
#>

#Requires -Version 7.3

[CmdletBinding()]
param (
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string[]]$ComputerName,

    [Parameter()]
    [string]$InitialVersion = '26.05',

    [Parameter()]
    [string]$TargetVersion = '26.06',

    [Parameter(Mandatory)]
    [switch]$AllowSoftwareChanges
)

$ErrorActionPreference = 'Stop'

if (-not $AllowSoftwareChanges) {
    throw 'Software changes must be explicitly authorized.'
}

$moduleRoot = Split-Path -Path $PSScriptRoot -Parent

Import-Module (Join-Path $moduleRoot 'AutomatedLabExtension.psd1') -Force

$packageId = '7zip.7zip'
$results = [System.Collections.Generic.List[object]]::new()

function Invoke-TestCase {
    param (
        [string]$Id,
        [string]$Computer,
        [string]$Name,
        [scriptblock]$Test
    )

    try {
        $null = & $Test

        $results.Add([PSCustomObject]@{
            Id       = $Id
            Computer = $Computer
            Test     = $Name
            Result   = 'PASS'
            Details  = ''
        })

        Write-Host "[PASS] [$Computer] $Id - $Name" -ForegroundColor Green
    }
    catch {
        $results.Add([PSCustomObject]@{
            Id       = $Id
            Computer = $Computer
            Test     = $Name
            Result   = 'FAIL'
            Details  = $_.Exception.Message
        })

        Write-Host "[FAIL] [$Computer] $Id - $Name" -ForegroundColor Red
        Write-Host $_.Exception.Message -ForegroundColor Red
    }
}

function Get-TestPackageVersion {
    param (
        [string]$Computer
    )

    Invoke-LabCommand `
        -ComputerName $Computer `
        -ActivityName 'Verify installed 7-Zip version' `
        -ScriptBlock {
            $ErrorActionPreference = 'Stop'

            $paths = @(
                'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
                'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
            )

            $packages = @(
                Get-ItemProperty -Path $paths |
                    Where-Object {
                        $_.DisplayName -like '7-Zip *'
                    }
            )

            [PSCustomObject]@{
                Computer = $env:COMPUTERNAME
                Versions = @($packages.DisplayVersion)
            }
        } -PassThru -ErrorAction Stop
}

function Assert-TestPackageVersion {
    param (
        [string]$Computer,
        [string]$ExpectedVersion
    )

    $state = Get-TestPackageVersion -Computer $Computer

    if (-not $state) {
        throw 'Unable to retrieve package state.'
    }

    $versions = @($state.Versions | Where-Object { $_ })

    if (-not $ExpectedVersion) {
        if ($versions.Count -gt 0) {
            throw "Package is still installed: $($versions -join ', ')"
        }

        return
    }

    $matchingVersions = @(
        $versions | Where-Object {
            $_ -eq $ExpectedVersion -or
            $_ -like "$ExpectedVersion.*"
        }
    )

    if ($versions.Count -ne 1 -or $matchingVersions.Count -ne 1) {
        throw "Expected $ExpectedVersion; found: $($versions -join ', ')"
    }
}

Write-Host ''
Write-Host 'AutomatedLabExtension - WinGet Lifecycle Test' -ForegroundColor Cyan
Write-Host '=============================================' -ForegroundColor Cyan

foreach ($computer in $ComputerName) {

    Write-Host ''
    Write-Host "Testing $computer" -ForegroundColor Cyan

    # WGL-001 - Initialize WinGet.
    Invoke-TestCase -Id 'WGL-001' -Computer $computer -Name 'Initialize WinGet' -Test {

        Initialize-ALEWinGet -ComputerName $computer -ErrorVariable operationErrors

        if ($operationErrors) {
            throw 'WinGet initialization reported errors.'
        }

        $validation = Invoke-LabCommand `
            -ComputerName $computer `
            -ActivityName 'Validate WinGet source' `
            -ScriptBlock {
                $source = Get-AppxPackage -Name Microsoft.Winget.Source

                $null = winget search `
                    --id Microsoft.PowerShell `
                    --exact `
                    --source winget `
                    --accept-source-agreements `
                    --disable-interactivity

                [PSCustomObject]@{
                    SourceRegistered = [bool]$source
                    ExitCode         = $LASTEXITCODE
                }
            } -PassThru -ErrorAction Stop

        if (
            -not $validation -or
            -not $validation.SourceRegistered -or
            $validation.ExitCode -ne 0
        ) {
            throw 'WinGet source validation failed.'
        }
    }

    # WGL-002 - Remove existing package.
    Invoke-TestCase -Id 'WGL-002' -Computer $computer -Name 'Initial cleanup' -Test {

        Uninstall-ALEWinGetPackage `
            -ComputerName $computer `
            -PackageId $packageId

        Assert-TestPackageVersion -Computer $computer
    }

    # WGL-003 - Install initial version.
    Invoke-TestCase -Id 'WGL-003' -Computer $computer -Name 'Install initial version' -Test {

        Install-ALEWinGetPackage `
            -ComputerName $computer `
            -PackageId $packageId `
            -Version $InitialVersion `
            -InstallerType 'wix'

        Assert-TestPackageVersion `
            -Computer $computer `
            -ExpectedVersion $InitialVersion
    }

    # WGL-004 - Verify initial inventory.
    Invoke-TestCase -Id 'WGL-004' -Computer $computer -Name 'Verify initial inventory' -Test {

        $output = @(
            Get-ALEWinGetPackage `
                -ComputerName $computer `
                -PackageId $packageId
        )

        $pattern = [regex]::Escape($packageId) +
            '\s+' + [regex]::Escape($InitialVersion) +
            '(?:\.\d+)*(?:\s|$)'

        if (-not ($output -match $pattern)) {
            throw 'Initial package inventory validation failed.'
        }
    }

    # WGL-005 - Upgrade to target version.
    Invoke-TestCase -Id 'WGL-005' -Computer $computer -Name 'Upgrade package' -Test {

        Assert-TestPackageVersion `
            -Computer $computer `
            -ExpectedVersion $InitialVersion

        Update-ALEWinGetPackage `
            -ComputerName $computer `
            -PackageId $packageId `
            -Version $TargetVersion `
            -InstallerType 'wix'

        Assert-TestPackageVersion `
            -Computer $computer `
            -ExpectedVersion $TargetVersion
    }

    # WGL-006 - Verify upgraded inventory.
    Invoke-TestCase -Id 'WGL-006' -Computer $computer -Name 'Verify upgraded inventory' -Test {

        $output = @(
            Get-ALEWinGetPackage `
                -ComputerName $computer `
                -PackageId $packageId
        )

        $pattern = [regex]::Escape($packageId) +
            '\s+' + [regex]::Escape($TargetVersion) +
            '(?:\.\d+)*(?:\s|$)'

        if (-not ($output -match $pattern)) {
            throw 'Upgraded package inventory validation failed.'
        }
    }

    # WGL-007 - Uninstall package.
    Invoke-TestCase -Id 'WGL-007' -Computer $computer -Name 'Uninstall package' -Test {

        Uninstall-ALEWinGetPackage `
            -ComputerName $computer `
            -PackageId $packageId

        Assert-TestPackageVersion -Computer $computer
    }
}

# Generate the test summary.
$passed = @($results | Where-Object Result -eq 'PASS').Count
$failed = @($results | Where-Object Result -eq 'FAIL').Count

Write-Host ''
Write-Host 'Test Summary' -ForegroundColor Cyan
Write-Host '============' -ForegroundColor Cyan

$results | Format-Table -AutoSize -Wrap

[PSCustomObject]@{
    TotalTests  = $results.Count
    Passed      = $passed
    Failed      = $failed
    SuccessRate = '{0:P0}' -f ($passed / $results.Count)
}

if ($failed -gt 0) {
    throw 'WinGet lifecycle validation failed.'
}

Write-Host 'WinGet lifecycle validation completed successfully.' -ForegroundColor Green
