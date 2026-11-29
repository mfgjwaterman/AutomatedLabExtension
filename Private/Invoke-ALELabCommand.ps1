function Invoke-ALELabCommand {
    <#
    .SYNOPSIS
        Executes AutomatedLab commands with per-machine error isolation.

    .DESCRIPTION
        Executes remote commands sequentially on individual lab machines.
        Operational errors are reported without terminating the deployment.
        Optional remote helper functions can be included when required.

    .PARAMETER ComputerName
        The target lab machines.

    .PARAMETER ActivityName
        The descriptive name of the remote activity.

    .PARAMETER ScriptBlock
        The PowerShell script block to execute remotely.

    .PARAMETER Variable
        Optional variables transferred to the remote session.

    .PARAMETER IncludeWinGetHelper
        Includes the private WinGet execution helper in the remote session.
    #>

    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string[]]$ComputerName,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$ActivityName,

        [Parameter(Mandatory)]
        [scriptblock]$ScriptBlock,

        [Parameter()]
        [System.Management.Automation.PSVariable[]]$Variable,

        [Parameter()]
        [switch]$IncludeWinGetHelper
    )

    # Include the WinGet helper when requested.
    if ($IncludeWinGetHelper) {
        $helperDefinition = 'function Invoke-ALEWinGetCommand {' +
            (Get-Command Invoke-ALEWinGetCommand).Definition +
            '}'

        $ScriptBlock = [scriptblock]::Create(
            $helperDefinition +
            [Environment]::NewLine +
            $ScriptBlock.ToString()
        )
    }

    foreach ($computer in $ComputerName) {
        try {
            # Build AutomatedLab command parameters.
            $invokeParameters = @{
                ComputerName = $computer
                ActivityName = $ActivityName
                ScriptBlock  = $ScriptBlock
                PassThru     = $true
                ErrorAction  = 'Stop'
            }

            # Include remote variables when supplied.
            if ($Variable) {
                $invokeParameters['Variable'] = $Variable
            }

            # Execute the activity on the current machine.
            Invoke-LabCommand @invokeParameters
        }
        catch {
            # Report the error without terminating execution.
            Write-Error `
                -Message "[$computer] $($_.Exception.Message)" `
                -ErrorAction Continue
        }
    }
}