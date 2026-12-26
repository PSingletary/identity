#Requires -Version 7.4

function New-IdEntityLdapConnection {
<#
.SYNOPSIS
    Creates the System.DirectoryServices.Protocols LdapConnection for one TLS
    attempt, with the platform-appropriate session options.

.DESCRIPTION
    Settable pre-connect options verified on both Windows and Unix:

      - Timeout, AutoBind, ProtocolVersion, ReferralChasing: everywhere.
      - SecureSocketLayer (LDAPS): everywhere.
      - VerifyServerCertificate callback: Windows only (the Unix
        LdapSessionOptions throws 0x51 before the connection exists); on Unix
        a warning explains the system-trust-store workaround.
      - QueryClientCertificate (TLS client cert for SASL EXTERNAL): set by the
        caller via the ClientCertificates collection / -ClientCertificate.
#>
    [CmdletBinding()]
    [OutputType([System.DirectoryServices.Protocols.LdapConnection])]
    param(
        [Parameter(Mandatory)]
        [string]$Server,
        [Parameter(Mandatory)]
        [int]$Port,
        # Anonymous | Basic | Negotiate | External
        [Parameter(Mandatory)]
        [string]$AuthType,
        [Parameter(Mandatory)]
        [IdEntityTlsAttempt]$Attempt,
        [Parameter(Mandatory)]
        [IdEntityAdSessionOption]$Option
    )
    process {
        $identifier = [System.DirectoryServices.Protocols.LdapDirectoryIdentifier]::new($Server, $Port)
        $auth = [System.DirectoryServices.Protocols.AuthType]::$AuthType
        $connection = [System.DirectoryServices.Protocols.LdapConnection]::new($identifier, $null, $auth)
        $connection.AutoBind = $false
        $connection.Timeout = [timespan]::FromSeconds($Option.OperationTimeoutSeconds)

        foreach ($setting in @(
                @{ Name = 'ProtocolVersion'; Value = 3 },
                @{ Name = 'ReferralChasing'; Value = $Option.ReferralChasing }
            )) {
            try {
                $connection.SessionOptions.($setting.Name) = $setting.Value
            }
            catch {
                Write-Verbose ("Could not set SessionOptions.{0}: {1}" -f $setting.Name, $_.Exception.Message)
            }
        }

        if ($Attempt.UseSsl) {
            $connection.SessionOptions.SecureSocketLayer = $true
        }

        $validator = New-IdEntityCertificateValidator -Option $Option
        if ($validator) {
            try {
                $connection.SessionOptions.VerifyServerCertificate = $validator
            }
            catch {
                Write-Warning @'
This platform (.NET Unix LDAP) cannot set the certificate validation callback
pre-connect. Options: (1) trust the directory CA in the SYSTEM trust store
  security add-trusted-cert -d -r trustRoot -k /Library/Keychains/System.keychain ca.pem
or (2) connect from Windows, where the callback is honored.
'@
            }
        }
        return $connection
    }
}
