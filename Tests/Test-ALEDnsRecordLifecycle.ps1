#Requires -Version 7.3

<#
.SYNOPSIS
    Executes lifecycle regression tests for Add-ALEDnsRecord.

.DESCRIPTION
    Tests DNS A and CNAME record creation, independent validation,
    idempotency, custom TTL values, TTL preservation and CNAME
    records with non-existent targets.

    Requires an active AutomatedLab environment and a writable
    primary DNS zone.

    Temporary DNS records use unique names and are removed
    automatically after the test execution.

.PARAMETER ComputerName
    The AutomatedLab DNS server.

.PARAMETER ZoneName
    The writable primary forward lookup zone.

.PARAMETER IPv4Address
    The IPv4 address used for DNS A record creation.

.PARAMETER AllowDnsChanges
    Explicitly permits temporary DNS record creation and removal.

.EXAMPLE
    .\Test-ALEDnsRecordLifecycle.ps1 `
        -ComputerName 'LAB-DC-03' `
        -ZoneName 'resource.michaelwaterman.nl' `
        -IPv4Address '192.168.66.13' `
        -AllowDnsChanges

.NOTES
    Project: AutomatedLabExtension
    Author: Michael Waterman
    License: MIT
#>

[CmdletBinding()]
param (
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string]$ComputerName,

    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string]$ZoneName,

    [Parameter(Mandatory)]
    [ValidateScript({
        $_.AddressFamily -eq
            [System.Net.Sockets.AddressFamily]::InterNetwork
    })]
    [System.Net.IPAddress]$IPv4Address,

    [Parameter(Mandatory)]
    [switch]$AllowDnsChanges
)

$ErrorActionPreference = 'Stop'

if (-not $AllowDnsChanges) {
    throw 'DNS changes must be explicitly permitted.'
}

# Import the required modules.
Import-Module AutomatedLab -ErrorAction Stop

$modulePath = Join-Path `
    (Split-Path -Path $PSScriptRoot -Parent) `
    'AutomatedLabExtension.psd1'

Import-Module $modulePath -Force -ErrorAction Stop

# Validate the active lab.
if (-not (Get-Lab)) {
    throw 'No active AutomatedLab environment was found.'
}

if (-not (Get-LabVM -ComputerName $ComputerName)) {
    throw "Lab machine '$ComputerName' was not found."
}

# Prepare unique DNS test record names.
$ZoneName = $ZoneName.TrimEnd('.')
$address = $IPv4Address.ToString()

$testId = [Guid]::NewGuid().ToString('N').Substring(0, 12)
$prefix = "ale-test-$testId"

$aName = "$prefix-a"
$cnameName = "$prefix-cname"
$aTTLName = "$prefix-a-ttl"
$cnameTTLName = "$prefix-cname-ttl"
$orphanName = "$prefix-orphan"
$missingName = "$prefix-missing"

$aFqdn = "$aName.$ZoneName"
$aTTLFqdn = "$aTTLName.$ZoneName"
$missingFqdn = "$missingName.$ZoneName"

# Define the records owned by this test execution.
$testRecords = @(
    $orphanName
    $cnameTTLName
    $cnameName
    $aTTLName
    $aName
)

$results = [System.Collections.Generic.List[object]]::new()
$cleanupSucceeded = $false

