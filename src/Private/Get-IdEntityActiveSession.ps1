#Requires -Version 7.4

function Get-IdEntityActiveSession {
<#
.SYNOPSIS
    Resolves the AD session a cmdlet should use: the -Session parameter value
    if given, else the module default session.

.DESCRIPTION
    Throws an actionable error when no session exists (the caller has not run
    Connect-AdDirectory yet).
#>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [object]$Session
    )
    process {
        if ($Session) {
            if (-not $Session.Key -or -not $Session.Connection) {
                throw (ConvertTo-IdEntityErrorRecord -Message 'The -Session object is not a valid IdEntity session (expected a Connect-AdDirectory / Get-AdDirectorySession result).' -ErrorId 'IdEntityInvalidSession' -Category InvalidArgument -TargetObject $Session)
            }
            # Prefer the LIVE pool record (SEC-04): session objects returned
            # to the pipeline are views without the Credential; resolving by
            # Key gives cmdlets the internal record so transparent reconnect
            # and post-repair Connection updates keep working.
            if ($script:IdEntityAdSessions.ContainsKey([string]$Session.Key)) {
                return $script:IdEntityAdSessions[[string]$Session.Key]
            }
            return $Session
        }
        if ($script:IdEntityDefaultAdSessionKey -and $script:IdEntityAdSessions.ContainsKey($script:IdEntityDefaultAdSessionKey)) {
            return $script:IdEntityAdSessions[$script:IdEntityDefaultAdSessionKey]
        }
        throw (ConvertTo-IdEntityErrorRecord -Message 'No active IdEntity AD session. Run Connect-AdDirectory first (or pass -Session explicitly).' -ErrorId 'IdEntityNoActiveSession' -Category ConnectionError)
    }
}
