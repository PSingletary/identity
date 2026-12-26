#Requires -Version 7.4

function Unregister-IdEntityAdSession {
<#
.SYNOPSIS
    Disposes and removes a session from the module-level AD session pool,
    reassigning the default session if the removed one was the default.
#>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Record
    )
    process {
        $key = $Record.Key
        if (-not $key) {
            Write-Verbose 'Session record has no Key; nothing to unregister.'
            return
        }
        if (-not $script:IdEntityAdSessions.ContainsKey($key)) {
            Write-Verbose "Session '$key' is not registered (already disconnected?)."
            return
        }
        $script:IdEntityAdSessions.Remove($key) | Out-Null
        if ($Record.Connection -and $Record.Connection -is [System.IDisposable]) {
            try { $Record.Connection.Dispose() } catch { Write-Verbose "Disposing the connection failed: $($_.Exception.Message)" }
        }
        if ($script:IdEntityDefaultAdSessionKey -eq $key) {
            $script:IdEntityDefaultAdSessionKey = $null
            if ($script:IdEntityAdSessions.Count -gt 0) {
                $oldest = @($script:IdEntityAdSessions.Values) | Sort-Object CreatedAtUtc | Select-Object -First 1
                $script:IdEntityDefaultAdSessionKey = $oldest.Key
                Write-Verbose "Default session reassigned to '$($oldest.Key)'."
            }
        }
    }
}
