#Requires -Version 7.4

function Invoke-IdEntityLdapBind {
<#
.SYNOPSIS
    Performs the StartTLS step (Windows) and the LDAP bind, mapping failures to
    actionable IdEntity errors.

.DESCRIPTION
    Auth handling:

      - Anonymous / External: Bind() with the credentials configured at
        connection creation (none).
      - Basic: simple bind with the -Credential's NetworkCredential
        (DOMAIN\user or user@domain both work against AD).
      - Negotiate: with -Credential binds as that identity; without, binds as
        the current identity - on macOS/Linux this uses the existing Kerberos
        ticket (kinit user@REALM) via GSSAPI; on Windows it uses SSPI.

    Errors are wrapped in IdEntityLdapException (ResultCode, ServerName) and
    surfaced as terminating IdEntityLdapError ErrorRecords.
#>
    [CmdletBinding()]
    param(
        # Typed loosely ([object], not LdapConnection) so Pester mocks can
        # substitute a fake connection in the domain-free unit tests.
        [Parameter(Mandatory)]
        [object]$Connection,
        [Parameter(Mandatory)]
        [IdEntityTlsAttempt]$Attempt,
        [Parameter(Mandatory)]
        [ValidateSet('Basic', 'Negotiate', 'Anonymous', 'External')]
        [string]$AuthType,
        [pscredential]$Credential,
        [string]$Server
    )
    process {
        try {
            if ($Attempt.UseStartTls) {
                # Public StartTransportLayerSecurity exists on the Windows
                # implementation only; Resolve-IdEntityTlsPlan already
                # refuses StartTls on Unix.
                $Connection.StartTransportLayerSecurity()
            }
            switch ($AuthType) {
                'Anonymous' { $Connection.Bind() }
                'External' { $Connection.Bind() }
                'Basic' {
                    if (-not $Credential) {
                        throw (ConvertTo-IdEntityErrorRecord -Message 'Basic authentication requires -Credential.' -ErrorId 'IdEntityCredentialRequired' -Category InvalidArgument -TargetObject $AuthType)
                    }
                    $networkCredential = [System.Net.NetworkCredential]::new($Credential.UserName, $Credential.Password)
                    $Connection.Bind($networkCredential)
                }
                'Negotiate' {
                    if ($Credential) {
                        $networkCredential = [System.Net.NetworkCredential]::new($Credential.UserName, $Credential.Password)
                        $Connection.Bind($networkCredential)
                    }
                    else {
                        # Current identity: SSPI on Windows, GSSAPI with the
                        # existing kinit ticket on macOS/Linux.
                        $Connection.Bind()
                    }
                }
            }
        }
        catch [System.DirectoryServices.Protocols.DirectoryOperationException] {
            throw (ConvertTo-IdEntityErrorRecord -Message ("The directory server rejected the request: {0}" -f $_.Exception.Message) -ErrorId 'IdEntityDirectoryError' -Category InvalidOperation -TargetObject $Server)
        }
        catch [System.TimeoutException] {
            throw (ConvertTo-IdEntityErrorRecord -Message ("LDAP bind to '{0}' timed out. The server may be unreachable or the port wrong; raise OperationTimeoutSeconds via -SessionOption if needed." -f $Server) -ErrorId 'IdEntityLdapTimeout' -Category ConnectionError -TargetObject $Server)
        }
        catch {
            # PowerShell can wrap the underlying LdapException in runtime
            # wrappers (MethodInvocationException / ScriptMethodRuntimeException);
            # walk the chain so no LDAP failure escapes the mapping.
            $ldapError = $_.Exception
            while ($null -ne $ldapError -and $ldapError -isnot [System.DirectoryServices.Protocols.LdapException]) {
                $ldapError = $ldapError.InnerException
            }
            if ($null -eq $ldapError) { throw }
            $wireCode = $ldapError.ErrorCode
            $friendly = Get-IdEntityLdapResultMessage -ResultCode $wireCode
            $wrapped = [IdEntityLdapException]::new(("LDAP bind failed (result code {0}): {1}" -f $wireCode, $friendly), $ldapError)
            $wrapped.ResultCode = $wireCode
            $wrapped.ServerName = $Server
            throw (ConvertTo-IdEntityErrorRecord -Message $wrapped.Message -ErrorId 'IdEntityLdapError' -Category ConnectionError -TargetObject $Server)
        }
    }
}
