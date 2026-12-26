#Requires -Version 7.4

function New-IdEntityCertificateValidator {
<#
.SYNOPSIS
    Builds the VerifyServerCertificateCallback delegate used for LDAPS/StartTLS
    certificate validation.

.DESCRIPTION
    - SkipCertificateValidation: accept any server certificate (labs only).
    - CertificateAuthorityPath: validate the chain against a specific CA
      (PEM or DER file) using X509ChainTrustMode CustomRootTrust.
    - Neither: return $null so the platform default (system trust store)
      applies.

    NOTE (Unix limitation, verified against .NET 10/pwsh 7.5 on macOS): the
    Unix LdapSessionOptions throws for VerifyServerCertificate before the
    connection exists, so this callback can only take effect on Windows. On
    macOS/Linux, trust the CA in the SYSTEM trust store instead, e.g.:
      security add-trusted-cert -d -r trustRoot -k /Library/Keychains/System.keychain ca.pem
#>
    [CmdletBinding()]
    [OutputType([System.DirectoryServices.Protocols.VerifyServerCertificateCallback])]
    param(
        [Parameter(Mandatory)]
        [IdEntityAdSessionOption]$Option
    )
    if ($Option.SkipCertificateValidation -and -not $Option.CertificateAuthorityPath) {
        Write-Warning 'LDAP certificate validation is DISABLED (-SkipCertificateValidation). Do not use this against production directory servers.'
        return [System.DirectoryServices.Protocols.VerifyServerCertificateCallback] { param($certificate, $chain, $sslPolicyErrors) $true }
    }
    if ($Option.CertificateAuthorityPath) {
        if (-not (Test-Path -LiteralPath $Option.CertificateAuthorityPath)) {
            throw (ConvertTo-IdEntityErrorRecord -Message ("Certificate authority file not found: '{0}'." -f $Option.CertificateAuthorityPath) -ErrorId 'IdEntityCaCertificateNotFound' -Category ObjectNotFound -TargetObject $Option.CertificateAuthorityPath)
        }
        $caPath = $Option.CertificateAuthorityPath
        return [System.DirectoryServices.Protocols.VerifyServerCertificateCallback] {
            param($certificate, $chain, $sslPolicyErrors)
            $certificate2 = [System.Security.Cryptography.X509Certificates.X509Certificate2]::new($certificate)
            $authority = $null
            try {
                $authority = [System.Security.Cryptography.X509Certificates.X509Certificate2]::CreateFromPemFile($caPath)
            }
            catch {
                $authority = [System.Security.Cryptography.X509Certificates.X509Certificate2]::new($caPath)
            }
            $chain.ChainPolicy.TrustMode = [System.Security.Cryptography.X509Certificates.X509ChainTrustMode]::CustomRootTrust
            $chain.ChainPolicy.CustomTrustStore.Clear()
            $chain.ChainPolicy.CustomTrustStore.Add($authority)
            $chain.ChainPolicy.RevocationMode = [System.Security.Cryptography.X509Certificates.X509RevocationMode]::NoCheck
            return $chain.Build($certificate2)
        }
    }
    return $null
}
