function Uninstall-ALEWinGetPackage {
    <#
    .SYNOPSIS
        Uninstalls a WinGet package from AutomatedLab machines.

    .DESCRIPTION
        Performs unattended software removal using the Windows
        Package Manager through AutomatedLab.

        When the specified package is not installed, the function
        generates a warning.

        Execution errors are reported without terminating the
        calling deployment script.

    .PARAMETER ComputerName
        One or more AutomatedLab virtual machine names.

    .PARAMETER PackageId
        The exact WinGet package identifier.

    .PARAMETER Scope
        Installation scope. Defaults to machine.

    .PARAMETER Version
        Optional installed package version to uninstall.

    .EXAMPLE
        Uninstall-ALEWinGetPackage -ComputerName 'LAB-SRV-04' `
            -PackageId '7zip.7zip'

    .EXAMPLE
        Uninstall-ALEWinGetPackage -ComputerName 'LAB-SRV-04' `
            -PackageId '7zip.7zip' -Version '26.06'

    .NOTES
        Requires WinGet to be available and initialized on the
        target machines.
    #>

    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute(
    'PSAvoidUsingWriteHost', '',
    Justification = 'Host output is intentionally used for deployment status messages to keep the result pipeline free of informational messages.'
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
        [ValidateSet('machine', 'user')]
        [string]$Scope = 'machine',

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$Version
    )

    Invoke-ALELabCommand `
        -ComputerName $ComputerName `
        -ActivityName "Uninstall $PackageId" `
        -IncludeWinGetHelper `
        -Variable (Get-Variable -Name PackageId, Scope, Version) `
        -ScriptBlock {

            $ErrorActionPreference = 'Stop'

            # Check WinGet availability.
            if (-not (Get-Command winget.exe -ErrorAction SilentlyContinue)) {
                throw "WinGet is not available on $env:COMPUTERNAME."
            }

            # Build uninstall arguments.
            $wingetArguments = @(
                'uninstall'
                '--id'
                $PackageId
                '--exact'
                '--source'
                'winget'
                '--scope'
                $Scope
                '--silent'
                '--accept-source-agreements'
                '--disable-interactivity'
            )

            # Apply optional version filter.
            if ($Version) {
                $wingetArguments += @(
                    '--version'
                    $Version
                )
            }

            Write-Host "Uninstalling $PackageId on $env:COMPUTERNAME"

            # Execute WinGet.
            Invoke-ALEWinGetCommand -Arguments $wingetArguments
            $exitCode = $LASTEXITCODE

            # Validate uninstall result.
            switch ($exitCode) {

                0 {
                    Write-Host "$PackageId uninstall completed successfully." `
                        -ForegroundColor Green
                }

                -1978335212 {
                    Write-Warning "No matching installed package found for $PackageId on $env:COMPUTERNAME."
                }

                default {
                    throw "Uninstall of $PackageId failed on $env:COMPUTERNAME. Exit code: $exitCode"
                }
            }

        }
}
