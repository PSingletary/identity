#Requires -Version 7.4
<#
.SYNOPSIS
    Resolves the AD session a cmdlet should use: the -Session parameter value
    if given, else the module default session.

.DESCRIPTION
    Throws an actionable error when no session exists (the caller has not run
    Connect-AdDirectory yet).
#>
function Get-IdEntityActiveSession {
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
            return $Session
        }
        if ($script:IdEntityDefaultAdSessionKey -and $script:IdEntityAdSessions.ContainsKey($script:IdEntityDefaultAdSessionKey)) {
            return $script:IdEntityAdSessions[$script:IdEntityDefaultAdSessionKey]
        }
        throw (ConvertTo-IdEntityErrorRecord -Message 'No active IdEntity AD session. Run Connect-AdDirectory first (or pass -Session explicitly).' -ErrorId 'IdEntityNoActiveSession' -Category ConnectionError)
    }
}
