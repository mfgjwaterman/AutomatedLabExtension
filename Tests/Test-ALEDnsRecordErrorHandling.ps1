#Requires -Version 7.3

<#
.SYNOPSIS
    Executes error-handling regression tests for Add-ALEDnsRecord.

.DESCRIPTION
    Tests DNS record conflicts, invalid parameters, unsupported
    DNS zones, missing DNS services and deployment continuity.

    Requires an active AutomatedLab environment with a writable
    primary DNS zone, a corresponding stub zone on another DNS
    server and a machine without the DNS Server service.

    Temporary DNS records use unique names and are removed
    automatically after the test execution.

.PARAMETER ComputerName
    The AutomatedLab server hosting the writable primary DNS zone.

.PARAMETER StubZoneComputerName
    The AutomatedLab DNS server hosting the corresponding stub zone.

.PARAMETER NonDnsComputerName
    An AutomatedLab machine without the DNS Server service.

.PARAMETER ZoneName
    The writable primary forward lookup zone.

.PARAMETER IPv4Address
    The IPv4 address used for DNS A record creation.

.PARAMETER ConflictingIPv4Address
    An alternative IPv4 address used for conflict testing.

.PARAMETER AllowDnsChanges
    Explicitly permits temporary DNS record creation and removal.

.EXAMPLE
    .\Test-ALEDnsRecordErrorHandling.ps1 `
        -ComputerName 'LAB-DC-03' `
        -StubZoneComputerName 'LAB-DC-01' `
        -NonDnsComputerName 'LAB-SRV-04' `
        -ZoneName 'resource.michaelwaterman.nl' `
        -IPv4Address '192.168.66.13' `
        -ConflictingIPv4Address '192.168.66.99' `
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
    [string]$StubZoneComputerName,

    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string]$NonDnsComputerName,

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
    [ValidateScript({
        $_.AddressFamily -eq
            [System.Net.Sockets.AddressFamily]::InterNetwork
    })]
    [System.Net.IPAddress]$ConflictingIPv4Address,

    [Parameter(Mandatory)]
    [switch]$AllowDnsChanges
)

$ErrorActionPreference = 'Stop'

if (-not $AllowDnsChanges) {
    throw 'DNS changes must be explicitly permitted.'
}

if ($IPv4Address.Equals($ConflictingIPv4Address)) {
    throw 'The conflicting IPv4 address must be different.'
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

foreach ($machine in @(
    $ComputerName
    $StubZoneComputerName
    $NonDnsComputerName
)) {
    if (-not (Get-LabVM -ComputerName $machine)) {
        throw "Lab machine '$machine' was not found."
    }
}

# Prepare unique DNS test record names.
$ZoneName = $ZoneName.TrimEnd('.')
$address = $IPv4Address.ToString()
$conflictingAddress = $ConflictingIPv4Address.ToString()

$testId = [Guid]::NewGuid().ToString('N').Substring(0, 12)
$prefix = "ale-test-$testId"

$aName = "$prefix-a"
$cnameName = "$prefix-cname"
$multipleName = "$prefix-multiple"
$selfName = "$prefix-self"
$invalidName = "$prefix-invalid"

$aFqdn = "$aName.$ZoneName"
$selfFqdn = "$selfName.$ZoneName"
$alternativeFqdn = "$multipleName.$ZoneName"
$missingZone = "$prefix.invalid"

$testRecords = @(
    $cnameName
    $aName
    $multipleName
    $selfName
    $invalidName
)

$results = [System.Collections.Generic.List[object]]::new()

$cleanupPermitted = $false
$cleanupSucceeded = $false

$dnsParameters = @{
    ComputerName = $ComputerName
    ZoneName     = $ZoneName
}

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

# Verify that a command returns the expected error.
function Test-ExpectedError {
    param (
        [scriptblock]$Command,
        [string]$ExpectedMessage
    )

    $output = @()

    try {
        $output = @(& $Command 2>&1)
    }
    catch {
        $output += $_
    }

    $errors = @(
        $output | Where-Object {
            $_ -is [System.Management.Automation.ErrorRecord]
        }
    )

    $successfulResults = @(
        $output | Where-Object {
            $_ -isnot [System.Management.Automation.ErrorRecord] -and
            $_.Validated -eq $true
        }
    )

    if ($successfulResults.Count -gt 0) {
        throw 'An unexpected successful result was returned.'
    }

    if ($errors.Count -ne 1) {
        throw "Expected one error, received $($errors.Count)."
    }

    $actualMessage = $errors[0].Exception.Message

    if ($actualMessage -notmatch $ExpectedMessage) {
        throw "Unexpected error: $actualMessage"
    }

    return $true
}

# Retrieve DNS records independently of AutomatedLabExtension.
function Get-TestDnsRecords {

    Invoke-LabCommand `
        -ComputerName $ComputerName `
        -ActivityName 'Inspect DNS error-handling test records' `
        -Variable (Get-Variable -Name ZoneName, testRecords) `
        -ScriptBlock {

            $ErrorActionPreference = 'Stop'

            foreach ($recordName in $testRecords) {

                try {
                    $records = @(
                        Get-DnsServerResourceRecord `
                            -ZoneName $ZoneName `
                            -Name $recordName `
                            -ErrorAction Stop
                    )
                }
                catch {
                    if (
                        $_.FullyQualifiedErrorId -match
                            '^WIN32 9714,'
                    ) {
                        continue
                    }

                    throw
                }

                foreach ($record in $records) {

                    $recordValue = switch ($record.RecordType) {
                        'A' {
                            $record.RecordData.IPv4Address.ToString()
                        }
                        'CNAME' {
                            $record.RecordData.HostNameAlias.TrimEnd('.')
                        }
                    }

                    [PSCustomObject]@{
                        Name       = $record.HostName
                        RecordType = $record.RecordType.ToString()
                        Value      = $recordValue
                        TTLSeconds = $record.TimeToLive.TotalSeconds
                    }
                }
            }

        } -PassThru -ErrorAction Stop
}

