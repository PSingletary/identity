#Requires -Version 7.4
<#
.SYNOPSIS
    Validates a credential by attempting a FRESH bind against the domain
    controller (no impersonation, no token reuse - forestall.io pattern).

.DESCRIPTION
    Returns $true when the credential binds successfully, $false when the
    server rejects it (invalid credentials). Infrastructure failures
    (unreachable server, TLS problems) still throw, so a $false is always a
    genuine authentication failure.

    By default this performs a Basic (simple) bind over TLS against the
    session's server; the same plaintext refusal rules as Connect-AdDirectory
    apply (-AllowUnencrypted to override).

.EXAMPLE
    Test-AdCredential -Credential (Get-Credential)
#>
function Test-AdCredential {
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [pscredential]$Credential,
        [string]$Server,
        [ValidateSet('Auto', 'Ldaps', 'StartTls', 'None')]
        [string]$TlsMode,
        [int]$Port,
        [switch]$AllowUnencrypted,
        [object]$Session
    )
    process {
        $activeServer = $Server
        if (-not $activeServer) {
            $activeSession = Get-IdEntityActiveSession -Session $Session
            $activeServer = $activeSession.Server
            if (-not $TlsMode) { $TlsMode = $activeSession.TlsMode }
        }
        if (-not $TlsMode) { $TlsMode = 'Ldaps' }

        $options = ConvertFrom-IdEntitySessionOption -SessionOption @{ OperationTimeoutSeconds = 15 }
        $attempts = Resolve-IdEntityTlsPlan -TlsMode $TlsMode -Port $Port -AuthType 'Basic' -AllowUnencrypted:$AllowUnencrypted.IsPresent
        foreach ($attempt in $attempts) {
            try {
                $connection = New-IdEntityLdapConnection -Server $activeServer -Port $attempt.Port -AuthType 'Basic' -Attempt $attempt -Option $options
                $networkCredential = [System.Net.NetworkCredential]::new($Credential.UserName, $Credential.Password)
                $connection.Bind($networkCredential)
                if ($connection -is [System.IDisposable]) { $connection.Dispose() }
                return $true
            }
            catch {
                # PowerShell wraps method exceptions (and test fakes throw
                # through ScriptMethodRuntimeException); walk the chain.
                $ldapError = $_.Exception
                while ($null -ne $ldapError -and $ldapError -isnot [System.DirectoryServices.Protocols.LdapException]) {
                    $ldapError = $ldapError.InnerException
                }
                if ($null -eq $ldapError) { throw }
                $wireCode = $ldapError.ErrorCode
                if ($wireCode -eq 49) {
                    # Genuine authentication failure.
                    if ($connection -is [System.IDisposable]) { $connection.Dispose() }
                    return $false
                }
                Write-Verbose ("Attempt {0}({1}) failed with code {2}; trying the next TLS mode." -f $attempt.Mode, $attempt.Port, $wireCode)
                if ($connection -is [System.IDisposable]) { $connection.Dispose() }
            }
        }
        throw (ConvertTo-IdEntityErrorRecord -Message ("Could not validate the credential against '{0}': the server was unreachable or refused the bind on every TLS mode tried." -f $activeServer) -ErrorId 'IdEntityCredentialTestFailed' -Category ConnectionError -TargetObject $activeServer)
    }
}
