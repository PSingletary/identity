#Requires -Version 7.4

function Register-IdEntityAdSession {
<#
.SYNOPSIS
    Adds or replaces a session in the module-level AD session pool
    (keyed by server:port:authtype:username) and stamps the record's Key.
#>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Record
    )
    process {
        $key = ('{0}:{1}:{2}:{3}' -f $Record.Server.ToLower(), $Record.Port, $Record.AuthType.ToLower(), $Record.UserName.ToLower())
        if ($script:IdEntityAdSessions.ContainsKey($key)) {
            $existing = $script:IdEntityAdSessions[$key]
            Write-Verbose ("Replacing existing session '$key' (created {0})." -f $existing.CreatedAtUtc)
            if ($existing.Connection -and $existing.Connection -is [System.IDisposable]) {
                try { $existing.Connection.Dispose() } catch { Write-Verbose "Disposing the replaced connection failed: $($_.Exception.Message)" }
            }
            $script:IdEntityAdSessions.Remove($key) | Out-Null
        }
        $Record | Add-Member -Force -NotePropertyName Key -NotePropertyValue $key
        $script:IdEntityAdSessions[$key] = $Record
        if (-not $script:IdEntityDefaultAdSessionKey) {
            $script:IdEntityDefaultAdSessionKey = $key
            Write-Verbose "Session '$key' is now the default session."
        }
    }
}
