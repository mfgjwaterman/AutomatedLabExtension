<#
.SYNOPSIS
    Validates the AutomatedLabExtension PowerShell module.

.DESCRIPTION
    Performs module validation, export verification and static
    code analysis without modifying lab machines.

.EXAMPLE
    .\Tests\Test-ALEModule.ps1

.NOTES
    Requires PSScriptAnalyzer for static code analysis.
#>

#Requires -Version 7.3

[CmdletBinding()]
param ()

$ErrorActionPreference = 'Stop'

$moduleRoot = Split-Path -Path $PSScriptRoot -Parent
$manifestPath = Join-Path $moduleRoot 'AutomatedLabExtension.psd1'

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

Write-Host ''
Write-Host 'AutomatedLabExtension - Module Validation' -ForegroundColor Cyan
Write-Host '=========================================' -ForegroundColor Cyan
Write-Host ''

# MOD-001 - Verify manifest presence.
Invoke-TestCase -Id 'MOD-001' -Name 'Module manifest exists' -Test {
    if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) {
        throw 'Module manifest was not found.'
    }
}

# MOD-002 - Validate the module manifest.
Invoke-TestCase -Id 'MOD-002' -Name 'Module manifest is valid' -Test {
    Test-ModuleManifest -Path $manifestPath -ErrorAction Stop
}

# MOD-003 - Import the module.
Invoke-TestCase -Id 'MOD-003' -Name 'Module imports successfully' -Test {
    Import-Module $manifestPath -Force -ErrorAction Stop

    if (-not (Get-Module -Name AutomatedLabExtension)) {
        throw 'Module was not loaded.'
    }
}

# MOD-004 - Verify public function exports.
Invoke-TestCase -Id 'MOD-004' -Name 'Public functions are exported' -Test {

    $expectedFunctions = @(
        Get-ChildItem `
            -Path (Join-Path $moduleRoot 'Public') `
            -Filter '*.ps1' `
            -Recurse `
            -File |
            Select-Object -ExpandProperty BaseName
    )

    if ($expectedFunctions.Count -eq 0) {
        throw 'No public function files were found.'
    }

    $exportedFunctions = @(
        Get-Command `
            -Module AutomatedLabExtension `
            -CommandType Function |
            Select-Object -ExpandProperty Name
    )

    $differences = @(
        Compare-Object `
            -ReferenceObject $expectedFunctions `
            -DifferenceObject $exportedFunctions
    )

    if ($differences.Count -gt 0) {
        throw "Unexpected function exports: $($differences.InputObject -join ', ')"
    }
}

# MOD-005 - Verify private function isolation.
Invoke-TestCase -Id 'MOD-005' -Name 'Private functions are not exported' -Test {

    $privateFunctions = @(
        Get-ChildItem `
            -Path (Join-Path $moduleRoot 'Private') `
            -Filter '*.ps1' `
            -Recurse `
            -File |
            Select-Object -ExpandProperty BaseName
    )

    $exportedFunctions = @(
        Get-Command `
            -Module AutomatedLabExtension `
            -CommandType Function |
            Select-Object -ExpandProperty Name
    )

    foreach ($functionName in $privateFunctions) {
        if ($functionName -in $exportedFunctions) {
            throw "Private function is exported: $functionName"
        }
    }
}

# MOD-006 - Verify PSScriptAnalyzer availability.
Invoke-TestCase -Id 'MOD-006' -Name 'PSScriptAnalyzer is available' -Test {

    if (-not (Get-Module -ListAvailable -Name PSScriptAnalyzer)) {
        throw 'PSScriptAnalyzer is not installed.'
    }

    Import-Module PSScriptAnalyzer -ErrorAction Stop
}

# MOD-007 - Perform static code analysis.
Invoke-TestCase -Id 'MOD-007' -Name 'Static code analysis' -Test {

    $analysisPaths = @(
        $manifestPath
        (Join-Path $moduleRoot 'AutomatedLabExtension.psm1')
        (Join-Path $moduleRoot 'Public')
        (Join-Path $moduleRoot 'Private')
    )

    $findings = @(
        foreach ($path in $analysisPaths) {
            Invoke-ScriptAnalyzer `
                -Path $path `
                -Recurse `
                -Severity Error, Warning, Information
        }
    )

    if ($findings.Count -gt 0) {

        $findings |
            Format-Table Severity, RuleName, ScriptName, Line -AutoSize |
            Out-Host

        throw "Static code analysis reported $($findings.Count) finding(s)."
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
    throw 'Module validation failed.'
}

Write-Host 'Module validation completed successfully.' -ForegroundColor Green
