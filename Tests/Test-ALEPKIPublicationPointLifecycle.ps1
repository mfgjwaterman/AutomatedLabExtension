#Requires -Version 7.3

<#
.SYNOPSIS
    Executes lifecycle regression tests for Install-ALEPKIPublicationPoint.
.DESCRIPTION
    Executes 25 lifecycle regression tests using temporary PKI infrastructure.
    IIS logs and DNS cache entries may remain after cleanup.
.PARAMETER ComputerName
    The AutomatedLab PKI publication point server.
.PARAMETER DnsServer
    The AutomatedLab DNS server.
.PARAMETER ZoneName
    The writable primary forward lookup zone.
.PARAMETER ClientComputerName
    The independent HTTP validation machine.
.PARAMETER AllowInfrastructureChanges
    Explicitly permits temporary infrastructure changes.
.EXAMPLE
    .\Test-ALEPKIPublicationPointLifecycle.ps1 -ComputerName 'LAB-SRV-03' -DnsServer 'LAB-DC-02' -ZoneName 'dev.corp.michaelwaterman.nl' -ClientComputerName 'LAB-SRV-02' -AllowInfrastructureChanges
.NOTES
    Project: AutomatedLabExtension
    IIS role installation and service state changes are not automatically reverted.
#>
[CmdletBinding()]
param (
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string]$ComputerName,
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string]$DnsServer,
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string]$ZoneName,
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string]$ClientComputerName,
    [Parameter(Mandatory)]
    [switch]$AllowInfrastructureChanges
)

$ErrorActionPreference = 'Stop'
if (-not $AllowInfrastructureChanges) {
    throw 'Infrastructure changes must be explicitly permitted.'
}
Import-Module AutomatedLab -ErrorAction Stop
$modulePath = Join-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -ChildPath 'AutomatedLabExtension.psd1'
Import-Module $modulePath -Force -ErrorAction Stop
$lab = Get-Lab
if (-not $lab) { throw 'No active AutomatedLab environment was found.' }
foreach ($machineName in @($ComputerName, $DnsServer, $ClientComputerName)) {
    if (-not (Get-LabVM -ComputerName $machineName)) {
        throw "Lab machine '$machineName' was not found."
    }
}
if ($ComputerName -eq $ClientComputerName) {
    throw 'Independent HTTP validation requires a separate machine.'
}
$targetMachine = Get-LabVM -ComputerName $ComputerName
$address = [System.Net.IPAddress]::Parse([string]$targetMachine.IpV4Address)
if ($address.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
    throw 'The publication point requires an IPv4 address.'
}
$ZoneName = $ZoneName.TrimEnd('.')
$testId = [Guid]::NewGuid().ToString('N').Substring(0, 12)
$prefix = "ale-test-$testId"
$recordName = "$prefix-pki"
$hostName = "$recordName.$ZoneName"
$siteName = "ALE PKI Test $testId"
$physicalPath = "C:\inetpub\$prefix-pki"
$port = 80
$bindingInformation = '*:{0}:{1}' -f $port, $hostName
$beaconUri = [System.UriBuilder]::new('http', $hostName, $port, '/beacon.txt').Uri.AbsoluteUri

Write-Output "`n=== PKI Lifecycle Test Configuration ==="
[PSCustomObject]@{
    LabName = $lab.Name
    ComputerName = $ComputerName
    DnsServer = $DnsServer
    ZoneName = $ZoneName
    ClientComputerName = $ClientComputerName
    IPv4Address = $address.ToString()
    TestId = $testId
    RecordName = $recordName
    HostName = $hostName
    SiteName = $siteName
    ApplicationPool = $siteName
    PhysicalPath = $physicalPath
    Port = $port
    WebsiteBinding = $bindingInformation
    BeaconUri = $beaconUri
} | Format-List

