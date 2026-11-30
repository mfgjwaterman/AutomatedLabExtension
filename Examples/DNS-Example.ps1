<#
.SYNOPSIS
    Demonstrates DNS record management using AutomatedLabExtension.

.DESCRIPTION
    Creates and validates an A record and two CNAME records
    in an existing AutomatedLab DNS environment.

    The IPv4 address is retrieved dynamically from the
    specified AutomatedLab target machine.

    The script can be executed repeatedly without modifying
    existing matching DNS records.

.EXAMPLE
    .\Examples\DNS-Example.ps1 `
        -DnsServer 'LAB-DC-03' `
        -ZoneName 'resource.michaelwaterman.nl' `
        -TargetComputerName 'LAB-SRV-04'

.NOTES
    Project: AutomatedLabExtension
    Author: Michael Waterman
    License: MIT

    Requires an active AutomatedLab environment and an
    existing writable primary forward lookup zone.

    This example creates persistent DNS records.
    Existing matching records are preserved.
#>

#Requires -Version 7.3

[CmdletBinding()]
param (
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string]$DnsServer,

    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string]$ZoneName,

    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string]$TargetComputerName
)

Import-Module AutomatedLab -ErrorAction Stop
Import-Module AutomatedLabExtension -ErrorAction Stop

# Normalize the DNS zone name.
$ZoneName = $ZoneName.TrimEnd('.')

# Retrieve the target machine IPv4 address.
$ipAddress = (
    Get-LabVM -ComputerName $TargetComputerName
).IpV4Address.ToString()

# Define the PKI publication hostname.
$pkiFQDN = "pki.$ZoneName"

# Create and validate the DNS records.
$results = @(

    # Create the primary A record.
    Add-ALEDnsRecord `
        -ComputerName $DnsServer `
        -ZoneName $ZoneName `
        -Name 'pki' `
        -RecordType A `
        -IPv4Address $ipAddress

    # Create the CDP alias.
    Add-ALEDnsRecord `
        -ComputerName $DnsServer `
        -ZoneName $ZoneName `
        -Name 'cdp' `
        -RecordType CNAME `
        -TargetFQDN $pkiFQDN

    # Create the AIA alias with a custom TTL.
    Add-ALEDnsRecord `
        -ComputerName $DnsServer `
        -ZoneName $ZoneName `
        -Name 'aia' `
        -RecordType CNAME `
        -TargetFQDN $pkiFQDN `
        -TimeToLive (New-TimeSpan -Minutes 30)
)

# Display the DNS record results.
$results |
    Select-Object `
        FQDN,
        RecordType,
        IPv4Address,
        TargetFQDN,
        TimeToLive,
        Action,
        Validated |
    Format-Table -AutoSize

# Report the validation summary.
[PSCustomObject]@{
    RequestedRecords = 3
    ValidatedRecords = @(
        $results | Where-Object { $_.Validated -eq $true }
    ).Count
    CreatedRecords = @(
        $results | Where-Object { $_.Action -eq 'Created' }
    ).Count
    UnchangedRecords = @(
        $results | Where-Object { $_.Action -eq 'Unchanged' }
    ).Count
    AllRecordsValidated = (
        @($results | Where-Object { $_.Validated -eq $true }).Count -eq 3
    )
}