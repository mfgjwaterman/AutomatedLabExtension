function Update-ALEWinGetPackage {
    <#
    .SYNOPSIS
        Updates an installed WinGet package on AutomatedLab machines.

    .DESCRIPTION
        Performs unattended software upgrades using the Windows
        Package Manager through AutomatedLab.

        Supports installer type, architecture, installation scope
        and optional target version selection.

        When no applicable update is available, the function
        completes without generating an exception.

    .PARAMETER ComputerName
        One or more AutomatedLab virtual machine names.

    .PARAMETER PackageId
        The exact WinGet package identifier.

    .PARAMETER InstallerType
        Optional installer type used for package selection.

    .PARAMETER Architecture
        Target installer architecture. Defaults to x64.

    .PARAMETER Scope
        Installation scope. Defaults to machine.

    .PARAMETER Version
        Optional target package version. When omitted, WinGet
        selects the latest applicable version.

    .EXAMPLE
        Update-ALEWinGetPackage -ComputerName 'LAB-SRV-04' `
            -PackageId '7zip.7zip'

    .EXAMPLE
        Update-ALEWinGetPackage -ComputerName 'LAB-SRV-04' `
            -PackageId 'Microsoft.PowerShell' -InstallerType wix

    .NOTES
        Requires WinGet to be available and initialized on the
        target machines.
    #>

    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute(
    'PSUseShouldProcessForStateChangingFunctions', '',
    Justification = 'ShouldProcess support is deferred to v0.2.0 to ensure consistent implementation across all state-changing deployment functions.'
    )]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute(
    'PSAvoidUsingWriteHost', '',
    Justification = 'Host output is intentionally used for deployment status messages to keep the result pipeline free of informational messages.'
    )]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute(
    'PSReviewUnusedParameter', 'InstallerType',
    Justification = 'Parameter is transferred to the remote script block through AutomatedLab variable injection.'
    )]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute(
        'PSReviewUnusedParameter', 'Architecture',
        Justification = 'Parameter is transferred to the remote script block through AutomatedLab variable injection.'
    )]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute(
        'PSReviewUnusedParameter', 'Scope',
        Justification = 'Parameter is transferred to the remote script block through AutomatedLab variable injection.'
    )]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute(
        'PSReviewUnusedParameter', 'Version',
        Justification = 'Parameter is transferred to the remote script block through AutomatedLab variable injection.'
    )]
    param (
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string[]]$ComputerName,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$PackageId,

        [Parameter()]
        [ValidateSet('exe', 'msi', 'msix', 'wix', 'inno',
                     'nullsoft', 'burn', 'portable', 'zip')]
        [string]$InstallerType,

        [Parameter()]
        [ValidateSet('x86', 'x64', 'arm64', 'arm')]
        [string]$Architecture = 'x64',

        [Parameter()]
        [ValidateSet('machine', 'user')]
        [string]$Scope = 'machine',

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$Version
    )

    Invoke-ALELabCommand `
        -ComputerName $ComputerName `
        -ActivityName "Update $PackageId" `
        -IncludeWinGetHelper `
        -Variable (Get-Variable -Name PackageId, InstallerType, Architecture, Scope, Version) `
        -ScriptBlock {

            $ErrorActionPreference = 'Stop'

            # Check WinGet availability.
            if (-not (Get-Command winget.exe -ErrorAction SilentlyContinue)) {
                throw "WinGet is not available on $env:COMPUTERNAME."
            }

            # Build upgrade arguments.
            $wingetArguments = @(
                'upgrade'
                '--id'
                $PackageId
                '--exact'
                '--source'
                'winget'
                '--architecture'
                $Architecture
                '--scope'
                $Scope
                '--silent'
                '--accept-package-agreements'
                '--accept-source-agreements'
                '--disable-interactivity'
            )

            # Apply optional installer type.
            if ($InstallerType) {
                $wingetArguments += @(
                    '--installer-type'
                    $InstallerType
                )
            }

            # Apply optional target version.
            if ($Version) {
                $wingetArguments += @(
                    '--version'
                    $Version
                )
            }

            Write-Host "Updating $PackageId on $env:COMPUTERNAME"

            # Execute WinGet.
            Invoke-ALEWinGetCommand -Arguments $wingetArguments
            $exitCode = $LASTEXITCODE

            # Validate upgrade result.
            switch ($exitCode) {

                0 {
                    Write-Host "$PackageId upgrade completed successfully." `
                        -ForegroundColor Green
                }

                -1978335189 {
                    Write-Warning "$PackageId has no applicable update available on $env:COMPUTERNAME."
                }

                default {
                    throw "Update of $PackageId failed on $env:COMPUTERNAME. Exit code: $exitCode"
                }
            }

        }
}