$dnsPreflight = Invoke-LabCommand -ComputerName $DnsServer `
    -ActivityName 'Validate PKI DNS test prerequisites' `
    -Variable (Get-Variable -Name ZoneName, recordName) -ScriptBlock {
        $ErrorActionPreference = 'Stop'
        $service = Get-Service -Name DNS -ErrorAction Stop
        if ($service.Status -ne 'Running') { throw 'DNS Server service is not running.' }
        $zone = Get-DnsServerZone -Name $ZoneName -ErrorAction Stop
        $zoneValid = ($zone.ZoneType -eq 'Primary' -and -not $zone.IsReadOnly -and
            -not $zone.IsPaused -and -not $zone.IsShutdown -and -not $zone.IsReverseLookupZone)
        if (-not $zoneValid) { throw 'The DNS zone is not suitable for testing.' }
        $existingRecords = @(Get-DnsServerResourceRecord -ZoneName $ZoneName -ErrorAction Stop |
            Where-Object { $_.HostName -eq $recordName })
        if ($existingRecords.Count -ne 0) { throw "Test DNS record '$recordName' already exists." }
        [PSCustomObject]@{
            DnsServiceRunning = $true
            DnsZoneValid = $zoneValid
            DnsRecordAbsent = $true
            Validated = $true
        }
    } -PassThru -ErrorAction Stop

$iisPreflight = Invoke-LabCommand -ComputerName $ComputerName `
    -ActivityName 'Validate PKI IIS test prerequisites' `
    -Variable (Get-Variable -Name siteName, physicalPath, hostName, port) -ScriptBlock {
        $ErrorActionPreference = 'Stop'
        Import-Module ServerManager -ErrorAction Stop
        $iisInstalled = (Get-WindowsFeature -Name Web-Server).Installed
        $pathAbsent = -not (Test-Path -LiteralPath $physicalPath)
        if (-not $pathAbsent) { throw "Test publication path '$physicalPath' already exists." }
        $websiteAbsent = $true
        $applicationPoolAbsent = $true
        $bindingAvailable = $true
        if ($iisInstalled) {
            Import-Module WebAdministration -ErrorAction Stop
            $websiteAbsent = -not (Test-Path -LiteralPath "IIS:\Sites\$siteName")
            $applicationPoolAbsent = -not (Test-Path -LiteralPath "IIS:\AppPools\$siteName")
            $existingBindings = @(Get-WebBinding -Protocol 'http' | Where-Object {
                $_.bindingInformation -match '^(.*):(\d+):(.*)$' -and
                [int]$Matches[2] -eq $port -and $Matches[3] -eq $hostName
            })
            $bindingAvailable = $existingBindings.Count -eq 0
        }
        if (-not $websiteAbsent) { throw "Test website '$siteName' already exists." }
        if (-not $applicationPoolAbsent) { throw "Test application pool '$siteName' already exists." }
        if (-not $bindingAvailable) { throw 'The requested HTTP binding is already in use.' }
        [PSCustomObject]@{
            IisInstalled = $iisInstalled
            PublicationPathAbsent = $pathAbsent
            WebsiteAbsent = $websiteAbsent
            ApplicationPoolAbsent = $applicationPoolAbsent
            HttpBindingAvailable = $bindingAvailable
            Validated = ($pathAbsent -and $websiteAbsent -and $applicationPoolAbsent -and $bindingAvailable)
        }
    } -PassThru -ErrorAction Stop

Write-Output "`n=== DNS Preflight Validation ==="
$dnsPreflight | Format-List
Write-Output "`n=== IIS Preflight Validation ==="
$iisPreflight | Format-List
$dnsPreflightValid = (@($dnsPreflight).Count -eq 1 -and $dnsPreflight.Validated -eq $true)
$iisPreflightValid = (@($iisPreflight).Count -eq 1 -and $iisPreflight.Validated -eq $true)
$preflightValid = $dnsPreflightValid -and $iisPreflightValid
Write-Output "`n=== Preflight Summary ==="
[PSCustomObject]@{
    TestId = $testId
    LabValid = $true
    RequiredMachinesValid = $true
    IndependentClientValid = $true
    InfrastructureChangesAllowed = [bool]$AllowInfrastructureChanges
    DnsPreflightValid = $dnsPreflightValid
    IisPreflightValid = $iisPreflightValid
    InfrastructureChangesMade = $false
    Validated = $preflightValid
} | Format-List
if (-not $preflightValid) { throw 'PKI lifecycle test preflight validation failed.' }

