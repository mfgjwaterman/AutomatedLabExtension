<#
.SYNOPSIS
    Validates AutomatedLabExtension error handling.

.DESCRIPTION
    Verifies non-terminating operational errors, deployment
    continuity, per-machine error isolation and preservation
    of successful pipeline output.

.EXAMPLE
    .\Tests\Test-ALEWinGetErrorHandling.ps1 `
        -ComputerName 'LAB-SRV-04', 'LAB-WRK-01'

.NOTES
    Requires two distinct machines in an active AutomatedLab
    environment with initialized WinGet sources.

    Expected errors are intentionally generated during testing.
#>

#Requires -Version 7.3

[CmdletBinding()]
param (
    [Parameter(Mandatory)]
    [ValidateCount(2, 2)]
    [ValidateNotNullOrEmpty()]
    [string[]]$ComputerName
)

$ErrorActionPreference = 'Stop'

if ($ComputerName[0] -eq $ComputerName[1]) {
    throw 'Two distinct lab machines are required.'
}

$moduleRoot = Split-Path -Path $PSScriptRoot -Parent

Import-Module (Join-Path $moduleRoot 'AutomatedLabExtension.psd1') -Force

$results = [System.Collections.Generic.List[object]]::new()

function Invoke-TestCase {
    param (
        [string]$Id,
        [string]$Name,
        [scriptblock]$Test
    )

    try {
        $null = & $Test

        $results.Add([PSCustomObject]@{
            Id      = $Id
            Test    = $Name
            Result  = 'PASS'
            Details = ''
        })

        Write-Host "[PASS] $Id - $Name" -ForegroundColor Green
    }
    catch {
        $results.Add([PSCustomObject]@{
            Id      = $Id
            Test    = $Name
            Result  = 'FAIL'
            Details = $_.Exception.Message
        })

        Write-Host "[FAIL] $Id - $Name" -ForegroundColor Red
        Write-Host $_.Exception.Message -ForegroundColor Red
    }
}

# Verify that both target machines exist.
$labMachines = @(Get-LabVM | Select-Object -ExpandProperty Name)

foreach ($computer in $ComputerName) {
    if ($computer -notin $labMachines) {
        throw "Lab machine not found: $computer"
    }
}

Write-Host ''
Write-Host 'AutomatedLabExtension - Error Handling Test' -ForegroundColor Cyan
Write-Host '===========================================' -ForegroundColor Cyan
Write-Host 'Expected errors will be generated during testing.' -ForegroundColor Yellow
Write-Host ''

# Execute a controlled package installation failure.
$invalidPackageId = 'AutomatedLabExtension.NonExistingPackage.' +
    [guid]::NewGuid().ToString('N')

$operationErrors = @()
$executionContinued = $false
$terminatingError = $null

try {
    Install-ALEWinGetPackage `
        -ComputerName $ComputerName[0] `
        -PackageId $invalidPackageId `
        -ErrorVariable operationErrors |
        Out-Null

    $executionContinued = $true
}
catch {
    $terminatingError = $_
}

# WGE-001 - Verify that the operation reported an error.
Invoke-TestCase -Id 'WGE-001' -Name 'Non-existing package reports an error' -Test {

    if (-not $operationErrors) {
        throw 'The expected operational error was not reported.'
    }

    $expectedErrors = @(
        $operationErrors | Where-Object {
            $_.ToString() -match '-1978335212'
        }
    )

    if ($expectedErrors.Count -eq 0) {
        throw 'The expected WinGet package-not-found exit code was not reported.'
    }
}

# WGE-002 - Verify deployment continuity.
Invoke-TestCase -Id 'WGE-002' -Name 'Execution continues with ErrorActionPreference Stop' -Test {

    if ($terminatingError) {
        throw "Unexpected terminating error: $terminatingError"
    }

    if (-not $executionContinued) {
        throw 'Execution did not continue after the operational error.'
    }
}

# Execute a controlled per-machine failure.
$wrapperOutput = @()
$wrapperTerminatingError = $null
$wrapperExecutionContinued = $false

try {
    $wrapperOutput = @(
        & (Get-Module AutomatedLabExtension) {

            param ([string[]]$TargetMachines)

            $ErrorActionPreference = 'Stop'

            $failureComputer = $TargetMachines[0]

            Invoke-ALELabCommand `
                -ComputerName $TargetMachines `
                -ActivityName 'Validate per-machine error isolation' `
                -Variable (Get-Variable -Name failureComputer) `
                -ScriptBlock {

                    $ErrorActionPreference = 'Stop'

                    if ($env:COMPUTERNAME -eq $failureComputer) {
                        throw 'ALE simulated machine failure.'
                    }

                    [PSCustomObject]@{
                        Computer = $env:COMPUTERNAME
                        Status   = 'Success'
                        Marker   = 'ALE-Pipeline-Validation'
                    }
                }
        } $ComputerName 2>&1
    )

    $wrapperExecutionContinued = $true
}
catch {
    $wrapperTerminatingError = $_
}

# WGE-003 - Verify per-machine error isolation.
Invoke-TestCase -Id 'WGE-003' -Name 'Per-machine error isolation' -Test {

    if ($wrapperTerminatingError) {
        throw "Unexpected terminating error: $wrapperTerminatingError"
    }

    if (-not $wrapperExecutionContinued) {
        throw 'Execution stopped after the simulated machine failure.'
    }

    $failureRecords = @(
        $wrapperOutput | Where-Object {
            $_ -is [System.Management.Automation.ErrorRecord] -and
            $_.ToString() -match 'ALE simulated machine failure' -and
            $_.ToString() -match [regex]::Escape($ComputerName[0])
        }
    )

    if ($failureRecords.Count -eq 0) {
        throw 'The expected machine-specific error was not captured.'
    }
}

# WGE-004 - Verify successful pipeline output.
Invoke-TestCase -Id 'WGE-004' -Name 'Successful pipeline output is preserved' -Test {

    $successfulOutput = @(
        $wrapperOutput | Where-Object {
            $_.Computer -eq $ComputerName[1] -and
            $_.Status -eq 'Success' -and
            $_.Marker -eq 'ALE-Pipeline-Validation'
        }
    )

    if ($successfulOutput.Count -ne 1) {
        throw 'Expected pipeline output from the successful machine was not preserved.'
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
    throw 'Error handling validation failed.'
}

Write-Host 'Error handling validation completed successfully.' -ForegroundColor Green
