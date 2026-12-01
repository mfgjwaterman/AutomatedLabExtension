function Install-ALEPKIPublicationPoint {

        <#
    .SYNOPSIS
        Installs and configures an IIS-based PKI publication point
        on an AutomatedLab machine.

    .DESCRIPTION
        Installs and configures the Internet Information Services (IIS)
        infrastructure required to host a Public Key Infrastructure (PKI)
        publication point.

        The function prepares dedicated publication directories for
        Certificate Revocation Lists (CRLs), Authority Information
        Access (AIA) certificates, and Certification Practice Statement
        (CPS) documents.

        The function performs the following operations:

        - Installs the required IIS role services.
        - Ensures that the required Windows services are running.
        - Creates the publication directory structure.
        - Configures a dedicated IIS application pool.
        - Configures a dedicated HTTP website and hostname binding.
        - Configures the required MIME type mappings.
        - Configures HTTP cache revalidation and ETag support.
        - Enables anonymous authentication.
        - Disables directory browsing.
        - Restricts HTTP request methods to GET and HEAD.
        - Enables double escaping for the CRL directory only.
        - Configures W3C logging with the required log fields.
        - Creates and validates a publication beacon file.
        - Performs HTTP-based validation of the publication point.

        The function is designed to be idempotent. Existing compliant
        configuration is retained, and configuration changes are applied
        only where required.

        Conflicting website bindings and unexpected beacon file content
        are not silently overwritten.

        The function returns an operational result object containing
        the publication point configuration, the action performed,
        and the overall validation result.

    .PARAMETER ComputerName
        Specifies the name of the target AutomatedLab machine on which
        the PKI publication point will be installed.

        This parameter is mandatory.

    .PARAMETER HostName
        Specifies the fully qualified DNS name used for the IIS website
        binding and HTTP validation.

        The hostname must resolve to the intended publication point
        from the target machine.

        This parameter is mandatory.

    .PARAMETER SiteName
        Specifies the name of the dedicated IIS website.

        The default value is 'PKI Publication Point'.

    .PARAMETER PhysicalPath
        Specifies the absolute local Windows path used as the root
        directory of the PKI publication point.

        The function creates the crl, aia, and cps subdirectories
        beneath this location.

        The default value is 'C:\inetpub\pki'.

    .PARAMETER Port
        Specifies the TCP port used by the HTTP website binding.

        Valid values range from 1 through 65535.

        The default value is 80.

    .EXAMPLE
        Install-ALEPKIPublicationPoint `
            -ComputerName 'LAB-SRV-03' `
            -HostName 'pki.dev.corp.michaelwaterman.nl'

        Installs and validates a PKI publication point using the
        default website name, physical path, and HTTP port.

    .EXAMPLE
        Install-ALEPKIPublicationPoint `
            -ComputerName 'LAB-SRV-03' `
            -HostName 'pki.dev.corp.michaelwaterman.nl' `
            -SiteName 'Custom PKI Publication Point' `
            -PhysicalPath 'D:\PKI\Publication' `
            -Port 8080

        Installs and validates a PKI publication point using a custom
        website name, publication directory, and HTTP port.

    .EXAMPLE
        $result = Install-ALEPKIPublicationPoint `
            -ComputerName 'LAB-SRV-03' `
            -HostName 'pki.dev.corp.michaelwaterman.nl'

        $result | Format-List

        Installs or validates the PKI publication point and displays
        the returned operational result.

    .INPUTS
        None.

    .OUTPUTS
        System.Management.Automation.PSCustomObject

        The function returns an object containing the following
        operational properties:

        ComputerName
        HostName
        SiteName
        PhysicalPath
        Port
        ApplicationPoolName
        WebsiteBinding
        WebsiteState
        BeaconUri
        HttpStatusCode
        HttpResponseTimeMs
        Action
        Validated

    .NOTES
        Module: AutomatedLabExtension

        The target machine must be a Windows Server machine supported
        by AutomatedLab and accessible through the lab's remote
        execution infrastructure.

        DNS resolution must be configured before executing this
        function. The function does not create or modify DNS records.

        The function prepares the publication infrastructure but does
        not publish CA certificates, CRLs, or CPS documents.

        HTTP validation is performed from the target machine.
        Reachability from other machines must be validated separately.

        If installation of the required IIS role services requires
        a restart, the function stops rather than automatically
        restarting the target machine.

        The publication point uses HTTP and is intended for hosting
        publicly retrievable PKI publication information.
    #>

    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute(
        'PSReviewUnusedParameter',
        'HostName',
        Justification = 'Passed to the remote script block through Get-Variable and Invoke-ALELabCommand.'
    )]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute(
        'PSReviewUnusedParameter',
        'SiteName',
        Justification = 'Passed to the remote script block through Get-Variable and Invoke-ALELabCommand.'
    )]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute(
        'PSReviewUnusedParameter',
        'PhysicalPath',
        Justification = 'Passed to the remote script block through Get-Variable and Invoke-ALELabCommand.'
    )]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute(
        'PSReviewUnusedParameter',
        'Port',
        Justification = 'Passed to the remote script block through Get-Variable and Invoke-ALELabCommand.'
    )]
    param (

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$ComputerName,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [ValidateScript({
            if (
                [System.Uri]::CheckHostName($_) -ne
                [System.UriHostNameType]::Dns -or
                $_ -notmatch '\.' -or
                $_.EndsWith('.')
            ) {
                throw 'HostName must be a valid fully qualified DNS name.'
            }

            $true
        })]
        [string]$HostName,

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$SiteName = 'PKI Publication Point',

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [ValidateScript({
            if ($_ -notmatch '^[A-Za-z]:\\') {
                throw 'PhysicalPath must be an absolute local Windows path.'
            }

            $true
        })]
        [string]$PhysicalPath = 'C:\inetpub\pki',

        [Parameter()]
        [ValidateRange(1, 65535)]
        [int]$Port = 80
    )

    Invoke-ALELabCommand `
        -ComputerName $ComputerName `
        -ActivityName 'Install PKI publication infrastructure' `
        -Variable (Get-Variable -Name HostName, SiteName, PhysicalPath, Port) `
        -ScriptBlock {

            $ErrorActionPreference = 'Stop'

            Import-Module ServerManager -ErrorAction Stop

            # Define the required IIS role services.
            $requiredFeatures = @(
                'Web-Server'
                'Web-Static-Content'
                'Web-Http-Errors'
                'Web-Http-Logging'
                'Web-Filtering'
                'Web-Scripting-Tools'
            )

            # Determine which required features are missing.
            $missingFeatures = @(
                Get-WindowsFeature -Name $requiredFeatures |
                    Where-Object { -not $_.Installed } |
                    ForEach-Object { $_.Name }
            )

            $changed = $false

            # Install only missing IIS role services.
            if ($missingFeatures.Count -gt 0) {

                $installation = Install-WindowsFeature `
                    -Name $missingFeatures `
                    -ErrorAction Stop

                if (-not $installation.Success) {
                    throw 'IIS feature installation failed.'
                }

                if ([string]$installation.RestartNeeded -ne 'No') {
                    throw 'IIS installation requires a restart before continuing.'
                }

                $changed = $true
            }

            # Independently validate the installed features.
            $installedFeatures = @(
                Get-WindowsFeature -Name $requiredFeatures |
                    Where-Object { $_.Installed }
            )

            $iisInstalled = (
                $installedFeatures.Count -eq
                $requiredFeatures.Count
            )

            if (-not $iisInstalled) {
                throw 'One or more required IIS features are missing.'
            }

            # Verify IIS management functionality.
            Import-Module WebAdministration -ErrorAction Stop

            # Ensure the required IIS services are running.
            foreach ($serviceName in @('WAS', 'W3SVC')) {

                $service = Get-Service `
                    -Name $serviceName `
                    -ErrorAction Stop

                if ($service.Status -ne 'Running') {

                    Start-Service `
                        -Name $serviceName `
                        -ErrorAction Stop

                    $changed = $true
                }
            }

            # Validate the resulting service state.
            $w3svc = Get-Service -Name 'W3SVC'
            $was = Get-Service -Name 'WAS'

            $servicesValid = (
                $w3svc.Status -eq 'Running' -and
                $was.Status -eq 'Running'
            )

            if (-not $servicesValid) {
                throw 'Required IIS services are not running.'
            }

            # Define the required publication directories.
            $publicationDirectories = @(
                $PhysicalPath
                (Join-Path $PhysicalPath 'crl')
                (Join-Path $PhysicalPath 'aia')
                (Join-Path $PhysicalPath 'cps')
            )

            $createdDirectoryCount = 0

            # Validate existing paths before creating directories.
            foreach ($directory in $publicationDirectories) {

                if (
                    (Test-Path -LiteralPath $directory) -and
                    -not (Test-Path -LiteralPath $directory -PathType Container)
                ) {
                    throw "Publication path is not a directory: '$directory'."
                }
            }

            # Create only missing publication directories.
            foreach ($directory in $publicationDirectories) {

                if (-not (Test-Path -LiteralPath $directory -PathType Container)) {

                    $null = New-Item `
                        -Path $directory `
                        -ItemType Directory `
                        -ErrorAction Stop

                    $createdDirectoryCount++
                    $changed = $true
                }
            }

            # Independently validate the publication directories.
            $validatedDirectories = @(
                $publicationDirectories | Where-Object {
                    Test-Path -LiteralPath $_ -PathType Container
                }
            )

            $directoriesValid = (
                $validatedDirectories.Count -eq
                $publicationDirectories.Count
            )

            if (-not $directoriesValid) {
                throw 'One or more publication directories are missing.'
            }

            # Define the dedicated application pool.
            $poolName = $SiteName
            $poolPath = "IIS:\AppPools\$poolName"

            # Create the application pool if it does not exist.
            if (-not (Test-Path -LiteralPath $poolPath)) {

                $null = New-WebAppPool `
                    -Name $poolName `
                    -ErrorAction Stop

                Set-ItemProperty `
                    -LiteralPath $poolPath `
                    -Name 'managedRuntimeVersion' `
                    -Value '' `
                    -ErrorAction Stop

                Set-ItemProperty `
                    -LiteralPath $poolPath `
                    -Name 'managedPipelineMode' `
                    -Value 'Integrated' `
                    -ErrorAction Stop

                Set-ItemProperty `
                    -LiteralPath $poolPath `
                    -Name 'processModel.identityType' `
                    -Value 'ApplicationPoolIdentity' `
                    -ErrorAction Stop

                Set-ItemProperty `
                    -LiteralPath $poolPath `
                    -Name 'autoStart' `
                    -Value $true `
                    -ErrorAction Stop

                $changed = $true
            }

            # Retrieve and validate the application pool configuration.
            $pool = Get-Item -LiteralPath $poolPath

            $poolConfigurationValid = (
                [string]$pool.managedRuntimeVersion -eq '' -and
                [string]$pool.managedPipelineMode -eq 'Integrated' -and
                [string]$pool.processModel.identityType -eq 'ApplicationPoolIdentity' -and
                $pool.autoStart -eq $true
            )

            # Preserve existing application pools with conflicting settings.
            if (-not $poolConfigurationValid) {
                throw "Application pool '$poolName' has conflicting configuration."
            }

            # Ensure the application pool is running.
            $poolState = Get-WebAppPoolState -Name $poolName

            if ($poolState.Value -ne 'Started') {

                Start-WebAppPool `
                    -Name $poolName `
                    -ErrorAction Stop

                $changed = $true
            }

            # Independently validate the resulting application pool state.
            $poolState = Get-WebAppPoolState -Name $poolName

            $poolStateValid = $poolState.Value -eq 'Started'

            $poolValid = (
                $poolConfigurationValid -and
                $poolStateValid
            )

            if (-not $poolValid) {
                throw "Application pool '$poolName' validation failed."
            }

            # Define the required HTTP binding.
            $bindingInformation = '*:{0}:{1}' -f $Port, $HostName

            # Retrieve the existing IIS websites.
            $websites = @(Get-Website)

            $website = $websites | Where-Object {
                $_.Name -eq $SiteName
            }

            # Ensure the application pool is not used by other websites.
            foreach ($existingSite in $websites) {

                if (
                    $existingSite.Name -ne $SiteName -and
                    $existingSite.applicationPool -eq $poolName
                ) {
                    throw "Application pool '$poolName' is already used by website '$($existingSite.Name)'."
                }
            }

            # Ensure the application pool is not used by other applications.
            foreach ($existingSite in $websites) {

                $applications = @(
                    Get-WebApplication -Site $existingSite.Name
                )

                foreach ($application in $applications) {

                    if ($application.applicationPool -eq $poolName) {
                        throw "Application pool '$poolName' is already used by application '$($application.Path)' on website '$($existingSite.Name)'."
                    }
                }
            }

            # Check for conflicting HTTP bindings on other websites.
            foreach ($existingSite in $websites) {

                if ($existingSite.Name -eq $SiteName) {
                    continue
                }

                $existingBindings = @(
                    Get-WebBinding `
                        -Name $existingSite.Name `
                        -Protocol 'http'
                )

                foreach ($binding in $existingBindings) {

                    if (
                        $binding.bindingInformation -match
                        '^(.*):(\d+):(.*)$'
                    ) {

                        $existingPort = [int]$Matches[2]
                        $existingHostName = $Matches[3]

                        if (
                            $existingPort -eq $Port -and
                            $existingHostName -eq $HostName
                        ) {
                            throw "HTTP binding '$bindingInformation' conflicts with website '$($existingSite.Name)'."
                        }
                    }
                }
            }

            # Create the website if it does not exist.
            if ($null -eq $website) {

                $null = New-Website `
                    -Name $SiteName `
                    -PhysicalPath $PhysicalPath `
                    -ApplicationPool $poolName `
                    -IPAddress '*' `
                    -Port $Port `
                    -HostHeader $HostName `
                    -ErrorAction Stop

                $changed = $true
            }

            # Retrieve the resulting website configuration.
            $website = Get-Website -Name $SiteName

            $actualPhysicalPath = [Environment]::ExpandEnvironmentVariables(
                [string]$website.physicalPath
            )

            $expectedPhysicalPath = [System.IO.Path]::GetFullPath(
                $PhysicalPath
            ).TrimEnd('\')

            $actualPhysicalPath = [System.IO.Path]::GetFullPath(
                $actualPhysicalPath
            ).TrimEnd('\')

            $physicalPathValid = (
                $actualPhysicalPath -eq $expectedPhysicalPath
            )

            $websitePoolValid = (
                $website.applicationPool -eq $poolName
            )

            # Preserve existing websites with conflicting settings.
            if (-not $physicalPathValid) {
                throw "Website '$SiteName' has a conflicting physical path."
            }

            if (-not $websitePoolValid) {
                throw "Website '$SiteName' has a conflicting application pool."
            }

            # Validate the website binding.
            $websiteBindings = @(
                Get-WebBinding -Name $SiteName
            )

            $matchingBindings = @(
                $websiteBindings | Where-Object {
                    $_.protocol -eq 'http' -and
                    $_.bindingInformation -eq $bindingInformation
                }
            )

            $bindingValid = (
                $websiteBindings.Count -eq 1 -and
                $matchingBindings.Count -eq 1
            )

            if (-not $bindingValid) {
                throw "Website '$SiteName' has conflicting HTTP binding configuration."
            }

            # Ensure the website is running.
            if ($website.State -ne 'Started') {

                Start-Website `
                    -Name $SiteName `
                    -ErrorAction Stop

                $changed = $true
            }

            # Independently validate the resulting website state.
            $website = Get-Website -Name $SiteName

            $websiteStateValid = (
                $website.State -eq 'Started'
            )

            $websiteValid = (
                $physicalPathValid -and
                $websitePoolValid -and
                $bindingValid -and
                $websiteStateValid
            )

            if (-not $websiteValid) {
                throw "Website '$SiteName' validation failed."
            }

            # Define the required MIME type mappings.
            $requiredMimeTypes = [ordered]@{
                '.crl'  = 'application/pkix-crl'
                '.cer'  = 'application/pkix-cert'
                '.crt'  = 'application/x-x509-ca-cert'
                '.html' = 'text/html'
                '.txt'  = 'text/plain'
            }

            $mimeParameters = @{
                PSPath   = 'IIS:\'
                Location = $SiteName
                Filter   = 'system.webServer/staticContent'
            }

            $createdMimeTypeCount = 0

            # Retrieve the effective MIME type configuration.
            $existingMimeTypes = @(
                Get-WebConfigurationProperty @mimeParameters `
                    -Name 'collection'
            )

            # Check for conflicting mappings before making changes.
            foreach ($extension in $requiredMimeTypes.Keys) {

                $expectedMimeType = $requiredMimeTypes[$extension]

                $existingMappings = @(
                    $existingMimeTypes | Where-Object {
                        $_.fileExtension -eq $extension
                    }
                )

                if ($existingMappings.Count -gt 1) {
                    throw "Multiple MIME type mappings found for '$extension'."
                }

                if (
                    $existingMappings.Count -eq 1 -and
                    $existingMappings[0].mimeType -ne $expectedMimeType
                ) {
                    throw "Conflicting MIME type mapping for '$extension'. Expected '$expectedMimeType', found '$($existingMappings[0].mimeType)'."
                }
            }

            # Create only missing MIME type mappings.
            foreach ($extension in $requiredMimeTypes.Keys) {

                $existingMappings = @(
                    $existingMimeTypes | Where-Object {
                        $_.fileExtension -eq $extension
                    }
                )

                if ($existingMappings.Count -eq 0) {

                    Add-WebConfigurationProperty @mimeParameters `
                        -Name 'collection' `
                        -Value @{
                            fileExtension = $extension
                            mimeType      = $requiredMimeTypes[$extension]
                        } `
                        -ErrorAction Stop

                    $createdMimeTypeCount++
                    $changed = $true
                }
            }

            # Independently retrieve the resulting MIME type configuration.
            $configuredMimeTypes = @(
                Get-WebConfigurationProperty @mimeParameters `
                    -Name 'collection'
            )

            $validatedMimeTypeCount = 0

            foreach ($extension in $requiredMimeTypes.Keys) {

                $configuredMappings = @(
                    $configuredMimeTypes | Where-Object {
                        $_.fileExtension -eq $extension
                    }
                )

                if (
                    $configuredMappings.Count -eq 1 -and
                    $configuredMappings[0].mimeType -eq
                        $requiredMimeTypes[$extension]
                ) {
                    $validatedMimeTypeCount++
                }
            }

            $mimeTypesValid = (
                $validatedMimeTypeCount -eq $requiredMimeTypes.Count
            )

            if (-not $mimeTypesValid) {
                throw 'One or more required MIME type mappings failed validation.'
            }

            # Define the site-specific HTTP cache configuration.
            $cacheParameters = @{
                PSPath   = 'IIS:\'
                Location = $SiteName
                Filter   = 'system.webServer/staticContent/clientCache'
            }

            # Retrieve the effective cache configuration.
            $currentCache = Get-WebConfigurationProperty @cacheParameters `
                -Name '.' `
                -ErrorAction Stop

            $previousCacheControlMode = [string]$currentCache.cacheControlMode
            $previousSetEtag = [bool]$currentCache.setEtag

            # Require HTTP cache revalidation.
            if ($previousCacheControlMode -ne 'DisableCache') {

                Set-WebConfigurationProperty @cacheParameters `
                    -Name 'cacheControlMode' `
                    -Value 'DisableCache' `
                    -ErrorAction Stop

                $changed = $true
            }

            # Ensure ETag generation is enabled.
            if (-not $previousSetEtag) {

                Set-WebConfigurationProperty @cacheParameters `
                    -Name 'setEtag' `
                    -Value $true `
                    -ErrorAction Stop

                $changed = $true
            }

            # Independently retrieve the resulting cache configuration.
            $configuredCache = Get-WebConfigurationProperty @cacheParameters `
                -Name '.' `
                -ErrorAction Stop

            $cacheControlMode = [string]$configuredCache.cacheControlMode
            $setEtag = [bool]$configuredCache.setEtag

            $cacheControlModeValid = (
                $cacheControlMode -eq 'DisableCache'
            )

            $etagValid = (
                $setEtag -eq $true
            )

            $cacheConfigurationValid = (
                $cacheControlModeValid -and
                $etagValid
            )

            if (-not $cacheConfigurationValid) {
                throw "HTTP cache configuration for website '$SiteName' failed validation."
            }

            # Define the site-specific authentication configuration.
            $anonymousParameters = @{
                PSPath   = 'IIS:\'
                Location = $SiteName
                Filter   = 'system.webServer/security/authentication/anonymousAuthentication'
            }

            $directoryBrowsingParameters = @{
                PSPath   = 'IIS:\'
                Location = $SiteName
                Filter   = 'system.webServer/directoryBrowse'
            }

            # Retrieve the effective anonymous authentication configuration.
            $currentAnonymous = Get-WebConfigurationProperty @anonymousParameters `
                -Name '.' `
                -ErrorAction Stop

            $previousAnonymousAuthentication = [bool]$currentAnonymous.enabled
            $previousAnonymousUserName = [string]$currentAnonymous.userName

            # Retrieve the effective directory browsing configuration.
            $currentDirectoryBrowsing = Get-WebConfigurationProperty `
                @directoryBrowsingParameters `
                -Name '.' `
                -ErrorAction Stop

            $previousDirectoryBrowsing = [bool]$currentDirectoryBrowsing.enabled

            # Do not overwrite an existing custom anonymous identity.
            if ($previousAnonymousUserName -ne 'IUSR') {
                throw "Unexpected anonymous authentication identity for website '$SiteName'. Expected 'IUSR', found '$previousAnonymousUserName'."
            }

            # Enable anonymous authentication if required.
            if (-not $previousAnonymousAuthentication) {

                Set-WebConfigurationProperty @anonymousParameters `
                    -Name 'enabled' `
                    -Value $true `
                    -ErrorAction Stop

                $changed = $true
            }

            # Disable directory browsing if required.
            if ($previousDirectoryBrowsing) {

                Set-WebConfigurationProperty @directoryBrowsingParameters `
                    -Name 'enabled' `
                    -Value $false `
                    -ErrorAction Stop

                $changed = $true
            }

            # Independently retrieve the resulting configuration.
            $configuredAnonymous = Get-WebConfigurationProperty @anonymousParameters `
                -Name '.' `
                -ErrorAction Stop

            $configuredDirectoryBrowsing = Get-WebConfigurationProperty `
                @directoryBrowsingParameters `
                -Name '.' `
                -ErrorAction Stop

            $anonymousAuthentication = [bool]$configuredAnonymous.enabled
            $anonymousUserName = [string]$configuredAnonymous.userName
            $directoryBrowsing = [bool]$configuredDirectoryBrowsing.enabled

            # Validate the resulting access configuration.
            $anonymousAuthenticationValid = (
                $anonymousAuthentication -eq $true -and
                $anonymousUserName -eq 'IUSR'
            )

            $directoryBrowsingValid = (
                $directoryBrowsing -eq $false
            )

            $accessConfigurationValid = (
                $anonymousAuthenticationValid -and
                $directoryBrowsingValid
            )

            if (-not $accessConfigurationValid) {
                throw "Access configuration for website '$SiteName' failed validation."
            }

            # Define the required HTTP verb allowlist.
            $requiredVerbs = @(
                'GET'
                'HEAD'
            )

            $verbParameters = @{
                PSPath   = 'IIS:\'
                Location = $SiteName
                Filter   = 'system.webServer/security/requestFiltering/verbs'
            }

            $createdVerbCount = 0

            # Retrieve the effective HTTP verb configuration.
            $currentVerbConfiguration = Get-WebConfigurationProperty `
                @verbParameters `
                -Name '.' `
                -ErrorAction Stop

            $previousAllowUnlistedVerbs = [bool]$currentVerbConfiguration.allowUnlisted

            $existingVerbRules = @(
                $currentVerbConfiguration.Collection
            )

            # Check for conflicting HTTP verb rules before making changes.
            foreach ($rule in $existingVerbRules) {

                $verb = [string]$rule.verb
                $allowed = [bool]$rule.allowed

                if ($allowed -and $verb -notin $requiredVerbs) {
                    throw "Unexpected allowed HTTP verb '$verb' for website '$SiteName'."
                }

                if (-not $allowed -and $verb -in $requiredVerbs) {
                    throw "Required HTTP verb '$verb' is explicitly denied for website '$SiteName'."
                }
            }

            # Check for duplicate required verb rules.
            foreach ($verb in $requiredVerbs) {

                $existingRules = @(
                    $existingVerbRules | Where-Object {
                        $_.verb -eq $verb
                    }
                )

                if ($existingRules.Count -gt 1) {
                    throw "Multiple HTTP verb rules found for '$verb'."
                }
            }

            # Create only missing required HTTP verb rules.
            foreach ($verb in $requiredVerbs) {

                $existingRules = @(
                    $existingVerbRules | Where-Object {
                        $_.verb -eq $verb
                    }
                )

                if ($existingRules.Count -eq 0) {

                    Add-WebConfigurationProperty @verbParameters `
                        -Name 'collection' `
                        -Value @{
                            verb    = $verb
                            allowed = $true
                        } `
                        -ErrorAction Stop

                    $createdVerbCount++
                    $changed = $true
                }
            }

            # Deny all HTTP verbs that are not explicitly allowed.
            if ($previousAllowUnlistedVerbs) {

                Set-WebConfigurationProperty @verbParameters `
                    -Name 'allowUnlisted' `
                    -Value $false `
                    -ErrorAction Stop

                $changed = $true
            }

            # Independently retrieve the resulting HTTP verb configuration.
            $configuredVerbs = Get-WebConfigurationProperty `
                @verbParameters `
                -Name '.' `
                -ErrorAction Stop

            $allowUnlistedVerbs = [bool]$configuredVerbs.allowUnlisted

            $allowedVerbs = @(
                $configuredVerbs.Collection |
                    Where-Object {
                        [bool]$_.allowed
                    } |
                    ForEach-Object {
                        [string]$_.verb
                    }
            )

            $allowedVerbCount = $allowedVerbs.Count

            # Validate the resulting HTTP verb allowlist.
            $getAllowed = 'GET' -in $allowedVerbs
            $headAllowed = 'HEAD' -in $allowedVerbs

            $allowlistValid = (
                $allowedVerbCount -eq $requiredVerbs.Count -and
                $getAllowed -and
                $headAllowed
            )

            $unlistedVerbsDenied = (
                $allowUnlistedVerbs -eq $false
            )

            $verbConfigurationValid = (
                $allowlistValid -and
                $unlistedVerbsDenied
            )

            if (-not $verbConfigurationValid) {
                throw "HTTP verb configuration for website '$SiteName' failed validation."
            }

            # Define the required path-specific double escaping configuration.
            $doubleEscapingLocations = [ordered]@{
                $SiteName       = $false
                "$SiteName/crl" = $true
                "$SiteName/aia" = $false
                "$SiteName/cps" = $false
            }

            $updatedDoubleEscapingLocationCount = 0

            # Retrieve the original effective configuration.
            $previousDoubleEscaping = @{}

            foreach ($location in $doubleEscapingLocations.Keys) {

                $configuration = Get-WebConfigurationProperty `
                    -PSPath 'IIS:\' `
                    -Location $location `
                    -Filter 'system.webServer/security/requestFiltering' `
                    -Name '.' `
                    -ErrorAction Stop

                $previousDoubleEscaping[$location] = (
                    [bool]$configuration.allowDoubleEscaping
                )
            }

            # Configure the website first, followed by its publication paths.
            foreach ($location in $doubleEscapingLocations.Keys) {

                $parameters = @{
                    PSPath   = 'IIS:\'
                    Location = $location
                    Filter   = 'system.webServer/security/requestFiltering'
                }

                $expectedDoubleEscaping = $doubleEscapingLocations[$location]

                # Retrieve the current effective configuration after inheritance.
                $currentConfiguration = Get-WebConfigurationProperty `
                    @parameters `
                    -Name '.' `
                    -ErrorAction Stop

                $currentDoubleEscaping = (
                    [bool]$currentConfiguration.allowDoubleEscaping
                )

                # Modify only locations that do not match the desired state.
                if ($currentDoubleEscaping -ne $expectedDoubleEscaping) {

                    Set-WebConfigurationProperty @parameters `
                        -Name 'allowDoubleEscaping' `
                        -Value $expectedDoubleEscaping `
                        -ErrorAction Stop

                    $updatedDoubleEscapingLocationCount++
                    $changed = $true
                }
            }

            # Independently validate all managed locations.
            $validatedDoubleEscaping = @{}

            foreach ($location in $doubleEscapingLocations.Keys) {

                $configuration = Get-WebConfigurationProperty `
                    -PSPath 'IIS:\' `
                    -Location $location `
                    -Filter 'system.webServer/security/requestFiltering' `
                    -Name '.' `
                    -ErrorAction Stop

                $actualDoubleEscaping = (
                    [bool]$configuration.allowDoubleEscaping
                )

                $expectedDoubleEscaping = $doubleEscapingLocations[$location]

                if ($actualDoubleEscaping -ne $expectedDoubleEscaping) {
                    throw "Double escaping configuration for location '$location' failed validation."
                }

                # Verify that the HTTP verb allowlist remains effective.
                $effectiveVerbs = Get-WebConfigurationProperty `
                    -PSPath 'IIS:\' `
                    -Location $location `
                    -Filter 'system.webServer/security/requestFiltering/verbs' `
                    -Name '.' `
                    -ErrorAction Stop

                $effectiveAllowedVerbs = @(
                    $effectiveVerbs.Collection |
                        Where-Object {
                            [bool]$_.allowed
                        } |
                        ForEach-Object {
                            [string]$_.verb
                        }
                )

                if (
                    [bool]$effectiveVerbs.allowUnlisted -or
                    $effectiveAllowedVerbs.Count -ne 2 -or
                    'GET' -notin $effectiveAllowedVerbs -or
                    'HEAD' -notin $effectiveAllowedVerbs
                ) {
                    throw "HTTP verb allowlist for location '$location' failed validation."
                }

                $validatedDoubleEscaping[$location] = $actualDoubleEscaping
            }

            # Summarize the resulting double escaping configuration.
            $websiteDoubleEscaping = $validatedDoubleEscaping[$SiteName]
            $crlDoubleEscaping = $validatedDoubleEscaping["$SiteName/crl"]
            $aiaDoubleEscaping = $validatedDoubleEscaping["$SiteName/aia"]
            $cpsDoubleEscaping = $validatedDoubleEscaping["$SiteName/cps"]

            $doubleEscapingConfigurationValid = (
                $validatedDoubleEscaping.Count -eq 4 -and
                -not $websiteDoubleEscaping -and
                $crlDoubleEscaping -and
                -not $aiaDoubleEscaping -and
                -not $cpsDoubleEscaping
            )

            if (-not $doubleEscapingConfigurationValid) {
                throw "Path-specific double escaping configuration for website '$SiteName' failed validation."
            }

            # Define the required W3C logging fields.
            $requiredLogFields = @(
                'Date'
                'Time'
                'ClientIP'
                'Method'
                'UriStem'
                'HttpStatus'
                'HttpSubStatus'
                'Win32Status'
                'TimeTaken'
            )

            # Verify that the server uses per-site logging.
            $centralLogging = Get-WebConfigurationProperty `
                -PSPath 'IIS:\' `
                -Filter 'system.applicationHost/log' `
                -Name '.' `
                -ErrorAction Stop

            $centralLogFileMode = [string]$centralLogging.centralLogFileMode

            if ($centralLogFileMode -ne 'Site') {
                throw "Server-wide logging mode '$centralLogFileMode' is incompatible with per-site logging."
            }

            # Retrieve the existing website logging configuration.
            $loggingWebsite = Get-Website `
                -Name $SiteName `
                -ErrorAction Stop

            $currentLogging = $loggingWebsite.logFile

            $previousLoggingEnabled = [bool]$currentLogging.enabled
            $previousLogFormat = [string]$currentLogging.logFormat
            $previousLogPeriod = [string]$currentLogging.period
            $previousLogDirectory = [string]$currentLogging.directory
            $previousLocalTimeRollover = [bool]$currentLogging.localTimeRollover

            $previousLogFields = @(
                ([string]$currentLogging.logExtFileFlags -split ',') |
                    ForEach-Object {
                        $_.Trim()
                    } |
                    Where-Object {
                        $_
                    }
            )

            # Identify missing required logging fields.
            $missingLogFields = @(
                $requiredLogFields |
                    Where-Object {
                        $_ -notin $previousLogFields
                    }
            )

            $websitePath = "IIS:\Sites\$SiteName"

            # Enable website logging when required.
            if (-not $previousLoggingEnabled) {

                Set-ItemProperty `
                    -LiteralPath $websitePath `
                    -Name 'logFile.enabled' `
                    -Value $true `
                    -ErrorAction Stop

                $changed = $true
            }

            # Configure the W3C logging format.
            if ($previousLogFormat -ne 'W3C') {

                Set-ItemProperty `
                    -LiteralPath $websitePath `
                    -Name 'logFile.logFormat' `
                    -Value 'W3C' `
                    -ErrorAction Stop

                $changed = $true
            }

            # Configure daily log rollover.
            if ($previousLogPeriod -ne 'Daily') {

                Set-ItemProperty `
                    -LiteralPath $websitePath `
                    -Name 'logFile.period' `
                    -Value 'Daily' `
                    -ErrorAction Stop

                $changed = $true
            }

            # Add missing required fields while preserving existing fields.
            if ($missingLogFields.Count -gt 0) {

                $desiredLogFields = @(
                    $previousLogFields + $missingLogFields |
                        Select-Object -Unique
                )

                Set-ItemProperty `
                    -LiteralPath $websitePath `
                    -Name 'logFile.logExtFileFlags' `
                    -Value ($desiredLogFields -join ',') `
                    -ErrorAction Stop

                $changed = $true
            }

            # Independently retrieve the resulting logging configuration.
            $configuredLoggingWebsite = Get-Website `
                -Name $SiteName `
                -ErrorAction Stop

            $configuredLogging = $configuredLoggingWebsite.logFile

            $loggingEnabled = [bool]$configuredLogging.enabled
            $logFormat = [string]$configuredLogging.logFormat
            $logPeriod = [string]$configuredLogging.period
            $logDirectory = [string]$configuredLogging.directory
            $localTimeRollover = [bool]$configuredLogging.localTimeRollover

            $configuredLogFields = @(
                ([string]$configuredLogging.logExtFileFlags -split ',') |
                    ForEach-Object {
                        $_.Trim()
                    } |
                    Where-Object {
                        $_
                    }
            )

            # Validate the required logging fields.
            $remainingMissingLogFields = @(
                $requiredLogFields |
                    Where-Object {
                        $_ -notin $configuredLogFields
                    }
            )

            # Verify that existing logging fields have been preserved.
            $removedLogFields = @(
                $previousLogFields |
                    Where-Object {
                        $_ -notin $configuredLogFields
                    }
            )

            # Validate the resulting logging configuration.
            $loggingEnabledValid = (
                $loggingEnabled -eq $true
            )

            $logFormatValid = (
                $logFormat -eq 'W3C'
            )

            $logPeriodValid = (
                $logPeriod -eq 'Daily'
            )

            $requiredLogFieldsValid = (
                $remainingMissingLogFields.Count -eq 0
            )

            $existingLogFieldsPreserved = (
                $removedLogFields.Count -eq 0
            )

            $logDirectoryPreserved = (
                $logDirectory -eq $previousLogDirectory
            )

            $localTimeRolloverPreserved = (
                $localTimeRollover -eq $previousLocalTimeRollover
            )

            $loggingConfigurationValid = (
                $loggingEnabledValid -and
                $logFormatValid -and
                $logPeriodValid -and
                $requiredLogFieldsValid -and
                $existingLogFieldsPreserved -and
                $logDirectoryPreserved -and
                $localTimeRolloverPreserved
            )

            if (-not $loggingConfigurationValid) {
                throw "Logging configuration for website '$SiteName' failed validation."
            }

            # Ensure the publication beacon exists.
            $beaconPath = Join-Path $PhysicalPath 'beacon.txt'
            $expectedBeaconContent = 'PKI Publication Point'
            $expectedBeaconBytes = [System.Text.Encoding]::ASCII.GetBytes(
                $expectedBeaconContent
            )

            if (Test-Path -LiteralPath $beaconPath) {

                # Reject an existing directory or other non-file path.
                if (-not (Test-Path -LiteralPath $beaconPath -PathType Leaf)) {
                    throw "Beacon path '$beaconPath' exists but is not a file."
                }
            }
            else {

                # Create the beacon without overwriting an existing file.
                $beaconStream = [System.IO.File]::Open(
                    $beaconPath,
                    [System.IO.FileMode]::CreateNew,
                    [System.IO.FileAccess]::Write,
                    [System.IO.FileShare]::None
                )

                try {
                    $beaconStream.Write(
                        $expectedBeaconBytes,
                        0,
                        $expectedBeaconBytes.Length
                    )
                }
                finally {
                    $beaconStream.Dispose()
                }

                $changed = $true
            }

            # Independently validate the beacon file.
            $beaconFileExists = Test-Path `
                -LiteralPath $beaconPath `
                -PathType Leaf

            $beaconFileSize = 0
            $beaconContentValid = $false
            $beaconFileSizeValid = $false

            if ($beaconFileExists) {

                $actualBeaconBytes = [System.IO.File]::ReadAllBytes(
                    $beaconPath
                )

                $beaconFileSize = $actualBeaconBytes.Length

                $beaconContentValid = (
                    [System.Convert]::ToBase64String($actualBeaconBytes) -ceq
                    [System.Convert]::ToBase64String($expectedBeaconBytes)
                )

                $beaconFileSizeValid = (
                    $beaconFileSize -eq $expectedBeaconBytes.Length
                )
            }

            $beaconValid = (
                $beaconFileExists -and
                $beaconContentValid -and
                $beaconFileSizeValid
            )

            if (-not $beaconValid) {
                throw "Beacon file '$beaconPath' failed validation. Existing content will not be overwritten."
            }

            # Validate the publication point through its configured HTTP endpoint.
            Add-Type -AssemblyName System.Net.Http -ErrorAction Stop

            $beaconUri = [System.UriBuilder]::new(
                'http',
                $HostName,
                $Port,
                '/beacon.txt'
            ).Uri

            $handler = [System.Net.Http.HttpClientHandler]::new()

            $handler.AllowAutoRedirect = $false
            $handler.UseProxy = $false
            $handler.UseDefaultCredentials = $false
            $handler.UseCookies = $false

            $client = [System.Net.Http.HttpClient]::new($handler)
            $client.Timeout = [TimeSpan]::FromSeconds(10)

            $response = $null
            $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()

            try {

                # Retrieve the beacon through the configured HTTP binding.
                $response = $client.GetAsync(
                    $beaconUri
                ).GetAwaiter().GetResult()

                $responseBytes = $response.Content.ReadAsByteArrayAsync(
                ).GetAwaiter().GetResult()

                $stopwatch.Stop()

                # Capture the HTTP response properties.
                $httpStatusCode = [int]$response.StatusCode

                $httpResponseContent = [System.Text.Encoding]::ASCII.GetString(
                    $responseBytes
                )

                $httpContentType = [string](
                    $response.Content.Headers.ContentType.MediaType
                )

                $httpResponseBodySize = $responseBytes.Length

                $httpEtag = [string]$response.Headers.ETag
                $httpLastModified = $response.Content.Headers.LastModified

                $httpResponseTimeMs = [Math]::Round(
                    $stopwatch.Elapsed.TotalMilliseconds,
                    2
                )

                # Validate the HTTP response.
                $httpStatusCodeValid = (
                    $httpStatusCode -eq 200
                )

                $httpContentTypeValid = (
                    $httpContentType -eq 'text/plain'
                )

                $httpContentValid = (
                    $httpResponseContent -ceq 'PKI Publication Point'
                )

                $httpFileSizeValid = (
                    $httpResponseBodySize -eq 21
                )

                $httpCacheControlValid = (
                    $null -ne $response.Headers.CacheControl -and
                    $response.Headers.CacheControl.NoCache
                )

                $httpEtagValid = (
                    -not [string]::IsNullOrWhiteSpace($httpEtag)
                )

                $httpLastModifiedValid = (
                    $null -ne $httpLastModified
                )

                $httpValidationValid = (
                    $httpStatusCodeValid -and
                    $httpContentTypeValid -and
                    $httpContentValid -and
                    $httpFileSizeValid -and
                    $httpCacheControlValid -and
                    $httpEtagValid -and
                    $httpLastModifiedValid
                )
            }
            catch {
                throw "HTTP request to '$beaconUri' failed: $($_.Exception.Message)"
            }
            finally {

                # Release the HTTP resources.
                $stopwatch.Stop()

                if ($null -ne $response) {
                    $response.Dispose()
                }

                $client.Dispose()
            }

            # Reject an unsuccessful functional validation.
            if (-not $httpValidationValid) {
                throw "HTTP validation for beacon '$beaconUri' failed. HTTP status: $httpStatusCode."
            }

            $action = 'Unchanged'

            if ($changed) {
                $action = 'Updated'
            }

                        # Return the final publication point configuration
            # and overall validation result.
            [PSCustomObject]@{
                ComputerName        = $env:COMPUTERNAME
                HostName            = $HostName
                SiteName            = $SiteName
                PhysicalPath        = $PhysicalPath
                Port                = $Port
                ApplicationPoolName = $poolName
                WebsiteBinding      = $bindingInformation
                WebsiteState        = [string]$website.State
                BeaconUri           = $beaconUri.AbsoluteUri
                HttpStatusCode      = $httpStatusCode
                HttpResponseTimeMs  = $httpResponseTimeMs
                Action              = $action
                Validated           = (
                    $iisInstalled -and
                    $servicesValid -and
                    $directoriesValid -and
                    $poolValid -and
                    $websiteValid -and
                    $mimeTypesValid -and
                    $cacheConfigurationValid -and
                    $accessConfigurationValid -and
                    $verbConfigurationValid -and
                    $doubleEscapingConfigurationValid -and
                    $loggingConfigurationValid -and
                    $beaconValid -and
                    $httpValidationValid
                )
            }
        }
}