# Initialize the regression test result collection.
$results = [System.Collections.Generic.List[object]]::new()
function Invoke-TestCase {
    param ([string]$Id, [string]$Description, [scriptblock]$Test)
    $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
    try {
        $passed = @(& $Test)
        if ($passed.Count -ne 1 -or $passed[0] -isnot [bool] -or $passed[0] -ne $true) {
            throw 'The expected result was not returned.'
        }
        $status = 'PASS'
        $message = ''
    }
    catch {
        $status = 'FAIL'
        $message = $_.Exception.Message
    }
    finally { $stopwatch.Stop() }
    $results.Add([PSCustomObject]@{
        Id = $Id
        Description = $Description
        Status = $status
        DurationMs = $stopwatch.ElapsedMilliseconds
        Message = $message
    })
    Write-Information -MessageData "[$status] $Id - $Description" -InformationAction Continue
}


# Read effective configuration independently of the function under test.
function Get-PKITestSnapshot {
    Invoke-LabCommand -ComputerName $ComputerName -ActivityName 'Inspect PKI test configuration' `
        -Variable (Get-Variable -Name siteName, physicalPath, bindingInformation) -ScriptBlock {
            $ErrorActionPreference = 'Stop'
            Import-Module ServerManager -ErrorAction Stop
            Import-Module WebAdministration -ErrorAction Stop
            $site = Get-Website -Name $siteName
            $pool = Get-Item -LiteralPath "IIS:\AppPools\$siteName"
            $bindings = @(Get-WebBinding -Name $siteName)
            $features = @('Web-Server','Web-Static-Content','Web-Http-Errors','Web-Http-Logging','Web-Filtering','Web-Scripting-Tools')
            $mime = @{'.crl'='application/pkix-crl';'.cer'='application/pkix-cert';'.crt'='application/x-x509-ca-cert';'.html'='text/html';'.txt'='text/plain'}
            $mappings = @(Get-WebConfigurationProperty -PSPath 'IIS:\' -Location $siteName -Filter 'system.webServer/staticContent' -Name collection)
            $mimeValid = $true
            foreach ($extension in $mime.Keys) {
                $match = @($mappings | Where-Object { $_.fileExtension -eq $extension })
                if ($match.Count -ne 1 -or $match[0].mimeType -ne $mime[$extension]) { $mimeValid = $false }
            }
            $cache = Get-WebConfigurationProperty -PSPath 'IIS:\' -Location $siteName -Filter 'system.webServer/staticContent/clientCache' -Name '.'
            $anonymous = Get-WebConfigurationProperty -PSPath 'IIS:\' -Location $siteName -Filter 'system.webServer/security/authentication/anonymousAuthentication' -Name '.'
            $browse = Get-WebConfigurationProperty -PSPath 'IIS:\' -Location $siteName -Filter 'system.webServer/directoryBrowse' -Name '.'
            $verbsValid = $true
            $escapingValid = $true
            foreach ($location in @($siteName,"$siteName/crl","$siteName/aia","$siteName/cps")) {
                $verbs = Get-WebConfigurationProperty -PSPath 'IIS:\' -Location $location -Filter 'system.webServer/security/requestFiltering/verbs' -Name '.'
                $allowed = @($verbs.Collection | Where-Object { $_.allowed } | ForEach-Object { [string]$_.verb })
                if ($verbs.allowUnlisted -or $allowed.Count -ne 2 -or 'GET' -notin $allowed -or 'HEAD' -notin $allowed) { $verbsValid = $false }
                $filter = Get-WebConfigurationProperty -PSPath 'IIS:\' -Location $location -Filter 'system.webServer/security/requestFiltering' -Name '.'
                if ([bool]$filter.allowDoubleEscaping -ne ($location -eq "$siteName/crl")) { $escapingValid = $false }
            }
            $log = $site.logFile
            $fields = @(([string]$log.logExtFileFlags -split ',') | ForEach-Object { $_.Trim() })
            $missing = @('Date','Time','ClientIP','Method','UriStem','HttpStatus','HttpSubStatus','Win32Status','TimeTaken' | Where-Object { $_ -notin $fields })
            $beacon = Join-Path -Path $physicalPath -ChildPath 'beacon.txt'
            $bytes = [IO.File]::ReadAllBytes($beacon)
            $directories = @($physicalPath,(Join-Path -Path $physicalPath -ChildPath crl),(Join-Path -Path $physicalPath -ChildPath aia),(Join-Path -Path $physicalPath -ChildPath cps))
            [PSCustomObject]@{
                Features = (@(Get-WindowsFeature -Name $features | Where-Object Installed).Count -eq 6)
                Services = (@(Get-Service -Name WAS,W3SVC | Where-Object Status -eq Running).Count -eq 2)
                Directories = (@($directories | Where-Object { Test-Path -LiteralPath $_ -PathType Container }).Count -eq 4)
                Pool = ([string]$pool.managedRuntimeVersion -eq '' -and [string]$pool.managedPipelineMode -eq 'Integrated' -and [string]$pool.processModel.identityType -eq 'ApplicationPoolIdentity' -and $pool.autoStart -and (Get-WebAppPoolState -Name $siteName).Value -eq 'Started')
                Website = ($site.State -eq 'Started' -and $site.applicationPool -eq $siteName -and [Environment]::ExpandEnvironmentVariables([string]$site.physicalPath).TrimEnd('\') -eq $physicalPath -and $bindings.Count -eq 1 -and $bindings[0].protocol -eq 'http' -and $bindings[0].bindingInformation -eq $bindingInformation)
                Mime = $mimeValid
                Cache = ([string]$cache.cacheControlMode -eq 'DisableCache' -and $cache.setEtag)
                Anonymous = ($anonymous.enabled -and $anonymous.userName -eq 'IUSR')
                Browse = (-not $browse.enabled)
                Verbs = $verbsValid
                Escaping = $escapingValid
                Logging = ($log.enabled -and [string]$log.logFormat -eq 'W3C' -and [string]$log.period -eq 'Daily' -and $missing.Count -eq 0)
                Beacon = ([Convert]::ToBase64String($bytes) -ceq [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes('PKI Publication Point')))
                BeaconHash = (Get-FileHash -LiteralPath $beacon -Algorithm SHA256).Hash
                BeaconModified = (Get-Item -LiteralPath $beacon).LastWriteTimeUtc.Ticks
                SiteId = $site.Id
                LogFields = [string]$log.logExtFileFlags
                LogDirectory = [string]$log.directory
                LogLocalTime = [bool]$log.localTimeRollover
            }
        } -PassThru -ErrorAction Stop
}

function Invoke-PKITestHttp {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'HeaderName', Justification = 'Passed through Get-Variable and consumed in the remote script block.')]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'HeaderValue', Justification = 'Passed through Get-Variable and consumed in the remote script block.')]
    param ([string]$Machine, [string]$Method = 'GET', [string]$HeaderName = '', [string]$HeaderValue = '', [switch]$Probe)
    $requestUri = $beaconUri
    if ($Probe) { $requestUri = "http://$hostName/ale-method-$testId.txt" }
    Invoke-LabCommand -ComputerName $Machine -ActivityName "PKI HTTP $Method validation" `
        -Variable (Get-Variable -Name requestUri, Method, HeaderName, HeaderValue) -ScriptBlock {
            $ErrorActionPreference = 'Stop'
            Add-Type -AssemblyName System.Net.Http
            $handler = [Net.Http.HttpClientHandler]::new()
            $handler.UseProxy = $false
            $handler.AllowAutoRedirect = $false
            $handler.UseDefaultCredentials = $false
            $handler.UseCookies = $false
            $client = [Net.Http.HttpClient]::new($handler)
            $client.Timeout = [TimeSpan]::FromSeconds(10)
            $request = [Net.Http.HttpRequestMessage]::new([Net.Http.HttpMethod]::new($Method), $requestUri)
            $response = $null
            try {
                if ($HeaderName) { if (-not $request.Headers.TryAddWithoutValidation($HeaderName,$HeaderValue)) { throw 'Header rejected.' } }
                $response = $client.SendAsync($request).GetAwaiter().GetResult()
                $bytes = $response.Content.ReadAsByteArrayAsync().GetAwaiter().GetResult()
                $modified = ''
                if ($null -ne $response.Content.Headers.LastModified) { $modified = $response.Content.Headers.LastModified.ToString('R',[Globalization.CultureInfo]::InvariantCulture) }
                [PSCustomObject]@{
                    Status = [int]$response.StatusCode
                    ContentType = [string]$response.Content.Headers.ContentType.MediaType
                    ContentLength = $response.Content.Headers.ContentLength
                    BodyLength = $bytes.Length
                    Body = [Text.Encoding]::ASCII.GetString($bytes)
                    NoCache = ($null -ne $response.Headers.CacheControl -and $response.Headers.CacheControl.NoCache)
                    ETag = [string]$response.Headers.ETag
                    LastModified = $modified
                }
            }
            finally { if ($null -ne $response) { $response.Dispose() }; $request.Dispose(); $client.Dispose() }
        } -PassThru -ErrorAction Stop
}
function Test-PKIHttpBody {
    param ($Response)
    (@($Response).Count -eq 1 -and $Response.Status -eq 200 -and $Response.ContentType -eq 'text/plain' -and $Response.ContentLength -eq 21 -and $Response.BodyLength -eq 21 -and $Response.Body -ceq 'PKI Publication Point' -and $Response.NoCache -and -not [string]::IsNullOrWhiteSpace($Response.ETag) -and -not [string]::IsNullOrWhiteSpace($Response.LastModified))
}

