#Requires -Version 7.4

function Connect-AdDirectory {
<#
.SYNOPSIS
    Creates a cross-platform LDAP session to an Active Directory domain
    controller.

.DESCRIPTION
    Connects using System.DirectoryServices.Protocols (ships with PowerShell
    7 on macOS, Linux, and Windows) - no RSAT, no ADSI.

    TLS modes:

      - Ldaps    : LDAPS on 636 (or -Port). Recommended, works everywhere.
      - StartTls : StartTLS on 389. Windows only (the .NET Unix implementation
                   has no public StartTransportLayerSecurity).
      - Auto     : LDAPS only on macOS/Linux (mirrors Maester's Auto
                   behavior); LDAPS then StartTLS on Windows.
      - None     : plaintext LDAP on 389.

    Auth types:

      - Negotiate (default): Kerberos via GSSAPI using the existing ticket on
        macOS/Linux (kinit user@REALM first) or SSPI on Windows; with
        -Credential binds as that identity instead.
      - Basic: simple bind with -Credential. REFUSED without TLS unless
        -AllowUnencrypted acknowledges the cleartext risk.
      - Anonymous: read-only anonymous bind where the DC allows it.

    When -Server is omitted, the DC is auto-discovered via DNS SRV
    (_ldap._tcp.dc._msdcs.<domain>) in pure .NET UDP.

    Certificate validation: on Windows, -SessionOption
    CertificateAuthorityPath / SkipCertificateValidation are honored via the
    VerifyServerCertificate callback. On macOS/Linux .NET does not allow
    setting the callback pre-connect - import the CA into the SYSTEM trust
    store instead (see docs/AUTH-MATRIX.md).

.PARAMETER Server
    The domain controller to connect to, as a host name or URI (for example
    dc01.corp.example.com). Omit to use the session or DNS SRV
    auto-discovery.
.PARAMETER Domain
    The target AD domain for the connection.
.PARAMETER Port
    Override the LDAP port. Defaults to 389 (636 for Ldaps).
.PARAMETER TlsMode
    Channel security for the connection: Ldaps (implicit TLS on port 636),
    StartTls (negotiated TLS upgrade on port 389), or None (plaintext; on
    Unix, Negotiate is unavailable so Basic needs -AllowUnencrypted).
.PARAMETER AuthType
    Bind type: Negotiate (default) or Basic. Basic requires an encrypted
    channel unless -AllowUnencrypted is passed.
.PARAMETER Credential
    The PSCredential used to bind to the directory. Simple binds carrying
    this credential are only permitted over an encrypted channel (LDAPS or
    StartTLS) unless -AllowUnencrypted is passed.
.PARAMETER ClientCertificate
    A TLS client certificate (X509Certificate2) presented for TLS
    certificate-based authentication.
.PARAMETER AllowUnencrypted
    Explicitly permit a plaintext credential over an unencrypted channel.
    Security hazard: the password travels in cleartext.
.PARAMETER SessionOption
    Advanced connection options from New-AdDirectorySessionOption, e.g.
    timeouts and referral chasing.
.EXAMPLE
    Connect-AdDirectory -Server dc01.corp.example.com -TlsMode Ldaps -AuthType Basic -Credential (Get-Credential)

.EXAMPLE
    Connect-AdDirectory -Domain corp.example.com   # DNS SRV discovery + Negotiate via kinit ticket
#>
    [CmdletBinding()]
    [OutputType('IdEntity.AdSession')]
    param(
        # Domain controller hostname. Optional if -Domain is given (SRV discovery).
        [Parameter()]
        [string]$Server,
        # AD DNS domain name, used for SRV-based DC discovery when -Server is omitted.
        [Parameter()]
        [string]$Domain,
        # Optional explicit port; defaults follow the TLS mode (Ldaps 636, others 389).
        [Parameter()]
        [ValidateRange(1, 65535)]
        [int]$Port,
        [Parameter()]
        [ValidateSet('Auto', 'Ldaps', 'StartTls', 'None')]
        [string]$TlsMode = 'Auto',
        [Parameter()]
        [ValidateSet('Basic', 'Negotiate', 'Anonymous')]
        [string]$AuthType = 'Negotiate',
        # Credential for Basic/Negotiate binds. DOMAIN\user or user@domain both work.
        [Parameter()]
        [pscredential]$Credential,
        # TLS client certificate for SASL EXTERNAL authentication (Windows only).
        [Parameter()]
        [System.Security.Cryptography.X509Certificates.X509Certificate2]$ClientCertificate,
        # Explicit acknowledgement allowing a cleartext simple bind (refused otherwise).
        [Parameter()]
        [switch]$AllowUnencrypted,
        # @{ OperationTimeoutSeconds = 30; PageSize = 1000; ReferralChasing = 'None'; CertificateAuthorityPath = ''; SkipCertificateValidation = $false }
        [Parameter()]
        [object]$SessionOption
    )
    process {
        if (-not $Server -and -not $Domain) {
            throw (ConvertTo-IdEntityErrorRecord -Message 'Specify -Server (a domain controller) or -Domain (for DNS SRV auto-discovery).' -ErrorId 'IdEntityServerOrDomainRequired' -Category InvalidArgument)
        }
        $options = ConvertFrom-IdEntitySessionOption -SessionOption $SessionOption
        if (-not $Server) {
            $Server = Resolve-AdDomainController -Domain $Domain -ErrorAction SilentlyContinue | Select-Object -First 1
            if (-not $Server) {
                throw (ConvertTo-IdEntityErrorRecord -Message ("No domain controller could be discovered for domain '{0}' via DNS SRV (_ldap._tcp.dc._msdcs.{0}). Pass -Server directly." -f $Domain) -ErrorId 'IdEntityNoDomainControllerFound' -Category ConnectionError -TargetObject $Domain)
            }
            Write-Verbose ("Auto-discovered domain controller '{0}' via DNS SRV." -f $Server)
        }

        $effectiveAuth = if ($ClientCertificate) { 'External' } else { $AuthType }
        if ($effectiveAuth -eq 'Basic' -and -not $Credential) {
            throw (ConvertTo-IdEntityErrorRecord -Message 'Basic authentication requires -Credential (e.g. (Get-Credential)).' -ErrorId 'IdEntityCredentialRequired' -Category InvalidArgument -TargetObject $AuthType)
        }
        if ($effectiveAuth -eq 'External' -and -not $IsWindows) {
            throw (ConvertTo-IdEntityErrorRecord -Message 'SASL EXTERNAL (client-certificate) authentication requires the Windows implementation of System.DirectoryServices.Protocols. On macOS/Linux use -AuthType Basic over -TlsMode Ldaps, or Negotiate with a Kerberos ticket.' -ErrorId 'IdEntityExternalAuthNotSupportedOnUnix' -Category NotImplemented -TargetObject $AuthType)
        }

        # Validates the plaintext guard; resolves ports and the Auto fallback list.
        $attempts = Resolve-IdEntityTlsPlan -TlsMode $TlsMode -Port $Port -AuthType $effectiveAuth -AllowUnencrypted:$AllowUnencrypted.IsPresent

        $userName = if ($Credential) { $Credential.UserName } elseif ($effectiveAuth -eq 'Anonymous') { 'anonymous' } else { if ($IsWindows) { $env:USERNAME } else { $env:USER }; if (-not $userName) { 'current' } }

        $failureMessages = [System.Collections.Generic.List[string]]::new()
        $lastError = $null
        foreach ($attempt in $attempts) {
            try {
                $connection = New-IdEntityLdapConnection -Server $Server -Port $attempt.Port -AuthType $effectiveAuth -Attempt $attempt -Option $options
                if ($ClientCertificate) {
                    $connection.ClientCertificates.Add($ClientCertificate)
                }
                Invoke-IdEntityLdapBind -Connection $connection -Attempt $attempt -AuthType $effectiveAuth -Credential $Credential -Server $Server
                $record = [pscustomobject]@{
                    PSTypeName   = 'IdEntity.AdSession'
                    Server       = $Server
                    Port         = $attempt.Port
                    TlsMode      = $attempt.Mode
                    AuthType     = $effectiveAuth
                    Domain       = $Domain
                    UserName     = $userName
                    Credential   = $Credential
                    Options      = $options
                    Connection   = $connection
                    CreatedAtUtc = [datetimeoffset]::UtcNow
                }
                Register-IdEntityAdSession -Record $record
                # Return the pipeline view WITHOUT the Credential property
                # (SEC-04): the credential stays on the internal pool record
                # for transparent reconnect, never on user-visible objects.
                $view = New-IdEntityAdSessionView -Record $record
                $view | Add-Member -Force -NotePropertyName IsDefault -NotePropertyValue ($record.Key -eq $script:IdEntityDefaultAdSessionKey)
                Write-Verbose ("Connected to {0}:{1} (TLS: {2}, auth: {3})." -f $Server, $attempt.Port, $attempt.Mode, $effectiveAuth)
                return $view
            }
            catch {
                $lastError = $_
                $failureMessages.Add(("{0}({1}): {2}" -f $attempt.Mode, $attempt.Port, $_.Exception.Message))
                Write-Verbose ("Attempt {0}({1}) failed: {2}" -f $attempt.Mode, $attempt.Port, $_.Exception.Message)
            }
        }
        if ($attempts.Count -gt 1) {
            throw (ConvertTo-IdEntityErrorRecord -Message ("Could not connect to '{0}'. Tried: {1}" -f $Server, ($failureMessages -join ' | ')) -ErrorId 'IdEntityConnectionFailed' -Category ConnectionError -TargetObject $Server)
        }
        throw $lastError
    }
}
