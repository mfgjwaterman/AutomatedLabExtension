function Invoke-ALEWinGetCommand {
    <#
    .SYNOPSIS
        Executes WinGet commands with UTF-8 output decoding.

    .DESCRIPTION
        Executes WinGet through System.Diagnostics.Process,
        captures standard output and standard error, and removes
        progress indicators from the output.

        Preserves native exit codes through LASTEXITCODE.

    .PARAMETER Arguments
        The command-line arguments passed to WinGet.

    .NOTES
        Designed for non-interactive PowerShell remoting sessions.
        Compatible with Windows PowerShell 5.1.
    #>

    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string[]]$Arguments
    )

    # Escape arguments according to Windows command-line rules.
    $escapedArguments = foreach ($argument in $Arguments) {

        if ($argument -eq '' -or $argument -match '[\s"]') {
            $escaped = $argument -replace '(\\*)"', '$1$1\"'
            $escaped = $escaped -replace '(\\+)$', '$1$1'

            '"' + $escaped + '"'
        }
        else {
            $argument
        }
    }

    # Configure native process execution.
    $processInfo = New-Object System.Diagnostics.ProcessStartInfo

    $processInfo.FileName = (Get-Command winget.exe -ErrorAction Stop).Source
    $processInfo.Arguments = $escapedArguments -join ' '
    $processInfo.UseShellExecute = $false
    $processInfo.CreateNoWindow = $true

    # Configure explicit UTF-8 decoding.
    $processInfo.RedirectStandardOutput = $true
    $processInfo.RedirectStandardError = $true
    $processInfo.StandardOutputEncoding = [System.Text.Encoding]::UTF8
    $processInfo.StandardErrorEncoding = [System.Text.Encoding]::UTF8

    $process = New-Object System.Diagnostics.Process
    $process.StartInfo = $processInfo

    try {
        # Start the native process.
        $null = $process.Start()

        # Read both streams asynchronously to prevent deadlocks.
        $stdoutTask = $process.StandardOutput.ReadToEndAsync()
        $stderrTask = $process.StandardError.ReadToEndAsync()

        $process.WaitForExit()

        $stdout = $stdoutTask.GetAwaiter().GetResult()
        $stderr = $stderrTask.GetAwaiter().GetResult()

        # Preserve compatibility with native exit code handling.
        $global:LASTEXITCODE = $process.ExitCode

        # Filter progress indicators and empty lines.
        foreach ($line in ($stdout -split '[\r\n]+')) {
            if (
                $line -notmatch '^\s*[-\\|/]\s*$' -and
                $line -notmatch '^\s*$' -and
                $line -notmatch '^\s*[\u2580-\u259F]'
            ) {
                Write-Output $line
            }
        }

        # Preserve native diagnostic messages.
        foreach ($line in ($stderr -split '[\r\n]+')) {
            if (-not [string]::IsNullOrWhiteSpace($line)) {
                Write-Warning $line
            }
        }
    }
    finally {
        # Release native process resources.
        $process.Dispose()
    }
}