function Initialize-ALEWinGet {
    <#
    .SYNOPSIS
        Initializes the WinGet package source on AutomatedLab machines.

    .DESCRIPTION
        Checks WinGet availability, registers the official Microsoft
        WinGet source package when required, updates the source and
        validates its functionality.

        Designed for unattended execution through AutomatedLab,
        without requiring an interactive user logon.

    .PARAMETER ComputerName
        One or more AutomatedLab virtual machine names.

    .EXAMPLE
        Initialize-ALEWinGet -ComputerName 'LAB-SRV-01'

    .EXAMPLE
        Initialize-ALEWinGet -ComputerName (Get-LabVM).Name

    .NOTES
        Requires WinGet and App Installer to be available on the
        target machines, as well as internet connectivity.
    #>

    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute(
    'PSAvoidUsingWriteHost', '',
    Justification = 'Host output is intentionally used for deployment status messages to keep the result pipeline free of informational messages.'
    )]
    param (
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string[]]$ComputerName
    )

    Invoke-ALELabCommand `
        -ComputerName $ComputerName `
        -ActivityName 'Initialize WinGet' `
        -IncludeWinGetHelper `
        -ScriptBlock {

            $ErrorActionPreference = 'Stop'

            # Check WinGet availability.
            if (-not (Get-Command winget.exe -ErrorAction SilentlyContinue)) {
                throw "WinGet is not available on $env:COMPUTERNAME."
            }

            # Check WinGet source registration.
            $sourcePackage = Get-AppxPackage -Name Microsoft.Winget.Source

            if (-not $sourcePackage) {

                Write-Host "Initializing WinGet on $env:COMPUTERNAME"

                $sourceUrl = 'https://cdn.winget.microsoft.com/cache/source2.msix'
                $sourceFile = Join-Path $env:TEMP (
                    'ALE-WinGetSource-' + [guid]::NewGuid() + '.msix'
                )

                try {
                    # Download the official Microsoft source package.
                    Invoke-WebRequest `
                        -Uri $sourceUrl `
                        -OutFile $sourceFile `
                        -UseBasicParsing

                    # Register the source package.
                    Add-AppxPackage -Path $sourceFile

                    # Verify package registration.
                    if (-not (Get-AppxPackage -Name Microsoft.Winget.Source)) {
                        throw 'WinGet source registration failed.'
                    }
                }
                finally {
                    # Remove the temporary source package.
                    Remove-Item `
                        -LiteralPath $sourceFile `
                        -Force `
                        -ErrorAction SilentlyContinue
                }
            }

            # Update the WinGet source.
            Invoke-ALEWinGetCommand -Arguments @(
                'source'
                'update'
                '--name'
                'winget'
            )

            if ($LASTEXITCODE -ne 0) {
                throw "WinGet source update failed. Exit code: $LASTEXITCODE"
            }

            # Validate source functionality.
            Invoke-ALEWinGetCommand -Arguments @(
                'search'
                '--id'
                'Microsoft.PowerShell'
                '--exact'
                '--source'
                'winget'
                '--accept-source-agreements'
                '--disable-interactivity'
            )

            if ($LASTEXITCODE -ne 0) {
                throw "WinGet source validation failed. Exit code: $LASTEXITCODE"
            }

            Write-Host "WinGet initialized on $env:COMPUTERNAME" `
                -ForegroundColor Green

        }
}
