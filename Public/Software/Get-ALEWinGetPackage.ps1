function Get-ALEWinGetPackage {
    <#
    .SYNOPSIS
        Retrieves installed software packages from AutomatedLab machines.

    .DESCRIPTION
        Uses the Windows Package Manager to retrieve installed
        software packages through AutomatedLab.

        When a package identifier is specified, only the matching
        package is returned. Otherwise, all detected installed
        packages are listed.

        The function uses the WinGet source and disables interactive
        prompts to support unattended execution.

    .PARAMETER ComputerName
        One or more AutomatedLab virtual machine names.

    .PARAMETER PackageId
        Optional exact WinGet package identifier.

    .EXAMPLE
        Get-ALEWinGetPackage -ComputerName 'LAB-SRV-04'

    .EXAMPLE
        Get-ALEWinGetPackage -ComputerName 'LAB-SRV-04' `
            -PackageId '7zip.7zip'

    .EXAMPLE
        Get-ALEWinGetPackage -ComputerName (Get-LabVM).Name `
            -PackageId 'Microsoft.PowerShell'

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
        'PSReviewUnusedParameter', 'PackageId',
        Justification = 'Parameter is transferred to the remote script block through AutomatedLab variable injection.'
    )]
    param (
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string[]]$ComputerName,

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$PackageId
    )

    Invoke-ALELabCommand `
        -ComputerName $ComputerName `
        -ActivityName 'Retrieve installed WinGet packages' `
        -IncludeWinGetHelper `
        -Variable (Get-Variable -Name PackageId) `
        -ScriptBlock {

            $ErrorActionPreference = 'Stop'

            # Check WinGet availability.
            if (-not (Get-Command winget.exe -ErrorAction SilentlyContinue)) {
                throw "WinGet is not available on $env:COMPUTERNAME."
            }

            # Build inventory arguments.
            $wingetArguments = @(
                'list'
                '--source'
                'winget'
                '--accept-source-agreements'
                '--disable-interactivity'
            )

            # Apply optional package filter.
            if ($PackageId) {
                $wingetArguments += @(
                    '--id'
                    $PackageId
                    '--exact'
                )
            }

            Write-Host "Retrieving installed packages on $env:COMPUTERNAME"

            # Execute WinGet.
            Invoke-ALEWinGetCommand -Arguments $wingetArguments

            # Capture the WinGet exit code.
            $exitCode = $LASTEXITCODE

            # Validate inventory result.
            switch ($exitCode) {

                0 {
                    # Inventory completed successfully.
                }

                -1978335212 {
                    Write-Warning "No matching installed packages found on $env:COMPUTERNAME."
                }

                default {
                    throw "Package inventory failed on $env:COMPUTERNAME. Exit code: $exitCode"
                }
            }
        }
}