# Cleanup only the unique namespace confirmed absent during preflight.
function Remove-PKITestResource {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Mandatory test cleanup is authorized by AllowInfrastructureChanges and restricted to the unique test resources.')]
    param ()

    $errors = [Collections.Generic.List[string]]::new()
    $iis = $null; $dns = $null
    try {
        $iis = Invoke-LabCommand -ComputerName $ComputerName -ActivityName 'Remove temporary PKI resources' `
            -Variable (Get-Variable -Name testId, siteName, physicalPath, bindingInformation) -ScriptBlock {
                $ErrorActionPreference = 'Stop'
                if ($testId -notmatch '^[a-f0-9]{12}$' -or $siteName -cne "ALE PKI Test $testId" -or $physicalPath -cne "C:\inetpub\ale-test-$testId-pki") { throw 'Unsafe cleanup names.' }
                Import-Module ServerManager -ErrorAction Stop
                $installed = (Get-WindowsFeature -Name Web-Server).Installed
                if ($installed) {
                    Import-Module WebAdministration -ErrorAction Stop
                    if (Test-Path -LiteralPath "IIS:\Sites\$siteName") {
                        $site = Get-Website -Name $siteName
                        $bindings = @(Get-WebBinding -Name $siteName)
                        if ($site.physicalPath -ne $physicalPath -or $site.applicationPool -ne $siteName -or $bindings.Count -ne 1 -or $bindings[0].bindingInformation -ne $bindingInformation) { throw 'Unexpected site configuration; cleanup refused.' }
                        Remove-Website -Name $siteName -ErrorAction Stop
                    }
                    if (Test-Path -LiteralPath "IIS:\AppPools\$siteName") {
                        foreach ($site in Get-Website) {
                            if ($site.applicationPool -eq $siteName -or @(Get-WebApplication -Site $site.Name | Where-Object applicationPool -eq $siteName).Count -gt 0) { throw 'Test pool still in use.' }
                        }
                        Remove-WebAppPool -Name $siteName -ErrorAction Stop
                    }
                }
                if (Test-Path -LiteralPath $physicalPath) {
                    $item = Get-Item -LiteralPath $physicalPath -Force
                    if (-not $item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Unsafe cleanup path.' }
                    # Remove only known files and empty directories; never recursively delete unknown content.
                    $file = Join-Path -Path $physicalPath -ChildPath beacon.txt
                    if (Test-Path -LiteralPath $file) {
                        $item = Get-Item -LiteralPath $file -Force
                        if ($item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Unsafe beacon path.' }
                        Remove-Item -LiteralPath $file -Force -ErrorAction Stop
                    }
                    foreach ($name in @('crl','aia','cps')) {
                        $dir = Join-Path -Path $physicalPath -ChildPath $name
                        if (Test-Path -LiteralPath $dir) {
                            $item = Get-Item -LiteralPath $dir -Force
                            if (-not $item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -or @(Get-ChildItem -LiteralPath $dir -Force).Count) { throw "Unexpected content in $dir" }
                            Remove-Item -LiteralPath $dir -Force -ErrorAction Stop
                        }
                    }
                    if (@(Get-ChildItem -LiteralPath $physicalPath -Force).Count) { throw 'Unexpected publication directory content.' }
                    Remove-Item -LiteralPath $physicalPath -Force -ErrorAction Stop
                }
                $siteAbsent = $true; $poolAbsent = $true
                if ($installed) { $siteAbsent = -not (Test-Path -LiteralPath "IIS:\Sites\$siteName"); $poolAbsent = -not (Test-Path -LiteralPath "IIS:\AppPools\$siteName") }
                $pathAbsent = -not (Test-Path -LiteralPath $physicalPath)
                [PSCustomObject]@{WebsiteAbsent=$siteAbsent;ApplicationPoolAbsent=$poolAbsent;PublicationPathAbsent=$pathAbsent;Validated=($siteAbsent -and $poolAbsent -and $pathAbsent)}
            } -PassThru -ErrorAction Stop
        if (@($iis).Count -ne 1 -or -not $iis.Validated) { throw 'IIS cleanup failed.' }
    } catch { $errors.Add($_.Exception.Message) }
    try {
        $dns = Invoke-LabCommand -ComputerName $DnsServer -ActivityName 'Remove temporary PKI DNS record' `
            -Variable (Get-Variable -Name testId, ZoneName, recordName, address) -ScriptBlock {
                $ErrorActionPreference = 'Stop'
                if ($testId -notmatch '^[a-f0-9]{12}$' -or $recordName -cne "ale-test-$testId-pki") { throw 'Unsafe DNS cleanup name.' }
                $records = @(Get-DnsServerResourceRecord -ZoneName $ZoneName -ErrorAction Stop | Where-Object HostName -eq $recordName)
                foreach ($record in $records) { if ($record.RecordType -ne 'A' -or [string]$record.RecordData.IPv4Address -ne [string]$address) { throw 'Unexpected DNS record; cleanup refused.' } }
                foreach ($record in $records) { Remove-DnsServerResourceRecord -ZoneName $ZoneName -InputObject $record -Force -ErrorAction Stop }
                $remaining = @(Get-DnsServerResourceRecord -ZoneName $ZoneName -ErrorAction Stop | Where-Object HostName -eq $recordName)
                [PSCustomObject]@{RemovedRecordCount=$records.Count;RemainingRecordCount=$remaining.Count;DnsRecordAbsent=($remaining.Count -eq 0);Validated=($remaining.Count -eq 0)}
            } -PassThru -ErrorAction Stop
        if (@($dns).Count -ne 1 -or -not $dns.Validated) { throw 'DNS cleanup failed.' }
    } catch { $errors.Add($_.Exception.Message) }
    [PSCustomObject]@{IisCleanup=$iis;DnsCleanup=$dns;Errors=$errors.ToArray();Validated=($errors.Count -eq 0 -and $iis.Validated -and $dns.Validated)}
}

