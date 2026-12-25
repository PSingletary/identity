#Requires -Version 7.4
<#
.SYNOPSIS
    Rebuilds a broken AD session (e.g. after LdapException 0x51 - server
    unavailable) from the record's stored connection parameters, rebinding
    with the stored credential. Used transparently by request cmdlets.
#>
function Repair-IdEntityAdSession {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Record
    )
    process {
        if ($Record.Connection -and $Record.Connection -is [System.IDisposable]) {
            try { $Record.Connection.Dispose() } catch { Write-Verbose "Disposing the broken connection failed: $($_.Exception.Message)" }
        }
        $attempt = [IdEntityTlsAttempt]::new(
            $Record.TlsMode,
            $Record.Port,
            ($Record.TlsMode -eq 'Ldaps'),
            ($Record.TlsMode -eq 'StartTls'))
        $connection = New-IdEntityLdapConnection -Server $Record.Server -Port $Record.Port -AuthType $Record.AuthType -Attempt $attempt -Option $Record.Options
        Invoke-IdEntityLdapBind -Connection $connection -Attempt $attempt -AuthType $Record.AuthType -Credential $Record.Credential -Server $Record.Server
        $Record.Connection = $connection
        $Record.CreatedAtUtc = [datetimeoffset]::UtcNow
        Write-Verbose ("Session '{0}' reconnected after a server-unavailable error." -f $Record.Key)
        return $Record
    }
}
