#Requires -Version 7.4

function Disconnect-AdDirectory {
<#
.SYNOPSIS
    Disposes and removes one or more IdEntity AD (LDAP) sessions.

.DESCRIPTION
    With -Session (pipeline-friendly: Get-AdDirectorySession | Disconnect-AdDirectory)
    closes exactly those sessions. Without arguments it closes the DEFAULT
    session (the oldest remaining session becomes the new default).
    -All closes every session.

.PARAMETER Session
    The sessions to close, e.g. piped from Get-AdDirectorySession.
.PARAMETER All
    Close every session. Without -Session or -All, only the default session
    is closed.
.EXAMPLE
    Get-AdDirectorySession | Disconnect-AdDirectory

.EXAMPLE
    Disconnect-AdDirectory -All
#>
    [CmdletBinding()]
    param(
        [Parameter(Position = 0, ValueFromPipeline)]
        [pscustomobject[]]$Session,
        [Parameter()]
        [switch]$All
    )
    process {
        if ($All) {
            foreach ($record in @($script:IdEntityAdSessions.Values)) {
                Unregister-IdEntityAdSession -Record $record
            }
            return
        }
        if (-not $Session) {
            if (-not $script:IdEntityDefaultAdSessionKey -or -not $script:IdEntityAdSessions.ContainsKey($script:IdEntityDefaultAdSessionKey)) {
                Write-Verbose 'No active IdEntity AD session to disconnect.'
                return
            }
            Unregister-IdEntityAdSession -Record $script:IdEntityAdSessions[$script:IdEntityDefaultAdSessionKey]
            return
        }
        foreach ($item in $Session) {
            if (-not $item.Key) {
                Write-Warning 'Skipping a session object without a Key (was it produced by Connect-AdDirectory / Get-AdDirectorySession?).'
                continue
            }
            Unregister-IdEntityAdSession -Record $item
        }
    }
}
