#Requires -Version 7.4

function Get-AdDirectorySession {
<#
.SYNOPSIS
    Lists the active IdEntity AD (LDAP) sessions.

.DESCRIPTION
    Returns the live session records (the same objects Connect-AdDirectory
    emitted), with an IsDefault property marking the default session used by
    cmdlets when -Session is omitted. -Default returns only the default
    session.

.PARAMETER Default
    Return only the current default session instead of all sessions.
.EXAMPLE
    Get-AdDirectorySession
#>
    [CmdletBinding()]
    [OutputType('IdEntity.AdSession')]
    param(
        [Parameter()]
        [switch]$Default
    )
    process {
        if ($Default) {
            if ($script:IdEntityDefaultAdSessionKey -and $script:IdEntityAdSessions.ContainsKey($script:IdEntityDefaultAdSessionKey)) {
                # Views never expose the Credential property (SEC-04).
                $view = New-IdEntityAdSessionView -Record $script:IdEntityAdSessions[$script:IdEntityDefaultAdSessionKey]
                $view | Add-Member -Force -NotePropertyName IsDefault -NotePropertyValue $true
                return $view
            }
            return
        }
        $records = @($script:IdEntityAdSessions.Values) | Sort-Object CreatedAtUtc
        foreach ($record in $records) {
            $view = New-IdEntityAdSessionView -Record $record
            $view | Add-Member -Force -NotePropertyName IsDefault -NotePropertyValue ($record.Key -eq $script:IdEntityDefaultAdSessionKey)
            Write-Output $view
        }
    }
}
