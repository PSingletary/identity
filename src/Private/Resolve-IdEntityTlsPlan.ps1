#Requires -Version 7.4

function Resolve-IdEntityTlsPlan {
<#
.SYNOPSIS
    Resolves a Connect-AdDirectory TLS mode into an ordered list of connection
    attempts (IdEntityTlsAttempt).

.DESCRIPTION
    TLS-first logic:

      - Ldaps    -> single attempt, LDAPS on 636 (or -Port), SecureSocketLayer.
      - StartTls -> single attempt, StartTLS on 389 (or -Port). Windows only:
                    .NET's Unix LdapConnection has no public
                    StartTransportLayerSecurity, so this is a platform error.
      - None     -> single plain attempt on 389 (or -Port).
      - Auto     -> LDAPS only on macOS/Linux (mirrors Maester's Auto
                    behavior); LDAPS then StartTLS on Windows.

    Plaintext guard: Basic auth with no TLS attempt at all is refused with a
    terminating error unless -AllowUnencrypted is passed.
#>
    [CmdletBinding()]
    [OutputType([IdEntityTlsAttempt[]])]
    param(
        [Parameter(Mandatory)]
        [ValidateSet('Auto', 'Ldaps', 'StartTls', 'None')]
        [string]$TlsMode,
        [Parameter()]
        [ValidateRange(0, 65535)]
        [int]$Port,
        [Parameter(Mandatory)]
        [ValidateSet('Basic', 'Negotiate', 'Anonymous', 'External')]
        [string]$AuthType,
        [switch]$AllowUnencrypted
    )
    $attempts = [System.Collections.Generic.List[IdEntityTlsAttempt]]::new()
    switch ($TlsMode) {
        'Ldaps' {
            $attempts.Add([IdEntityTlsAttempt]::new('Ldaps', $(if ($Port) { $Port } else { 636 }), $true, $false))
        }
        'StartTls' {
            if (-not $IsWindows) {
                throw (ConvertTo-IdEntityErrorRecord -Message ("StartTLS is not supported by .NET's System.DirectoryServices.Protocols on this platform (no public StartTransportLayerSecurity on the Unix implementation). Use -TlsMode Ldaps instead.") -ErrorId 'IdEntityStartTlsNotSupportedOnUnix' -Category NotImplemented -TargetObject $TlsMode)
            }
            $attempts.Add([IdEntityTlsAttempt]::new('StartTls', $(if ($Port) { $Port } else { 389 }), $false, $true))
        }
        'None' {
            $attempts.Add([IdEntityTlsAttempt]::new('None', $(if ($Port) { $Port } else { 389 }), $false, $false))
        }
        'Auto' {
            # macOS/Linux: LDAPS only (Maester Auto behavior). Windows: LDAPS, then StartTLS.
            $attempts.Add([IdEntityTlsAttempt]::new('Ldaps', $(if ($Port) { $Port } else { 636 }), $true, $false))
            if ($IsWindows) {
                $attempts.Add([IdEntityTlsAttempt]::new('StartTls', $(if ($Port) { $Port } else { 389 }), $false, $true))
            }
        }
    }

    # Plaintext guard: a simple bind without TLS sends the password in cleartext.
    if ($AuthType -eq 'Basic' -and -not $AllowUnencrypted) {
        $hasTls = $false
        foreach ($attempt in $attempts) {
            if ($attempt.UseSsl -or $attempt.UseStartTls) { $hasTls = $true }
        }
        if (-not $hasTls) {
            throw (ConvertTo-IdEntityErrorRecord -Message @'
Basic (simple bind) authentication without TLS would send the password in
cleartext, which modern domain controllers reject or audit as insecure.
Use -TlsMode Ldaps (recommended), -TlsMode Auto, or pass -AllowUnencrypted
to explicitly acknowledge the risk.
'@ -ErrorId 'IdEntityPlaintextBindRefused' -Category SecurityError -TargetObject $TlsMode)
        }
    }
    Write-Output -NoEnumerate $attempts.ToArray()
}
