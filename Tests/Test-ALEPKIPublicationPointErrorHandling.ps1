#Requires -Version 7.3

<#
.SYNOPSIS
    Executes error-handling regression tests for Install-ALEPKIPublicationPoint.
.DESCRIPTION
    Executes 27 error-handling regression tests using temporary PKI infrastructure.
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
    .\Test-ALEPKIPublicationPointErrorHandling.ps1 -ComputerName 'LAB-SRV-03' -DnsServer 'LAB-DC-02' -ZoneName 'dev.corp.michaelwaterman.nl' -ClientComputerName 'LAB-SRV-02' -AllowInfrastructureChanges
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

Write-Output "`n=== PKI Error Handling Test Configuration ==="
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
if (-not $preflightValid) { throw 'PKI error-handling test preflight validation failed.' }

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


# Capture terminating and non-terminating errors without accepting a success result.
function Test-ExpectedError {
    param ([hashtable]$Parameters, [string]$ExpectedMessage)
    $output = @()
    try { $output = @(Install-ALEPKIPublicationPoint @Parameters -ErrorAction Stop 2>&1) }
    catch { $output += $_ }
    $errors = @($output | Where-Object { $_ -is [Management.Automation.ErrorRecord] })
    if (@($output | Where-Object { $_ -isnot [Management.Automation.ErrorRecord] -and $_.Validated -eq $true }).Count) { throw 'Unexpected successful result.' }
    if ($errors.Count -ne 1) { throw "Expected one error, received $($errors.Count): $output" }
    if ($errors[0].Exception.Message -notmatch $ExpectedMessage) { throw "Unexpected error: $($errors[0].Exception.Message)" }
    return $true
}

