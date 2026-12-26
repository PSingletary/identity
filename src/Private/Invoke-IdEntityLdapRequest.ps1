#Requires -Version 7.4

function Invoke-IdEntityLdapRequest {
<#
.SYNOPSIS
    Sends a DirectoryRequest over a session's connection, transparently
    reconnecting once when the server reports 0x51 (unavailable), and maps
    failures to actionable IdEntity errors.
#>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Session,
        [Parameter(Mandatory)]
        [object]$Request
    )
    process {
        try {
            return $Session.Connection.SendRequest($Request)
        }
        catch [System.DirectoryServices.Protocols.LdapException] {
            $wireCode = $_.Exception.ErrorCode
            if ($wireCode -eq 81 -or $wireCode -eq 0x51) {
                # Server unavailable: reconnect once with the stored
                # connection parameters and retry the request.
                Write-Verbose ("LDAP 0x51 (unavailable) from '{0}'; reconnecting once." -f $Session.Server)
                Repair-IdEntityAdSession -Record $Session
                try {
                    return $Session.Connection.SendRequest($Request)
                }
                catch [System.DirectoryServices.Protocols.LdapException] {
                    $wireCode = $_.Exception.ErrorCode
                }
                catch [System.ObjectDisposedException] {
                    $wireCode = 81
                }
            }
            $friendly = Get-IdEntityLdapResultMessage -ResultCode $wireCode
            $wrapped = [IdEntityLdapException]::new(("LDAP request failed (result code {0}): {1}" -f $wireCode, $friendly), $_.Exception)
            $wrapped.ResultCode = $wireCode
            $wrapped.ServerName = $Session.Server
            throw (ConvertTo-IdEntityErrorRecord -Message $wrapped.Message -ErrorId 'IdEntityLdapError' -Category ConnectionError -TargetObject $Session.Server)
        }
        catch [System.ObjectDisposedException] {
            Write-Verbose ("Connection to '{0}' was disposed; reconnecting once." -f $Session.Server)
            Repair-IdEntityAdSession -Record $Session
            try {
                return $Session.Connection.SendRequest($Request)
            }
            catch {
                throw (ConvertTo-IdEntityErrorRecord -Message ("LDAP request to '{0}' failed after reconnecting: {1}" -f $Session.Server, $_.Exception.Message) -ErrorId 'IdEntityLdapError' -Category ConnectionError -TargetObject $Session.Server)
            }
        }
        catch [System.DirectoryServices.Protocols.DirectoryOperationException] {
            throw (ConvertTo-IdEntityErrorRecord -Message ("The directory server rejected the request: {0}" -f $_.Exception.Message) -ErrorId 'IdEntityDirectoryError' -Category InvalidOperation -TargetObject $Session.Server)
        }
    }
}
