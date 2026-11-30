
function Add-ALEDnsRecord {
<#
.SYNOPSIS
    Creates and validates a DNS record on an AutomatedLab DNS server.

.DESCRIPTION
    Creates an A or CNAME record in an existing writable
    primary forward lookup zone.

    If the record already exists with the requested IPv4 address
    or CNAME target, no changes are made.

    Existing records with conflicting values or incompatible
    record types are not overwritten.

    DNS resolution is validated against the local DNS service
    on the specified target server.

    For CNAME records, validation confirms that the DNS server
    returns the configured alias target. The target itself
    does not need to resolve to an IP address.

    The function returns a structured result containing the
    DNS record properties, the actual configured TTL, the
    performed action and the validation status.

.PARAMETER ComputerName
    The AutomatedLab machine hosting the DNS Server service.

.PARAMETER ZoneName
    The name of the existing writable primary forward lookup zone.

.PARAMETER Name
    The relative hostname of the DNS record.

.PARAMETER RecordType
    The DNS record type.

    Supported values are A and CNAME.

.PARAMETER IPv4Address
    The IPv4 address associated with an A record.

    Required when RecordType is A.
    IPv6 addresses are not supported.

.PARAMETER TargetFQDN
    The target fully qualified domain name for a CNAME record.

    Required when RecordType is CNAME.

    The target does not need to exist when the CNAME record
    is created. Self-referencing CNAME records are not permitted.

.PARAMETER TimeToLive
    The optional TTL for a newly created DNS record.

    If omitted, the DNS server determines the default TTL.

    Existing record TTL values are preserved, even when a
    different TTL is explicitly requested.

.INPUTS
    None.

    This function does not accept pipeline input.

.OUTPUTS
    System.Management.Automation.PSCustomObject

    Returns a structured result for a successfully created
    or validated DNS record.

    ComputerName
        The DNS server hosting the record.

    ZoneName
        The DNS zone containing the record.

    Name
        The relative hostname of the record.

    FQDN
        The fully qualified domain name of the record.

    RecordType
        The DNS record type, either A or CNAME.

    IPv4Address
        The IPv4 address associated with an A record.

    TargetFQDN
        The target hostname associated with a CNAME record.

    TimeToLive
        The actual configured TTL of the DNS record.

    Action
        Created   - A new DNS record was created.
        Unchanged - An existing matching record was preserved.

    Validated
        True indicates that DNS record validation succeeded.

    No successful result object is returned when an operation fails.

.EXAMPLE
    Add-ALEDnsRecord `
        -ComputerName 'LAB-DC-03' `
        -ZoneName 'resource.michaelwaterman.nl' `
        -Name 'pki' `
        -RecordType A `
        -IPv4Address '192.168.66.13'

    Creates and validates an A record for
    pki.resource.michaelwaterman.nl.

.EXAMPLE
    Add-ALEDnsRecord `
        -ComputerName 'LAB-DC-03' `
        -ZoneName 'resource.michaelwaterman.nl' `
        -Name 'cdp' `
        -RecordType CNAME `
        -TargetFQDN 'pki.resource.michaelwaterman.nl'

    Creates and validates a CNAME record for the
    Certificate Distribution Point (CDP).

.EXAMPLE
    Add-ALEDnsRecord `
        -ComputerName 'LAB-DC-03' `
        -ZoneName 'resource.michaelwaterman.nl' `
        -Name 'aia' `
        -RecordType CNAME `
        -TargetFQDN 'pki.resource.michaelwaterman.nl' `
        -TimeToLive (New-TimeSpan -Minutes 30)

    Creates and validates a CNAME record for the
    Authority Information Access (AIA) publication endpoint
    with a custom TTL of 30 minutes.

.EXAMPLE
    Add-ALEDnsRecord `
        -ComputerName 'LAB-DC-03' `
        -ZoneName 'resource.michaelwaterman.nl' `
        -Name 'pki' `
        -RecordType A `
        -IPv4Address '192.168.66.13' |
        Select-Object FQDN, RecordType, TimeToLive, Action, Validated

    Creates or validates an A record and displays selected
    properties of the returned result object.

.NOTES
    Project: AutomatedLabExtension
    Author: Michael Waterman
    License: MIT

    Requirements:
        - An active AutomatedLab environment.
        - A running Windows DNS Server service.
        - An existing writable primary forward lookup zone.
        - Sufficient permissions to manage DNS records.

    Behavior:
        - Existing matching records are preserved.
        - Conflicting records are not overwritten.
        - Existing record TTL values are not modified.
        - Operational errors are reported as non-terminating errors.
        - Explicit local validation errors are non-terminating.
        - PowerShell parameter binding errors may be terminating.

    Limitations:
        - Only A and CNAME records are supported.
        - Multiple A records for the same hostname are not supported.
        - PTR records are not created.
        - DNS zones are not created or modified.
        - Stub, secondary, reverse lookup and read-only zones
          are not supported.
        - Self-referencing CNAME records are rejected.
        - Indirect CNAME loops are not explicitly detected.
        - CNAME target resolution to an IP address is not required.
        - Automatic rollback is not performed if DNS validation
          fails after record creation.
        - Concurrent DNS record modifications are not explicitly
          coordinated.
        - WhatIf and Confirm are not supported.

.LINK
    https://github.com/mfgjwaterman/AutomatedLabExtension
#>
    [CmdletBinding(DefaultParameterSetName = 'A')]
    param (
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$ComputerName,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$ZoneName,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Name,

        [Parameter(Mandatory)]
        [ValidateSet('A', 'CNAME')]
        [string]$RecordType,

        [Parameter(Mandatory, ParameterSetName = 'A')]
        [ValidateScript({
            $_.AddressFamily -eq
                [System.Net.Sockets.AddressFamily]::InterNetwork
        })]
        [System.Net.IPAddress]$IPv4Address,

        [Parameter(Mandatory, ParameterSetName = 'CNAME')]
        [ValidateNotNullOrEmpty()]
        [string]$TargetFQDN,

        [Parameter()]
        [ValidateScript({
            $_ -ge [TimeSpan]::Zero
        })]
        [TimeSpan]$TimeToLive
    )

    # Validate the selected record type and parameter set.
    if ($RecordType -ne $PSCmdlet.ParameterSetName) {
        Write-Error `
            -Message "The supplied parameters do not match record type '$RecordType'." `
            -ErrorAction Continue

        return
    }

    # Normalize DNS values.
    $RecordType = $RecordType.ToUpperInvariant()
    $ZoneName = $ZoneName.TrimEnd('.')
    $fqdn = "$Name.$ZoneName"

    # Prepare record-specific values for remote execution.
    $address = $null
    $target = $null

    switch ($RecordType) {

        'A' {
            $address = $IPv4Address.ToString()
        }

        'CNAME' {
            $target = $TargetFQDN.TrimEnd('.')

            # Validate the target hostname.
            if (
                [System.Uri]::CheckHostName($target) -ne
                    [System.UriHostNameType]::Dns -or
                $target -notmatch '\.'
            ) {
                Write-Error `
                    -Message "Invalid CNAME target '$TargetFQDN'." `
                    -ErrorAction Continue

                return
            }

            # Prevent self-referencing CNAME records.
            if ($target -eq $fqdn) {
                Write-Error `
                    -Message 'A CNAME record cannot reference itself.' `
                    -ErrorAction Continue

                return
            }
        }
    }

    # Prepare optional TTL values.
    $customTTL = $PSBoundParameters.ContainsKey('TimeToLive')
    $ttlSeconds = $TimeToLive.TotalSeconds

    Invoke-ALELabCommand `
        -ComputerName $ComputerName `
        -ActivityName "Create DNS $RecordType record $fqdn" `
        -Variable (Get-Variable -Name ZoneName, Name,
            RecordType, fqdn, address, target,
            customTTL, ttlSeconds) `
        -ScriptBlock {

            $ErrorActionPreference = 'Stop'

            # Validate the DNS Server service.
            $service = Get-Service -Name DNS `
                -ErrorAction SilentlyContinue

            if (-not $service) {
                throw 'DNS Server service is not installed.'
            }

            if ($service.Status -ne 'Running') {
                throw 'DNS Server service is not running.'
            }

            # Validate the DNS zone.
            $zone = Get-DnsServerZone `
                -Name $ZoneName `
                -ErrorAction Stop

            if ($zone.ZoneType -ne 'Primary') {
                throw "DNS zone '$ZoneName' is not a primary zone."
            }

            if ($zone.IsReadOnly) {
                throw "DNS zone '$ZoneName' is read-only."
            }

            if ($zone.IsPaused -or $zone.IsShutdown) {
                throw "DNS zone '$ZoneName' is not operational."
            }

            if ($zone.IsReverseLookupZone) {
                throw "DNS zone '$ZoneName' is a reverse lookup zone."
            }

            # Retrieve existing DNS records.
            $records = @()

            try {
                $records = @(
                    Get-DnsServerResourceRecord `
                        -ZoneName $ZoneName `
                        -Name $Name `
                        -ErrorAction Stop
                )
            }
            catch {
                # Only suppress the confirmed record-not-found error.
                if ($_.FullyQualifiedErrorId -notmatch
                    '^WIN32 9714,') {
                    throw
                }
            }

            # Identify existing A and CNAME records.
            $aRecords = @(
                $records | Where-Object {
                    $_.RecordType -eq 'A'
                }
            )

            $cnameRecords = @(
                $records | Where-Object {
                    $_.RecordType -eq 'CNAME'
                }
            )

            # Prepare common DNS record creation parameters.
            $recordParameters = @{
                ZoneName    = $ZoneName
                Name        = $Name
                ErrorAction = 'Stop'
            }

            # Apply the optional custom TTL.
            if ($customTTL) {
                $recordParameters['TimeToLive'] =
                    [TimeSpan]::FromSeconds($ttlSeconds)
            }

            # Process the requested DNS record type.
            switch ($RecordType) {

                'A' {

                    # Reject conflicting CNAME records.
                    if ($cnameRecords.Count -gt 0) {
                        throw "A conflicting CNAME record exists for '$Name'."
                    }

                    # Reject multiple A records.
                    if ($aRecords.Count -gt 1) {
                        throw "Multiple A records exist for '$Name'."
                    }

                    if ($aRecords.Count -eq 1) {

                        # Validate the existing IPv4 address.
                        $existingAddress =
                            $aRecords[0].RecordData.IPv4Address.ToString()

                        if ($existingAddress -ne $address) {
                            throw (
                                "DNS record conflict: '$Name' points to " +
                                "$existingAddress instead of $address."
                            )
                        }

                        $action = 'Unchanged'
                    }
                    else {

                        # Create the DNS A record.
                        $recordParameters['IPv4Address'] = $address

                        Add-DnsServerResourceRecordA @recordParameters

                        $action = 'Created'
                    }

                    # Validate actual A record resolution.
                    $resolvedAddresses = @(
                        Resolve-DnsName `
                            -Name "$fqdn." `
                            -Server '127.0.0.1' `
                            -Type A `
                            -DnsOnly `
                            -NoHostsFile `
                            -ErrorAction Stop |
                            Where-Object {
                                $_.Type -eq 'A' -and
                                $_.Section -eq 'Answer'
                            } |
                            Select-Object -ExpandProperty IPAddress
                    )

                    if ($resolvedAddresses.Count -ne 1 -or
                        $resolvedAddresses[0] -ne $address) {

                        throw "DNS A record validation failed for '$fqdn'."
                    }
                }

                'CNAME' {

                    # Reject records incompatible with a CNAME.
                    $conflictingRecords = @(
                        $records | Where-Object {
                            $_.RecordType -ne 'CNAME'
                        }
                    )

                    if ($conflictingRecords.Count -gt 0) {
                        throw "Conflicting DNS records exist for '$Name'."
                    }

                    # Reject multiple CNAME records.
                    if ($cnameRecords.Count -gt 1) {
                        throw "Multiple CNAME records exist for '$Name'."
                    }

                    if ($cnameRecords.Count -eq 1) {

                        # Validate the existing CNAME target.
                        $existingTarget =
                            $cnameRecords[0].RecordData.HostNameAlias.TrimEnd('.')

                        if ($existingTarget -ne $target) {
                            throw (
                                "DNS record conflict: '$Name' points to " +
                                "$existingTarget instead of $target."
                            )
                        }

                        $action = 'Unchanged'
                    }
                    else {

                        # Create the DNS CNAME record.
                        $recordParameters['HostNameAlias'] = "$target."

                        Add-DnsServerResourceRecordCName @recordParameters

                        $action = 'Created'
                    }

                    # Validate the CNAME target through DNS.
                    $resolvedTargets = @(
                        Resolve-DnsName `
                            -Name "$fqdn." `
                            -Server '127.0.0.1' `
                            -Type CNAME `
                            -DnsOnly `
                            -NoHostsFile `
                            -ErrorAction Stop |
                            Where-Object {
                                $_.Type -eq 'CNAME' -and
                                $_.Section -eq 'Answer' -and
                                $_.Name.TrimEnd('.') -eq $fqdn
                            } |
                            ForEach-Object {
                                $_.NameHost.TrimEnd('.')
                            }
                    )

                    if ($resolvedTargets.Count -ne 1 -or
                        $resolvedTargets[0] -ne $target) {

                        throw "DNS CNAME record validation failed for '$fqdn'."
                    }
                }
            }

            # Retrieve the actual configured DNS record properties.
            $configuredRecord = Get-DnsServerResourceRecord `
                -ZoneName $ZoneName `
                -Name $Name `
                -RRType $RecordType `
                -ErrorAction Stop

            # Return the validated DNS record properties.
            [PSCustomObject]@{
                ComputerName = $env:COMPUTERNAME
                ZoneName     = $ZoneName
                Name         = $Name
                FQDN         = $fqdn
                RecordType   = $RecordType
                IPv4Address  = $address
                TargetFQDN   = $target
                TimeToLive   = $configuredRecord.TimeToLive
                Action       = $action
                Validated    = $true
            }

        }
}