# Modify only the isolated test site; verify the conflict before and after invocation.
function Invoke-PKIConflictFixture {
    param ([string]$Scenario, [string]$Operation)
    Invoke-LabCommand -ComputerName $ComputerName -ActivityName "$Operation PKI conflict $Scenario" `
        -Variable (Get-Variable -Name Scenario, Operation, siteName, physicalPath, hostName, port, testId) -ScriptBlock {
        $ErrorActionPreference = 'Stop'
        Import-Module WebAdministration -ErrorAction Stop
        $site = "IIS:\Sites\$siteName"
        $pool = "IIS:\AppPools\$siteName"
        $other = "$siteName Other"
        $otherPool = "$siteName Other Pool"
        $beacon = Join-Path $physicalPath beacon.txt
        $mime = @{PSPath='IIS:\';Location=$siteName;Filter='system.webServer/staticContent'}
        $anon = @{PSPath='IIS:\';Location=$siteName;Filter='system.webServer/security/authentication/anonymousAuthentication'}
        $verbs = @{PSPath='IIS:\';Location=$siteName;Filter='system.webServer/security/requestFiltering/verbs'}
        $binding = '*:{0}:{1}' -f $port,$hostName
        if ($testId -notmatch '^[a-f0-9]{12}$' -or $siteName -cne "ALE PKI Test $testId" -or $physicalPath -cne "C:\inetpub\ale-test-$testId-pki") { throw 'Unsafe fixture names.' }
        switch ($Scenario) {
            'Pool' {
                if ($Operation -eq 'Set') { Set-ItemProperty $pool -Name managedRuntimeVersion -Value 'v4.0' }
                if ($Operation -eq 'Reset') { Set-ItemProperty $pool -Name managedRuntimeVersion -Value '' }
                $present = (Get-Item $pool).managedRuntimeVersion -eq 'v4.0'
            }
            'PoolUsed' {
                if ($Operation -eq 'Set') { if (Test-Path "IIS:\Sites\$other") { throw 'Fixture already exists.' }; New-Website -Name $other -PhysicalPath $physicalPath -ApplicationPool $siteName -Port $port -HostHeader "other-$hostName" | Out-Null }
                if ($Operation -eq 'Reset' -and (Test-Path "IIS:\Sites\$other")) { Remove-Website -Name $other }
                $present = (Test-Path "IIS:\Sites\$other") -and (Get-Website -Name $other).applicationPool -eq $siteName
            }
            'BindingConflict' {
                $alternateHost = "alternate-$hostName"
                $alternateBinding = '*:{0}:{1}' -f $port,$alternateHost
                if ($Operation -eq 'Set') {
                    if ((Test-Path "IIS:\Sites\$other") -or (Test-Path "IIS:\AppPools\$otherPool")) { throw 'Fixture already exists.' }
                    if (@(Get-WebBinding -Protocol http | Where-Object bindingInformation -eq $alternateBinding).Count) { throw 'Alternate binding already exists.' }
                    Stop-Website -Name $siteName
                    New-WebBinding -Name $siteName -Protocol http -Port $port -HostHeader $alternateHost
                    Remove-WebBinding -Name $siteName -Protocol http -Port $port -HostHeader $hostName
                    New-WebAppPool -Name $otherPool | Out-Null
                    New-Website -Name $other -PhysicalPath $physicalPath -ApplicationPool $otherPool -Port $port -HostHeader $hostName | Out-Null
                }
                if ($Operation -eq 'Reset') {
                    if (Test-Path "IIS:\Sites\$other") { Remove-Website -Name $other }
                    if (Test-Path "IIS:\AppPools\$otherPool") { Remove-WebAppPool -Name $otherPool }
                    if (-not @(Get-WebBinding -Name $siteName | Where-Object bindingInformation -eq $binding).Count) { New-WebBinding -Name $siteName -Protocol http -Port $port -HostHeader $hostName }
                    if (@(Get-WebBinding -Name $siteName | Where-Object bindingInformation -eq $alternateBinding).Count) { Remove-WebBinding -Name $siteName -Protocol http -Port $port -HostHeader $alternateHost }
                    if ((Get-WebsiteState -Name $siteName).Value -ne 'Started') { Start-Website -Name $siteName }
                    $restored = @(Get-WebBinding -Name $siteName)
                    if ($restored.Count -ne 1 -or $restored[0].protocol -ne 'http' -or $restored[0].bindingInformation -ne $binding -or (Get-WebsiteState -Name $siteName).Value -ne 'Started' -or (Test-Path "IIS:\Sites\$other") -or (Test-Path "IIS:\AppPools\$otherPool")) { throw 'Original website binding or state was not restored.' }
                }
                $present = (Test-Path "IIS:\Sites\$other") -and @(Get-WebBinding -Name $other | Where-Object bindingInformation -eq $binding).Count -eq 1 -and @(Get-WebBinding -Name $siteName | Where-Object bindingInformation -eq $alternateBinding).Count -eq 1 -and @(Get-WebBinding -Name $siteName | Where-Object bindingInformation -eq $binding).Count -eq 0
            }
            'Path' {
                $alternate = Join-Path $physicalPath crl
                if ($Operation -eq 'Set') { Set-ItemProperty $site -Name physicalPath -Value $alternate }
                if ($Operation -eq 'Reset') { Set-ItemProperty $site -Name physicalPath -Value $physicalPath }
                $present = (Get-Website -Name $siteName).physicalPath -eq $alternate
            }
            'SitePool' {
                if ($Operation -eq 'Set') { if (Test-Path "IIS:\AppPools\$otherPool") { throw 'Fixture already exists.' }; New-WebAppPool -Name $otherPool | Out-Null; Set-ItemProperty $site -Name applicationPool -Value $otherPool }
                if ($Operation -eq 'Reset') { Set-ItemProperty $site -Name applicationPool -Value $siteName; if (Test-Path "IIS:\AppPools\$otherPool") { Remove-WebAppPool -Name $otherPool } }
                $present = (Get-Website -Name $siteName).applicationPool -eq $otherPool
            }
            'SiteBinding' {
                if ($Operation -eq 'Set') { New-WebBinding -Name $siteName -Protocol http -Port $port -HostHeader "extra-$hostName" }
                if ($Operation -eq 'Reset') { if (@(Get-WebBinding -Name $siteName | Where-Object bindingInformation -eq "*:${port}:extra-$hostName").Count) { Remove-WebBinding -Name $siteName -Protocol http -Port $port -HostHeader "extra-$hostName" } }
                $present = @(Get-WebBinding -Name $siteName | Where-Object bindingInformation -eq "*:${port}:extra-$hostName").Count -eq 1
            }
            'Mime' {
                $filter = "system.webServer/staticContent/mimeMap[@fileExtension='.crl']"
                if ($Operation -eq 'Set') { Set-WebConfigurationProperty -PSPath 'IIS:\' -Location $siteName -Filter $filter -Name mimeType -Value 'application/octet-stream' }
                if ($Operation -eq 'Reset') { Set-WebConfigurationProperty -PSPath 'IIS:\' -Location $siteName -Filter $filter -Name mimeType -Value 'application/pkix-crl' }
                $present = @(Get-WebConfigurationProperty @mime -Name collection | Where-Object { $_.fileExtension -eq '.crl' -and $_.mimeType -eq 'application/octet-stream' }).Count -eq 1
            }
            'Anonymous' {
                if ($Operation -eq 'Set') { Set-WebConfigurationProperty @anon -Name userName -Value '' }
                if ($Operation -eq 'Reset') { Set-WebConfigurationProperty @anon -Name userName -Value 'IUSR' }
                $present = [string](Get-WebConfigurationProperty @anon -Name '.').userName -eq ''
            }
            'AllowedVerb' {
                if ($Operation -eq 'Set') { Add-WebConfigurationProperty @verbs -Name collection -Value @{verb='POST';allowed=$true} }
                if ($Operation -eq 'Reset') { if (@((Get-WebConfigurationProperty @verbs -Name '.').Collection | Where-Object verb -eq POST).Count) { Remove-WebConfigurationProperty @verbs -Name collection -AtElement @{verb='POST'} } }
                $present = @((Get-WebConfigurationProperty @verbs -Name '.').Collection | Where-Object { $_.verb -eq 'POST' -and $_.allowed }).Count -eq 1
            }
            'DeniedVerb' {
                $filter = "system.webServer/security/requestFiltering/verbs/add[@verb='GET']"
                if ($Operation -eq 'Set') { Set-WebConfigurationProperty -PSPath 'IIS:\' -Location $siteName -Filter $filter -Name allowed -Value $false }
                if ($Operation -eq 'Reset') { Set-WebConfigurationProperty -PSPath 'IIS:\' -Location $siteName -Filter $filter -Name allowed -Value $true }
                $present = @((Get-WebConfigurationProperty @verbs -Name '.').Collection | Where-Object { $_.verb -eq 'GET' -and -not $_.allowed }).Count -eq 1
            }
            'BeaconDirectory' {
                if ($Operation -eq 'Set') { Remove-Item -LiteralPath $beacon; New-Item -Path $beacon -ItemType Directory | Out-Null }
                if ($Operation -eq 'Reset') { if (Test-Path -LiteralPath $beacon -PathType Container) { if (@(Get-ChildItem -LiteralPath $beacon -Force).Count) { throw 'Unexpected beacon directory content.' }; Remove-Item -LiteralPath $beacon }; [IO.File]::WriteAllText($beacon,'PKI Publication Point',[Text.Encoding]::ASCII) }
                $present = Test-Path -LiteralPath $beacon -PathType Container
            }
            'BeaconContent' {
                if ($Operation -eq 'Set') { [IO.File]::WriteAllText($beacon,'Unexpected test content',[Text.Encoding]::ASCII) }
                if ($Operation -eq 'Reset') { [IO.File]::WriteAllText($beacon,'PKI Publication Point',[Text.Encoding]::ASCII) }
                $present = [IO.File]::ReadAllText($beacon) -ceq 'Unexpected test content'
            }
            default { throw 'Unknown fixture.' }
        }
        [PSCustomObject]@{Present=[bool]$present;Validated=($present -eq ($Operation -ne 'Reset'))}
    } -PassThru -ErrorAction Stop
}
function Test-PKIConflict {
    param ([string]$Scenario,[string]$ExpectedMessage)
    try {
        $fixture = Invoke-PKIConflictFixture -Scenario $Scenario -Operation Set
        if (-not $fixture.Validated) { throw 'Conflict fixture setup failed.' }
        $ok = Test-ExpectedError -Parameters $deploymentParameters -ExpectedMessage $ExpectedMessage
        $preserved = Invoke-PKIConflictFixture -Scenario $Scenario -Operation Inspect
        return ($ok -and $preserved.Validated)
    }
    finally {
        $state.FixtureResetFailed = $true
        $reset = Invoke-PKIConflictFixture -Scenario $Scenario -Operation Reset
        if (-not $reset.Validated) { throw 'Conflict fixture reset failed.' }
        $state.FixtureResetFailed = $false
    }
}
$deploymentParameters = @{ComputerName=$ComputerName;HostName=$hostName;SiteName=$siteName;PhysicalPath=$physicalPath;Port=$port}
$state = @{FixtureResetFailed=$false}
$executionError = $null
try {
    $cases = @(
        @('001','Empty ComputerName','ComputerName','','empty|null'),
        @('002','Unknown lab machine','ComputerName',"ALE-Unknown-$testId",'not found|does not exist|not.*lab|unknown'),
        @('003','Empty HostName','HostName','','valid fully qualified DNS name'),
        @('004','Invalid FQDN','HostName','invalid','valid fully qualified DNS name'),
        @('005','IP address as HostName','HostName','192.0.2.1','valid fully qualified DNS name'),
        @('006','Trailing dot','HostName',"${hostName}.",'valid fully qualified DNS name'),
        @('007','Empty SiteName','SiteName','','empty|null'),
        @('008','Empty PhysicalPath','PhysicalPath','','absolute local Windows path'),
        @('009','Relative path','PhysicalPath','relative\pki','absolute local Windows path'),
        @('010','UNC path','PhysicalPath','\\server\share','absolute local Windows path'),
        @('011','Port below range','Port',0,'range|greater than or equal'),
        @('012','Port above range','Port',65536,'range|less than or equal')
    )
    foreach ($case in $cases) {
        Invoke-TestCase -Id "PKIE-$($case[0])" -Description $case[1] -Test {
            $parameters = $deploymentParameters.Clone(); $parameters[$case[2]] = $case[3]
            if ($case[0] -eq '002') {
                # AutomatedLab may reject an unknown machine through its information stream.
                $actual = @()
                try { $actual = @(Install-ALEPKIPublicationPoint @parameters -ErrorAction Stop *>&1) }
                catch { $actual += $_ }
                $streamText = $actual | Out-String -Width 4096
                Write-Information -MessageData ('Unknown machine streams: ' + $streamText) -InformationAction Continue
                $unexpected = @($actual | Where-Object { $_ -isnot [Management.Automation.ErrorRecord] -and $_ -isnot [Management.Automation.InformationRecord] -and $_ -isnot [Management.Automation.WarningRecord] -and $_ -isnot [Management.Automation.VerboseRecord] -and $_ -isnot [Management.Automation.DebugRecord] })
                if ($unexpected.Count -gt 0) { throw 'Unexpected success-stream output for unknown machine.' }
                $expected = 'specified machines \(' + [regex]::Escape([string]$case[3]) + '\) could not be found in the lab'
                if ($streamText -notmatch $expected) { throw 'Expected AutomatedLab unknown-machine rejection not received.' }
                $true
            } else {
                Test-ExpectedError -Parameters $parameters -ExpectedMessage $case[4]
            }
        }
    }
    Invoke-TestCase -Id PKIE-013 -Description 'Publication path exists as file' -Test {
        try {
            $fixture = Invoke-LabCommand -ComputerName $ComputerName -ActivityName 'Create path conflict' -Variable (Get-Variable -Name physicalPath) -ScriptBlock {
                if (Test-Path -LiteralPath $physicalPath) { throw 'Fixture already exists.' }
                [IO.File]::WriteAllText($physicalPath,'ALE path conflict'); $true
            } -PassThru -ErrorAction Stop
            if ($fixture -ne $true) { throw 'Path fixture failed.' }
            $ok = Test-ExpectedError -Parameters $deploymentParameters -ExpectedMessage 'Publication path is not a directory'
            $preserved = Invoke-LabCommand -ComputerName $ComputerName -ActivityName 'Inspect path conflict' -Variable (Get-Variable -Name physicalPath) -ScriptBlock { (Test-Path -LiteralPath $physicalPath -PathType Leaf) -and [IO.File]::ReadAllText($physicalPath) -ceq 'ALE path conflict' } -PassThru -ErrorAction Stop
            ($ok -and $preserved -eq $true)
        } finally {
            Invoke-LabCommand -ComputerName $ComputerName -ActivityName 'Remove path conflict' -Variable (Get-Variable -Name physicalPath) -ScriptBlock { if ((Test-Path -LiteralPath $physicalPath -PathType Leaf) -and [IO.File]::ReadAllText($physicalPath) -ceq 'ALE path conflict') { Remove-Item -LiteralPath $physicalPath -ErrorAction Stop } } -ErrorAction Stop | Out-Null
        }
    }
    # Run DNS failure and recovery before any successful HTTP retrieval.
    # The recovery deployment becomes the baseline for the conflict tests.
    Invoke-TestCase -Id PKIE-026 -Description 'DNS failure' -Test {
        # No successful HTTP request has been made to this unique hostname.
        $absent = Invoke-LabCommand -ComputerName $DnsServer -ActivityName 'Verify unpublished DNS name' -Variable (Get-Variable -Name ZoneName,recordName) -ScriptBlock {
            $ErrorActionPreference = 'Stop'
            @(Get-DnsServerResourceRecord -ZoneName $ZoneName -ErrorAction Stop | Where-Object HostName -eq $recordName).Count -eq 0
        } -PassThru -ErrorAction Stop
        if ($absent -ne $true) { throw 'DNS name must be unpublished before first deployment.' }
        $diagnostics = Invoke-LabCommand -ComputerName $ComputerName -ActivityName 'Verify DNS failure' -Variable (Get-Variable -Name hostName,beaconUri) -ScriptBlock {
            Clear-DnsClientCache
            $dnsResults = @(
                foreach ($type in @('A','AAAA')) {
                    try { Resolve-DnsName -Name $hostName -Type $type -DnsOnly -NoHostsFile -ErrorAction Stop | Select-Object Name,Type,IPAddress }
                    catch { [PSCustomObject]@{Type=$type;Error=$_.Exception.Message} }
                }
            )
            $addresses = @(); $resolverError = $null
            try { $addresses = @([System.Net.Dns]::GetHostAddresses($hostName) | ForEach-Object IPAddressToString) }
            catch { $resolverError = $_.Exception.ToString() }
            Add-Type -AssemblyName System.Net.Http
            $handler = [System.Net.Http.HttpClientHandler]::new()
            $handler.UseProxy = $false; $handler.AllowAutoRedirect = $false
            $handler.UseDefaultCredentials = $false; $handler.UseCookies = $false
            $client = [System.Net.Http.HttpClient]::new($handler)
            $client.Timeout = [TimeSpan]::FromSeconds(10)
            $status = $null; $httpError = $null
            try { $response = $client.GetAsync($beaconUri).GetAwaiter().GetResult(); try { $status = [int]$response.StatusCode } finally { $response.Dispose() } }
            catch { $httpError = $_.Exception.ToString() }
            finally { $client.Dispose() }
            [PSCustomObject]@{DnsResults=$dnsResults;DotNetAddresses=$addresses;ResolverError=$resolverError;HttpStatus=$status;HttpError=$httpError}
        } -PassThru -ErrorAction Stop
        Write-Information -MessageData ($diagnostics | ConvertTo-Json -Depth 6) -InformationAction Continue
        if (@($diagnostics).Count -ne 1 -or @($diagnostics.DotNetAddresses).Count -gt 0 -or $null -ne $diagnostics.HttpStatus -or -not $diagnostics.ResolverError -or -not $diagnostics.HttpError) { throw 'DNS failure fixture not independently confirmed.' }
        $actual = @()
        try { $actual = @(Install-ALEPKIPublicationPoint @deploymentParameters -ErrorAction Stop 2>&1) }
        catch { $actual += $_ }
        Write-Information -MessageData ($actual | Format-List * -Force | Out-String) -InformationAction Continue
        if (@($actual | Where-Object { $_.Validated -eq $true }).Count) { throw 'Unexpected successful result.' }
        $errors = @($actual | Where-Object { $_ -is [Management.Automation.ErrorRecord] })
        if ($errors.Count -ne 1 -or $errors[0].Exception.Message -notmatch 'HTTP request to .* failed') { throw 'Expected HTTP failure ErrorRecord not received.' }
        $true
    }
    Invoke-TestCase -Id PKIE-027 -Description 'DNS recovery and unchanged deployment' -Test {
        $null = Add-ALEDnsRecord -ComputerName $DnsServer -ZoneName $ZoneName -Name $recordName -RecordType A -IPv4Address $address -ErrorAction Stop
        $resolved = Invoke-LabCommand -ComputerName $ComputerName -ActivityName 'Verify DNS recovery' -Variable (Get-Variable -Name hostName,address) -ScriptBlock {
            Clear-DnsClientCache
            @(Resolve-DnsName -Name $hostName -Type A -DnsOnly -NoHostsFile -ErrorAction Stop | Where-Object IPAddress -eq ([string]$address)).Count -gt 0
        } -PassThru -ErrorAction Stop
        $result = @(Install-ALEPKIPublicationPoint @deploymentParameters -ErrorAction Stop 2>&1)
        ($resolved -eq $true -and $result.Count -eq 1 -and $result[0].Validated -eq $true -and $result[0].Action -eq 'Unchanged')
    }
    if (@($results | Where-Object { $_.Id -eq 'PKIE-027' -and $_.Status -eq 'PASS' }).Count -ne 1) {
        throw 'Stopping because DNS recovery did not establish the baseline fixture.'
    }
    $conflicts = @(
        @('014','Conflicting application pool','Pool','conflicting configuration'),
        @('015','Pool used by another website','PoolUsed','already used by website'),
        @('016','Conflicting HTTP binding','BindingConflict','conflicts with website'),
        @('017','Conflicting website physical path','Path','conflicting physical path'),
        @('018','Conflicting website pool','SitePool','conflicting application pool'),
        @('019','Conflicting website binding configuration','SiteBinding','conflicting HTTP binding configuration'),
        @('020','Conflicting MIME mapping','Mime','Conflicting MIME type mapping'),
        @('021','Unexpected anonymous identity','Anonymous','Unexpected anonymous authentication identity'),
        @('022','Unexpected allowed verb','AllowedVerb','Unexpected allowed HTTP verb'),
        @('023','Required verb explicitly denied','DeniedVerb','explicitly denied'),
        @('024','Beacon exists as directory','BeaconDirectory','exists but is not a file'),
        @('025','Unexpected beacon content','BeaconContent','Existing content will not be overwritten')
    )
    foreach ($case in $conflicts) {
        Invoke-TestCase -Id "PKIE-$($case[0])" -Description $case[1] -Test { Test-PKIConflict -Scenario $case[2] -ExpectedMessage $case[3] }
        if ($state.FixtureResetFailed) { throw 'Stopping after fixture reset failure.' }
    }
}
catch { $executionError = $_.Exception.Message }
finally { $cleanupResult = Remove-PKITestResource }
Write-Output "`n=== PKI Error Handling Test Results ==="
$results | Sort-Object Id | Format-Table Id,Description,Status,DurationMs,Message -AutoSize -Wrap
Write-Output "`n=== IIS Cleanup Validation ==="
$cleanupResult.IisCleanup | Format-List
Write-Output "`n=== DNS Cleanup Validation ==="
$cleanupResult.DnsCleanup | Format-List
$passedCount = @($results | Where-Object Status -eq PASS).Count
$failedCount = @($results | Where-Object Status -eq FAIL).Count
$validated = ($results.Count -eq 27 -and $passedCount -eq 27 -and $cleanupResult.Validated -and -not $executionError)
Write-Output "`n=== PKI Error Handling Summary ==="
[PSCustomObject]@{ExpectedTestCount=27;TestCount=$results.Count;PassedCount=$passedCount;FailedCount=$failedCount;NotExecutedCount=(27-$results.Count);ExecutionError=$executionError;CleanupErrors=($cleanupResult.Errors -join '; ');CleanupValid=$cleanupResult.Validated;Validated=$validated} | Format-List
if (-not $validated) { throw 'PKI error-handling regression validation failed.' }