# Execute an individual regression test.
function Invoke-TestCase {
    param (
        [string]$Id,
        [string]$Description,
        [scriptblock]$Test
    )

    $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()

    try {
        $passed = & $Test

        if ($passed -ne $true) {
            throw 'The expected result was not returned.'
        }

        $status = 'PASS'
        $message = ''
    }
    catch {
        $status = 'FAIL'
        $message = $_.Exception.Message
    }
    finally {
        $stopwatch.Stop()
    }

    $results.Add(
        [PSCustomObject]@{
            Id          = $Id
            Description = $Description
            Status      = $status
            DurationMs  = $stopwatch.ElapsedMilliseconds
            Message     = $message
        }
    )

    $color = if ($status -eq 'PASS') {
        'Green'
    }
    else {
        'Red'
    }

    Write-Host "[$status] $Id - $Description" `
        -ForegroundColor $color
}

# Retrieve DNS records independently of AutomatedLabExtension.
function Get-TestDnsRecord {
    param (
        [string]$Name,
        [string]$RecordType
    )

    Invoke-LabCommand `
        -ComputerName $ComputerName `
        -ActivityName "Inspect DNS record $Name" `
        -Variable (Get-Variable -Name ZoneName, Name, RecordType) `
        -ScriptBlock {

            $record = Get-DnsServerResourceRecord `
                -ZoneName $ZoneName `
                -Name $Name `
                -RRType $RecordType `
                -ErrorAction Stop

            foreach ($item in $record) {

                $recordValue = switch ($item.RecordType) {
                    'A' {
                        $item.RecordData.IPv4Address.ToString()
                    }
                    'CNAME' {
                        $item.RecordData.HostNameAlias.TrimEnd('.')
                    }
                }

                [PSCustomObject]@{
                    Name       = $item.HostName
                    RecordType = $item.RecordType.ToString()
                    Value      = $recordValue
                    TTLSeconds = $item.TimeToLive.TotalSeconds
                }
            }

        } -PassThru -ErrorAction Stop
}

# Common parameters for AutomatedLabExtension.
$dnsParameters = @{
    ComputerName = $ComputerName
    ZoneName     = $ZoneName
}

Write-Host "`nAutomatedLabExtension DNS Lifecycle Tests" `
    -ForegroundColor Cyan

Write-Host "DNS server : $ComputerName"
Write-Host "DNS zone   : $ZoneName"
Write-Host "Test ID    : $testId"
Write-Host "IPv4       : $address"

try {
    # Verify that the zone is suitable and test names are unused.
    $preflightNames = @($testRecords) + $missingName

    $preflight = Invoke-LabCommand `
        -ComputerName $ComputerName `
        -ActivityName 'Validate DNS test prerequisites' `
        -Variable (Get-Variable -Name ZoneName, preflightNames) `
        -ScriptBlock {

            $service = Get-Service -Name DNS -ErrorAction Stop

            if ($service.Status -ne 'Running') {
                throw 'DNS Server service is not running.'
            }

            $zone = Get-DnsServerZone `
                -Name $ZoneName `
                -ErrorAction Stop

            if (
                $zone.ZoneType -ne 'Primary' -or
                $zone.IsReadOnly -or
                $zone.IsPaused -or
                $zone.IsShutdown -or
                $zone.IsReverseLookupZone
            ) {
                throw 'The DNS zone is not suitable for testing.'
            }

            foreach ($recordName in $preflightNames) {
                try {
                    $existing = @(
                        Get-DnsServerResourceRecord `
                            -ZoneName $ZoneName `
                            -Name $recordName `
                            -ErrorAction Stop
                    )

                    if ($existing.Count -gt 0) {
                        throw "Test record '$recordName' already exists."
                    }
                }
                catch {
                    if ($_.FullyQualifiedErrorId -notmatch '^WIN32 9714,') {
                        throw
                    }
                }
            }

            $true

        } -PassThru -ErrorAction Stop

    if ($preflight -ne $true) {
        throw 'DNS test prerequisite validation failed.'
    }

    # Cleanup is permitted only after successful preflight.
    $cleanupPermitted = $true

    Invoke-TestCase 'DNSL001' 'Create A record' {

        $result = Add-ALEDnsRecord @dnsParameters `
            -Name $aName `
            -RecordType A `
            -IPv4Address $address

        return (
            $result.Action -eq 'Created' -and
            $result.Validated -eq $true -and
            $result.IPv4Address -eq $address
        )
    }

    Invoke-TestCase 'DNSL002' 'Validate A record independently' {

        $record = @(Get-TestDnsRecord -Name $aName -RecordType A)

        return (
            $record.Count -eq 1 -and
            $record[0].Value -eq $address
        )
    }

    Invoke-TestCase 'DNSL003' 'Repeat A record creation' {

        $result = Add-ALEDnsRecord @dnsParameters `
            -Name $aName `
            -RecordType A `
            -IPv4Address $address

        return (
            $result.Action -eq 'Unchanged' -and
            $result.Validated -eq $true
        )
    }

    Invoke-TestCase 'DNSL004' 'Create CNAME record' {

        $result = Add-ALEDnsRecord @dnsParameters `
            -Name $cnameName `
            -RecordType CNAME `
            -TargetFQDN $aFqdn

        return (
            $result.Action -eq 'Created' -and
            $result.Validated -eq $true -and
            $result.TargetFQDN -eq $aFqdn
        )
    }

    Invoke-TestCase 'DNSL005' 'Validate CNAME independently' {

        $record = @(
            Get-TestDnsRecord -Name $cnameName -RecordType CNAME
        )

        return (
            $record.Count -eq 1 -and
            $record[0].Value -eq $aFqdn
        )
    }

    Invoke-TestCase 'DNSL006' 'Repeat CNAME record creation' {

        $result = Add-ALEDnsRecord @dnsParameters `
            -Name $cnameName `
            -RecordType CNAME `
            -TargetFQDN $aFqdn

        return (
            $result.Action -eq 'Unchanged' -and
            $result.Validated -eq $true
        )
    }

    Invoke-TestCase 'DNSL007' 'Create A record with custom TTL' {

        $result = Add-ALEDnsRecord @dnsParameters `
            -Name $aTTLName `
            -RecordType A `
            -IPv4Address $address `
            -TimeToLive ([TimeSpan]::FromMinutes(5))

        $record = @(
            Get-TestDnsRecord -Name $aTTLName -RecordType A
        )

        return (
            $result.Action -eq 'Created' -and
            $result.Validated -eq $true -and
            $result.TimeToLive.TotalSeconds -eq 300 -and
            $record.Count -eq 1 -and
            $record[0].TTLSeconds -eq 300
        )
    }

    Invoke-TestCase 'DNSL008' 'Create CNAME with custom TTL' {

        $result = Add-ALEDnsRecord @dnsParameters `
            -Name $cnameTTLName `
            -RecordType CNAME `
            -TargetFQDN $aTTLFqdn `
            -TimeToLive ([TimeSpan]::FromMinutes(15))

        $record = @(
            Get-TestDnsRecord `
                -Name $cnameTTLName `
                -RecordType CNAME
        )

        return (
            $result.Action -eq 'Created' -and
            $result.Validated -eq $true -and
            $result.TimeToLive.TotalSeconds -eq 900 -and
            $record.Count -eq 1 -and
            $record[0].TTLSeconds -eq 900
        )
    }

    Invoke-TestCase 'DNSL009' 'Preserve existing A record TTL' {

        $result = Add-ALEDnsRecord @dnsParameters `
            -Name $aTTLName `
            -RecordType A `
            -IPv4Address $address `
            -TimeToLive ([TimeSpan]::FromMinutes(30))

        $record = @(
            Get-TestDnsRecord -Name $aTTLName -RecordType A
        )

        return (
            $result.Action -eq 'Unchanged' -and
            $result.Validated -eq $true -and
            $result.TimeToLive.TotalSeconds -eq 300 -and
            $record.Count -eq 1 -and
            $record[0].TTLSeconds -eq 300
        )
    }

    Invoke-TestCase 'DNSL010' 'Preserve existing CNAME TTL' {

        $result = Add-ALEDnsRecord @dnsParameters `
            -Name $cnameTTLName `
            -RecordType CNAME `
            -TargetFQDN $aTTLFqdn `
            -TimeToLive ([TimeSpan]::FromMinutes(40))

        $record = @(
            Get-TestDnsRecord `
                -Name $cnameTTLName `
                -RecordType CNAME
        )

        return (
            $result.Action -eq 'Unchanged' -and
            $result.Validated -eq $true -and
            $result.TimeToLive.TotalSeconds -eq 900 -and
            $record.Count -eq 1 -and
            $record[0].TTLSeconds -eq 900
        )
    }

    Invoke-TestCase 'DNSL011' 'Create CNAME with missing target' {

        $result = Add-ALEDnsRecord @dnsParameters `
            -Name $orphanName `
            -RecordType CNAME `
            -TargetFQDN $missingFqdn

        $record = @(
            Get-TestDnsRecord -Name $orphanName -RecordType CNAME
        )

        return (
            $result.Action -eq 'Created' -and
            $result.Validated -eq $true -and
            $record.Count -eq 1 -and
            $record[0].Value -eq $missingFqdn
        )
    }

    Invoke-TestCase 'DNSL012' 'Validate missing target independently' {

        $result = Invoke-LabCommand `
            -ComputerName $ComputerName `
            -ActivityName 'Validate non-existent CNAME target' `
            -Variable (Get-Variable -Name missingFqdn) `
            -ScriptBlock {

                try {
                    Resolve-DnsName `
                        -Name "$missingFqdn." `
                        -Server '127.0.0.1' `
                        -Type A `
                        -DnsOnly `
                        -NoHostsFile `
                        -ErrorAction Stop | Out-Null

                    $false
                }
                catch {
                    if (
                        $_.FullyQualifiedErrorId -match
                            '^DNS_ERROR_RCODE_NAME_ERROR,'
                    ) {
                        $true
                    }
                    else {
                        throw
                    }
                }

            } -PassThru -ErrorAction Stop

        return ($result -eq $true)
    }
}
finally {
    if (Get-Variable -Name cleanupPermitted -ErrorAction SilentlyContinue) {

        Write-Host "`nRemoving temporary DNS records..." `
            -ForegroundColor Cyan

        try {
            $cleanupResult = Invoke-LabCommand `
                -ComputerName $ComputerName `
                -ActivityName 'Remove DNS lifecycle test records' `
                -Variable (Get-Variable -Name ZoneName, testRecords) `
                -ScriptBlock {

                    $ErrorActionPreference = 'Stop'
                    $cleanupErrors = @()

                    foreach ($recordName in $testRecords) {
                        try {
                            $records = @(
                                Get-DnsServerResourceRecord `
                                    -ZoneName $ZoneName `
                                    -Name $recordName `
                                    -ErrorAction Stop
                            )

                            foreach ($record in $records) {
                                Remove-DnsServerResourceRecord `
                                    -ZoneName $ZoneName `
                                    -InputObject $record `
                                    -Force `
                                    -ErrorAction Stop
                            }
                        }
                        catch {
                            if (
                                $_.FullyQualifiedErrorId -notmatch
                                    '^WIN32 9714,'
                            ) {
                                $cleanupErrors +=
                                    "$recordName : $($_.Exception.Message)"
                            }
                        }
                    }

                    # Independently verify record removal.
                    foreach ($recordName in $testRecords) {
                        try {
                            $remaining = @(
                                Get-DnsServerResourceRecord `
                                    -ZoneName $ZoneName `
                                    -Name $recordName `
                                    -ErrorAction Stop
                            )

                            if ($remaining.Count -gt 0) {
                                $cleanupErrors +=
                                    "Record '$recordName' still exists."
                            }
                        }
                        catch {
                            if (
                                $_.FullyQualifiedErrorId -notmatch
                                    '^WIN32 9714,'
                            ) {
                                $cleanupErrors +=
                                    "$recordName : $($_.Exception.Message)"
                            }
                        }
                    }

                    if ($cleanupErrors.Count -gt 0) {
                        throw ($cleanupErrors -join '; ')
                    }

                    $true

                } -PassThru -ErrorAction Stop

            $cleanupSucceeded = ($cleanupResult -eq $true)
        }
        catch {
            Write-Warning "DNS cleanup failed: $($_.Exception.Message)"
        }
    }
}

# Display individual test results.
Write-Host "`nDNS Lifecycle Test Results" -ForegroundColor Cyan

$results |
    Format-Table Id, Description, Status, DurationMs, Message `
        -AutoSize -Wrap

# Calculate the test summary.
$passedCount = @(
    $results | Where-Object Status -eq 'PASS'
).Count

$failedCount = @(
    $results | Where-Object Status -eq 'FAIL'
).Count

[PSCustomObject]@{
    ComputerName     = $ComputerName
    ZoneName         = $ZoneName
    TotalTests       = $results.Count
    Passed           = $passedCount
    Failed           = $failedCount
    CleanupSucceeded = $cleanupSucceeded
} | Format-List

if (
    $results.Count -ne 12 -or
    $failedCount -gt 0 -or
    -not $cleanupSucceeded
) {
    throw 'DNS lifecycle regression tests failed.'
}

Write-Host 'All DNS lifecycle regression tests passed.' `
    -ForegroundColor Green