Write-Host "`nAutomatedLabExtension DNS Error-Handling Tests" `
    -ForegroundColor Cyan

Write-Host "Primary DNS server : $ComputerName"
Write-Host "Stub DNS server    : $StubZoneComputerName"
Write-Host "Non-DNS machine    : $NonDnsComputerName"
Write-Host "DNS zone           : $ZoneName"
Write-Host "Test ID            : $testId"
Write-Host "IPv4 address       : $address"
Write-Host "Conflicting IPv4   : $conflictingAddress"

try {
    # Validate the primary DNS zone and test record names.
    $primaryPreflight = Invoke-LabCommand `
        -ComputerName $ComputerName `
        -ActivityName 'Validate primary DNS test prerequisites' `
        -Variable (Get-Variable -Name ZoneName, testRecords, missingZone) `
        -ScriptBlock {

            $ErrorActionPreference = 'Stop'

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
                throw 'The primary DNS zone is not suitable for testing.'
            }

            $zones = @(Get-DnsServerZone -ErrorAction Stop)

            if ($zones.ZoneName -contains $missingZone) {
                throw "Test zone '$missingZone' already exists."
            }

            foreach ($recordName in $testRecords) {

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
                    if (
                        $_.FullyQualifiedErrorId -notmatch
                            '^WIN32 9714,'
                    ) {
                        throw
                    }
                }
            }

            $true

        } -PassThru -ErrorAction Stop

    if ($primaryPreflight -ne $true) {
        throw 'Primary DNS prerequisite validation failed.'
    }

    # Validate the stub zone.
    $stubPreflight = Invoke-LabCommand `
        -ComputerName $StubZoneComputerName `
        -ActivityName 'Validate stub zone prerequisites' `
        -Variable (Get-Variable -Name ZoneName) `
        -ScriptBlock {

            $service = Get-Service -Name DNS -ErrorAction Stop

            if ($service.Status -ne 'Running') {
                throw 'DNS Server service is not running.'
            }

            $zone = Get-DnsServerZone `
                -Name $ZoneName `
                -ErrorAction Stop

            $zone.ZoneType -eq 'Stub'

        } -PassThru -ErrorAction Stop

    if ($stubPreflight -ne $true) {
        throw 'The specified DNS zone is not a stub zone.'
    }

    # Validate the machine without DNS Server.
    $nonDnsPreflight = Invoke-LabCommand `
        -ComputerName $NonDnsComputerName `
        -ActivityName 'Validate non-DNS machine prerequisites' `
        -ScriptBlock {

            $service = Get-Service `
                -Name DNS `
                -ErrorAction SilentlyContinue

            -not $service

        } -PassThru -ErrorAction Stop

    if ($nonDnsPreflight -ne $true) {
        throw 'The specified non-DNS machine has a DNS Server service.'
    }

    # Permit cleanup only after successful preflight.
    $cleanupPermitted = $true

    # Create test fixtures independently of AutomatedLabExtension.
    $setup = Invoke-LabCommand `
        -ComputerName $ComputerName `
        -ActivityName 'Create DNS error-handling test fixtures' `
        -Variable (
            Get-Variable -Name ZoneName, aName, cnameName,
                multipleName, address, conflictingAddress, aFqdn
        ) `
        -ScriptBlock {

            $ErrorActionPreference = 'Stop'

            Add-DnsServerResourceRecordA `
                -ZoneName $ZoneName `
                -Name $aName `
                -IPv4Address $address `
                -TimeToLive ([TimeSpan]::FromMinutes(10)) `
                -ErrorAction Stop

            Add-DnsServerResourceRecordCName `
                -ZoneName $ZoneName `
                -Name $cnameName `
                -HostNameAlias "$aFqdn." `
                -TimeToLive ([TimeSpan]::FromMinutes(20)) `
                -ErrorAction Stop

            foreach ($ip in @($address, $conflictingAddress)) {

                Add-DnsServerResourceRecordA `
                    -ZoneName $ZoneName `
                    -Name $multipleName `
                    -IPv4Address $ip `
                    -TimeToLive ([TimeSpan]::FromMinutes(10)) `
                    -ErrorAction Stop
            }

            $true

        } -PassThru -ErrorAction Stop

    if ($setup -ne $true) {
        throw 'DNS test fixture creation failed.'
    }

    # Capture the original DNS record state.
    $baseline = @(Get-TestDnsRecords)

    if ($baseline.Count -ne 4) {
        throw 'The expected DNS test fixtures were not found.'
    }

    # Test 1: Conflicting IPv4 address.
    Invoke-TestCase 'DNSE001' 'Conflicting IPv4 address' {

        Test-ExpectedError -Command {

            Add-ALEDnsRecord @dnsParameters `
                -Name $aName `
                -RecordType A `
                -IPv4Address $conflictingAddress

        } -ExpectedMessage 'DNS record conflict:'
    }

    # Test 2: Conflicting CNAME target.
    Invoke-TestCase 'DNSE002' 'Conflicting CNAME target' {

        Test-ExpectedError -Command {

            Add-ALEDnsRecord @dnsParameters `
                -Name $cnameName `
                -RecordType CNAME `
                -TargetFQDN $alternativeFqdn

        } -ExpectedMessage 'DNS record conflict:'
    }

    # Test 3: Multiple existing A records.
    Invoke-TestCase 'DNSE003' 'Multiple existing A records' {

        Test-ExpectedError -Command {

            Add-ALEDnsRecord @dnsParameters `
                -Name $multipleName `
                -RecordType A `
                -IPv4Address $address

        } -ExpectedMessage 'Multiple A records exist'
    }

    # Test 4: A record conflicting with an existing CNAME.
    Invoke-TestCase 'DNSE004' 'A record conflicting with CNAME' {

        Test-ExpectedError -Command {

            Add-ALEDnsRecord @dnsParameters `
                -Name $cnameName `
                -RecordType A `
                -IPv4Address $address

        } -ExpectedMessage 'A conflicting CNAME record exists'
    }

    # Test 5: CNAME conflicting with an existing A record.
    Invoke-TestCase 'DNSE005' 'CNAME conflicting with A record' {

        Test-ExpectedError -Command {

            Add-ALEDnsRecord @dnsParameters `
                -Name $aName `
                -RecordType CNAME `
                -TargetFQDN $alternativeFqdn

        } -ExpectedMessage 'Conflicting DNS records exist'
    }

    # Test 6: Self-referencing CNAME.
    Invoke-TestCase 'DNSE006' 'Self-referencing CNAME' {

        Test-ExpectedError -Command {

            Add-ALEDnsRecord @dnsParameters `
                -Name $selfName `
                -RecordType CNAME `
                -TargetFQDN $selfFqdn

        } -ExpectedMessage 'A CNAME record cannot reference itself'
    }

    # Test 7: Non-existent DNS zone.
    Invoke-TestCase 'DNSE007' 'Non-existent DNS zone' {

        Test-ExpectedError -Command {

            Add-ALEDnsRecord `
                -ComputerName $ComputerName `
                -ZoneName $missingZone `
                -Name $invalidName `
                -RecordType A `
                -IPv4Address $address

        } -ExpectedMessage 'zone.*was not found'
    }

    # Test 8: Stub zone rejection.
    Invoke-TestCase 'DNSE008' 'Stub zone rejection' {

        Test-ExpectedError -Command {

            Add-ALEDnsRecord `
                -ComputerName $StubZoneComputerName `
                -ZoneName $ZoneName `
                -Name $invalidName `
                -RecordType A `
                -IPv4Address $address

        } -ExpectedMessage 'is not a primary zone'
    }

    # Test 9: Missing DNS Server service.
    Invoke-TestCase 'DNSE009' 'Missing DNS Server service' {

        Test-ExpectedError -Command {

            Add-ALEDnsRecord `
                -ComputerName $NonDnsComputerName `
                -ZoneName $ZoneName `
                -Name $invalidName `
                -RecordType A `
                -IPv4Address $address

        } -ExpectedMessage 'DNS Server service is not installed'
    }

    # Test 10: Unsupported record type.
    Invoke-TestCase 'DNSE010' 'Unsupported record type' {

        Test-ExpectedError -Command {

            Add-ALEDnsRecord @dnsParameters `
                -Name $invalidName `
                -RecordType MX `
                -IPv4Address $address

        } -ExpectedMessage "parameter 'RecordType'"
    }

    # Test 11: Invalid IPv4 address family.
    Invoke-TestCase 'DNSE011' 'Invalid IPv4 address family' {

        Test-ExpectedError -Command {

            Add-ALEDnsRecord @dnsParameters `
                -Name $invalidName `
                -RecordType A `
                -IPv4Address '2001:db8::1'

        } -ExpectedMessage "parameter 'IPv4Address'"
    }

    # Test 12: Invalid CNAME target.
    Invoke-TestCase 'DNSE012' 'Invalid CNAME target' {

        Test-ExpectedError -Command {

            Add-ALEDnsRecord @dnsParameters `
                -Name $invalidName `
                -RecordType CNAME `
                -TargetFQDN 'invalid-target'

        } -ExpectedMessage 'Invalid CNAME target'
    }

    # Test 13: Conflicting parameters.
    Invoke-TestCase 'DNSE013' 'Conflicting parameters' {

        Test-ExpectedError -Command {

            Add-ALEDnsRecord @dnsParameters `
                -Name $invalidName `
                -RecordType A `
                -TargetFQDN $aFqdn

        } -ExpectedMessage 'supplied parameters do not match record type'
    }

    # Test 14: Negative TTL.
    Invoke-TestCase 'DNSE014' 'Negative TTL' {

        Test-ExpectedError -Command {

            Add-ALEDnsRecord @dnsParameters `
                -Name $invalidName `
                -RecordType A `
                -IPv4Address $address `
                -TimeToLive ([TimeSpan]::FromSeconds(-60))

        } -ExpectedMessage "parameter 'TimeToLive'"
    }

    # Test 15: Deployment continuity.
    Invoke-TestCase 'DNSE015' 'Deployment continuity' {

        $output = @(
            & {
                $ErrorActionPreference = 'Stop'

                Add-ALEDnsRecord @dnsParameters `
                    -Name $aName `
                    -RecordType A `
                    -IPv4Address $address

                Add-ALEDnsRecord @dnsParameters `
                    -Name $aName `
                    -RecordType A `
                    -IPv4Address $conflictingAddress

                Add-ALEDnsRecord @dnsParameters `
                    -Name $selfName `
                    -RecordType CNAME `
                    -TargetFQDN $selfFqdn

                Add-ALEDnsRecord @dnsParameters `
                    -Name $cnameName `
                    -RecordType CNAME `
                    -TargetFQDN $aFqdn

                'DEPLOYMENT_CONTINUED'

            } 2>&1
        )

        $errors = @(
            $output | Where-Object {
                $_ -is [System.Management.Automation.ErrorRecord]
            }
        )

        $successfulResults = @(
            $output | Where-Object {
                $_ -isnot [System.Management.Automation.ErrorRecord] -and
                $_.Action -eq 'Unchanged' -and
                $_.Validated -eq $true
            }
        )

        $errorMessages = @(
            $errors | ForEach-Object {
                $_.Exception.Message
            }
        )

        return (
            $errors.Count -eq 2 -and
            $successfulResults.Count -eq 2 -and
            $successfulResults[0].Name -eq $aName -and
            $successfulResults[1].Name -eq $cnameName -and
            ($errorMessages -match 'DNS record conflict:').Count -eq 1 -and
            ($errorMessages -match 'cannot reference itself').Count -eq 1 -and
            $output[-1] -eq 'DEPLOYMENT_CONTINUED'
        )
    }

    # Test 16: Verify the original DNS record state.
    Invoke-TestCase 'DNSE016' 'Existing record integrity' {

        $current = @(Get-TestDnsRecords)

        if ($current.Count -ne $baseline.Count) {
            throw 'The DNS record count has changed.'
        }

        $differences = @(
            Compare-Object `
                -ReferenceObject $baseline `
                -DifferenceObject $current `
                -Property Name, RecordType, Value, TTLSeconds
        )

        if ($differences.Count -gt 0) {
            throw 'The original DNS record state has changed.'
        }

        return $true
    }
}
finally {
    if ($cleanupPermitted) {

        Write-Host "`nRemoving temporary DNS records..." `
            -ForegroundColor Cyan

        try {
            $cleanupResult = Invoke-LabCommand `
                -ComputerName $ComputerName `
                -ActivityName 'Remove DNS error-handling test records' `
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
Write-Host "`nDNS Error-Handling Test Results" `
    -ForegroundColor Cyan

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
    ComputerName        = $ComputerName
    StubZoneComputerName = $StubZoneComputerName
    NonDnsComputerName  = $NonDnsComputerName
    ZoneName            = $ZoneName
    TotalTests          = $results.Count
    Passed              = $passedCount
    Failed              = $failedCount
    CleanupSucceeded    = $cleanupSucceeded
} | Format-List

if (
    $results.Count -ne 16 -or
    $failedCount -gt 0 -or
    -not $cleanupSucceeded
) {
    throw 'DNS error-handling regression tests failed.'
}

Write-Host 'All DNS error-handling regression tests passed.' `
    -ForegroundColor Green