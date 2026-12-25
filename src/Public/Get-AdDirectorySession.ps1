#Requires -Version 7.4
<#
.SYNOPSIS
    Lists the active IdEntity AD (LDAP) sessions.

.DESCRIPTION
    Returns the live session records (the same objects Connect-AdDirectory
    emitted), with an IsDefault property marking the default session used by
    cmdlets when -Session is omitted. -Default returns only the default
    session.

.EXAMPLE
    Get-AdDirectorySession
#>
function Get-AdDirectorySession {
    [CmdletBinding()]
    [OutputType('IdEntity.AdSession')]
    param(
        [Parameter()]
        [switch]$Default
    )
    process {
        if ($Default) {
            if ($script:IdEntityDefaultAdSessionKey -and $script:IdEntityAdSessions.ContainsKey($script:IdEntityDefaultAdSessionKey)) {
                $record = $script:IdEntityAdSessions[$script:IdEntityDefaultAdSessionKey]
                $record | Add-Member -Force -NotePropertyName IsDefault -NotePropertyValue $true
                return $record
            }
            return
        }
        $records = @($script:IdEntityAdSessions.Values) | Sort-Object CreatedAtUtc
        foreach ($record in $records) {
            $record | Add-Member -Force -NotePropertyName IsDefault -NotePropertyValue ($record.Key -eq $script:IdEntityDefaultAdSessionKey)
            Write-Output $record
        }
    }
}