$state = @{}
$deploymentParameters = @{ComputerName=$ComputerName;HostName=$hostName;SiteName=$siteName;PhysicalPath=$physicalPath;Port=$port}
$executionError = $null
try {
    $null = Add-ALEDnsRecord -ComputerName $DnsServer -ZoneName $ZoneName -Name $recordName -RecordType A -IPv4Address $address -ErrorAction Stop
    Invoke-TestCase -Id PKIL-001 -Description 'Initial publication point deployment' -Test {
        $state.Initial = @(Install-ALEPKIPublicationPoint @deploymentParameters -ErrorAction Stop 2>&1)
        ($state.Initial.Count -eq 1 -and $state.Initial[0] -isnot [Management.Automation.ErrorRecord] -and $state.Initial[0].Action -eq 'Updated' -and $state.Initial[0].Validated -eq $true)
    }
    Invoke-TestCase -Id PKIL-002 -Description 'Operational output contract' -Test {
        $r = $state.Initial[0]
        $names = @($r.PSObject.Properties.Name | Where-Object { $_ -notin @('PSComputerName','RunspaceId','PSShowComputerName') })
        (($names -join ',') -ceq 'ComputerName,HostName,SiteName,PhysicalPath,Port,ApplicationPoolName,WebsiteBinding,WebsiteState,BeaconUri,HttpStatusCode,HttpResponseTimeMs,Action,Validated' -and $r.ComputerName -eq $ComputerName -and $r.HostName -eq $hostName -and $r.SiteName -eq $siteName -and $r.PhysicalPath -eq $physicalPath -and $r.Port -eq $port -and $r.ApplicationPoolName -eq $siteName -and $r.WebsiteBinding -eq $bindingInformation -and $r.WebsiteState -eq 'Started' -and $r.BeaconUri -eq $beaconUri -and $r.HttpStatusCode -eq 200 -and $r.HttpResponseTimeMs -ge 0)
    }
    $state.Before = Get-PKITestSnapshot
    Invoke-TestCase -Id PKIL-003 -Description 'Required IIS role services' -Test { $state.Before.Features -eq $true }
    Invoke-TestCase -Id PKIL-004 -Description 'Required Windows services' -Test { $state.Before.Services -eq $true }
    Invoke-TestCase -Id PKIL-005 -Description 'Publication directory structure' -Test { $state.Before.Directories -eq $true }
    Invoke-TestCase -Id PKIL-006 -Description 'Application pool configuration' -Test { $state.Before.Pool -eq $true }
    Invoke-TestCase -Id PKIL-007 -Description 'Website configuration and binding' -Test { $state.Before.Website -eq $true }
    Invoke-TestCase -Id PKIL-008 -Description 'PKI MIME type mappings' -Test { $state.Before.Mime -eq $true }
    Invoke-TestCase -Id PKIL-009 -Description 'HTTP cache configuration' -Test { $state.Before.Cache -eq $true }
    Invoke-TestCase -Id PKIL-010 -Description 'Anonymous authentication' -Test { $state.Before.Anonymous -eq $true }
    Invoke-TestCase -Id PKIL-011 -Description 'Directory browsing' -Test { $state.Before.Browse -eq $true }
    Invoke-TestCase -Id PKIL-012 -Description 'HTTP request filtering' -Test { $state.Before.Verbs -eq $true }
    Invoke-TestCase -Id PKIL-013 -Description 'Scoped URL double escaping' -Test { $state.Before.Escaping -eq $true }
    Invoke-TestCase -Id PKIL-014 -Description 'W3C logging configuration' -Test { $state.Before.Logging -eq $true }
    Invoke-TestCase -Id PKIL-015 -Description 'Beacon file integrity' -Test { $state.Before.Beacon -eq $true }

    Invoke-TestCase -Id PKIL-016 -Description 'Independent HTTP GET' -Test {
        $state.Get = Invoke-PKITestHttp -Machine $ComputerName
        Test-PKIHttpBody -Response $state.Get
    }
    Invoke-TestCase -Id PKIL-017 -Description 'Independent HTTP HEAD' -Test {
        $r = Invoke-PKITestHttp -Machine $ComputerName -Method HEAD
        ($r.Status -eq 200 -and $r.ContentType -eq 'text/plain' -and $r.ContentLength -eq 21 -and $r.BodyLength -eq 0 -and $r.NoCache -and $r.ETag -ceq $state.Get.ETag -and $r.LastModified -eq $state.Get.LastModified)
    }
    Invoke-TestCase -Id PKIL-018 -Description 'Conditional GET matching ETag' -Test {
        $r = Invoke-PKITestHttp -Machine $ComputerName -HeaderName 'If-None-Match' -HeaderValue $state.Get.ETag
        ($r.Status -eq 304 -and $r.BodyLength -eq 0 -and $r.NoCache -and $r.ETag -ceq $state.Get.ETag)
    }
    Invoke-TestCase -Id PKIL-019 -Description 'Conditional GET matching Last-Modified' -Test {
        $r = Invoke-PKITestHttp -Machine $ComputerName -HeaderName 'If-Modified-Since' -HeaderValue $state.Get.LastModified
        ($r.Status -eq 304 -and $r.BodyLength -eq 0 -and $r.NoCache -and $r.ETag -ceq $state.Get.ETag)
    }
    Invoke-TestCase -Id PKIL-020 -Description 'Conditional GET nonmatching ETag' -Test {
        $r = Invoke-PKITestHttp -Machine $ComputerName -HeaderName 'If-None-Match' -HeaderValue '"ale-non-matching-etag"'
        ((Test-PKIHttpBody -Response $r) -and $r.ETag -ceq $state.Get.ETag -and $r.LastModified -eq $state.Get.LastModified)
    }
    Invoke-TestCase -Id PKIL-021 -Description 'Conditional GET older Last-Modified' -Test {
        $older = [DateTimeOffset]::Parse($state.Get.LastModified,[Globalization.CultureInfo]::InvariantCulture).AddDays(-1).ToString('R',[Globalization.CultureInfo]::InvariantCulture)
        $r = Invoke-PKITestHttp -Machine $ComputerName -HeaderName 'If-Modified-Since' -HeaderValue $older
        ((Test-PKIHttpBody -Response $r) -and $r.ETag -ceq $state.Get.ETag -and $r.LastModified -eq $state.Get.LastModified)
    }
    Invoke-TestCase -Id PKIL-022 -Description 'Restricted HTTP methods' -Test {
        $valid = $state.Before.Verbs -eq $true
        foreach ($method in @('POST','PUT','DELETE')) {
            $r = Invoke-PKITestHttp -Machine $ComputerName -Method $method -Probe
            if ($r.Status -ne 404) { $valid = $false }
        }
        $probeAbsent = Invoke-LabCommand -ComputerName $ComputerName -ActivityName 'Verify method probe absent' -Variable (Get-Variable -Name physicalPath,testId) -ScriptBlock {
            -not (Test-Path -LiteralPath (Join-Path -Path $physicalPath -ChildPath "ale-method-$testId.txt"))
        } -PassThru -ErrorAction Stop
        ($valid -and $probeAbsent -eq $true)
    }
    Invoke-TestCase -Id PKIL-023 -Description 'Independent client accessibility' -Test {
        $r = Invoke-PKITestHttp -Machine $ClientComputerName
        ((Test-PKIHttpBody -Response $r) -and $r.ETag -ceq $state.Get.ETag -and $r.LastModified -eq $state.Get.LastModified)
    }
    Invoke-TestCase -Id PKIL-024 -Description 'Repeated deployment' -Test {
        $valid = $true
        foreach ($iteration in 1..2) {
            Write-Verbose "Repeated deployment $iteration"
            $r = @(Install-ALEPKIPublicationPoint @deploymentParameters -ErrorAction Stop 2>&1)
            if ($r.Count -ne 1 -or $r[0] -is [Management.Automation.ErrorRecord] -or $r[0].Action -ne 'Unchanged' -or $r[0].Validated -ne $true) { $valid = $false }
        }
        $valid
    }
    Invoke-TestCase -Id PKIL-025 -Description 'Configuration and beacon preservation' -Test {
        $after = Get-PKITestSnapshot
        $valid = $true
        foreach ($property in @('Features','Services','Directories','Pool','Website','Mime','Cache','Anonymous','Browse','Verbs','Escaping','Logging','Beacon','BeaconHash','BeaconModified','SiteId','LogFields','LogDirectory','LogLocalTime')) {
            if ($after.$property -cne $state.Before.$property) { $valid = $false }
        }
        $r = Invoke-PKITestHttp -Machine $ComputerName
        ($valid -and (Test-PKIHttpBody -Response $r) -and $r.ETag -ceq $state.Get.ETag -and $r.LastModified -eq $state.Get.LastModified)
    }
}
catch { $executionError = $_.Exception.Message }
finally { $cleanupResult = Remove-PKITestResource }
Write-Output "`n=== PKI Lifecycle Test Results ==="
$results | Format-Table Id,Description,Status,DurationMs,Message -AutoSize -Wrap
Write-Output "`n=== IIS Cleanup Validation ==="
$cleanupResult.IisCleanup | Format-List
Write-Output "`n=== DNS Cleanup Validation ==="
$cleanupResult.DnsCleanup | Format-List
$passedCount = @($results | Where-Object Status -eq PASS).Count
$failedCount = @($results | Where-Object Status -eq FAIL).Count
$validated = ($results.Count -eq 25 -and $passedCount -eq 25 -and $cleanupResult.Validated -and -not $executionError)
Write-Output "`n=== PKI Lifecycle Summary ==="
[PSCustomObject]@{ExpectedTestCount=25;TestCount=$results.Count;PassedCount=$passedCount;FailedCount=$failedCount;NotExecutedCount=(25-$results.Count);ExecutionError=$executionError;CleanupErrors=($cleanupResult.Errors -join '; ');CleanupValid=$cleanupResult.Validated;Validated=$validated} | Format-List
if (-not $validated) { throw 'PKI lifecycle regression validation failed.' }
