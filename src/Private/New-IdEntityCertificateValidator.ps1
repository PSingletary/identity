#Requires -Version 7.4

function New-IdEntityCertificateValidator {
<#
.SYNOPSIS
    Builds the VerifyServerCertificateCallback delegate used for LDAPS/StartTLS
    certificate validation.

.DESCRIPTION
    - SkipCertificateValidation: accept any server certificate (labs only).
    - CertificateAuthorityPath: returns a VerifyServerCertificateCallback that
      validates the chain against the given CA file (PEM chain or DER, all
      certificates in the file trusted as roots, X509ChainTrustMode
      CustomRootTrust, revocation not checked) AND verifies the server
      hostname against the certificate's Subject Alternative Names:
      DNS SANs case-insensitively, a wildcard (*.example.com) covering exactly
      one left-most label, and IP SANs when the server name is an IP literal.
      If the certificate has no SAN extension, the Subject CN is used. The
      callback returns $true only when both chain and hostname pass and
      returns $false on any failure or exception (fail closed). A missing,
      unreadable, or empty CA file throws IdEntityCaCertificateNotFound when
      the validator is created.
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
        return [System.DirectoryServices.Protocols.VerifyServerCertificateCallback] { param($connection, $certificate) $true }
    }
    if ($Option.CertificateAuthorityPath) {
        $caPath = $Option.CertificateAuthorityPath
        if (-not (Test-Path -LiteralPath $caPath)) {
            throw (ConvertTo-IdEntityErrorRecord -Message ("Certificate authority file not found: '{0}'." -f $caPath) -ErrorId 'IdEntityCaCertificateNotFound' -Category ObjectNotFound -TargetObject $caPath)
        }
        $authorities = [System.Security.Cryptography.X509Certificates.X509Certificate2Collection]::new()
        try {
            $rawBytes = [System.IO.File]::ReadAllBytes($caPath)
            $looksPem = [System.Text.Encoding]::ASCII.GetString($rawBytes).Contains('-----BEGIN CERTIFICATE-----')
            if ($looksPem) {
                $authorities.ImportFromPemFile($caPath)
            }
            else {
                [void]$authorities.Add([System.Security.Cryptography.X509Certificates.X509Certificate2]::new($caPath))
            }
        }
        catch {
            throw (ConvertTo-IdEntityErrorRecord -Message ("Certificate authority file '{0}' could not be loaded: {1}" -f $caPath, $_.Exception.Message) -ErrorId 'IdEntityCaCertificateNotFound' -Category InvalidData -TargetObject $caPath)
        }
        if ($authorities.Count -eq 0) {
            throw (ConvertTo-IdEntityErrorRecord -Message ("Certificate authority file '{0}' contained no certificates." -f $caPath) -ErrorId 'IdEntityCaCertificateNotFound' -Category InvalidData -TargetObject $caPath)
        }
        $callback = {
            param($connection, $certificate)
            try {
                $presented = if ($certificate -is [System.Security.Cryptography.X509Certificates.X509Certificate2]) {
                    $certificate
                }
                else {
                    [System.Security.Cryptography.X509Certificates.X509Certificate2]::new($certificate)
                }
                if ($null -eq $presented) { return $false }

                # Server name from the LdapDirectoryIdentifier. The property is
                # ServerName on Windows; the Unix runtime exposes Servers.
                $serverName = ''
                $directory = $null
                if ($null -ne $connection -and $null -ne $connection.PSObject.Properties['Directory']) {
                    $directory = $connection.Directory
                }
                if ($null -ne $directory) {
                    foreach ($propertyName in @('ServerName', 'HostName')) {
                        $property = $directory.PSObject.Properties[$propertyName]
                        if ($null -ne $property -and -not [string]::IsNullOrWhiteSpace([string]$property.Value)) {
                            $serverName = [string]$property.Value
                            break
                        }
                    }
                    if (-not $serverName) {
                        $serversProperty = $directory.PSObject.Properties['Servers']
                        if ($null -ne $serversProperty -and $null -ne $serversProperty.Value) {
                            $servers = @($serversProperty.Value)
                            if ($servers.Count -gt 0) { $serverName = [string]$servers[0] }
                        }
                    }
                }
                if ([string]::IsNullOrWhiteSpace($serverName)) { return $false }
                $serverName = $serverName.Trim().TrimEnd('.')

                # 1. Certificate chain must build to one of the configured CAs.
                $chainOk = $false
                $chain = [System.Security.Cryptography.X509Certificates.X509Chain]::new()
                try {
                    $chain.ChainPolicy.TrustMode = [System.Security.Cryptography.X509Certificates.X509ChainTrustMode]::CustomRootTrust
                    $chain.ChainPolicy.RevocationMode = [System.Security.Cryptography.X509Certificates.X509RevocationMode]::NoCheck
                    $chain.ChainPolicy.CustomTrustStore.Clear()
                    foreach ($authority in $authorities) {
                        [void]$chain.ChainPolicy.CustomTrustStore.Add($authority)
                    }
                    $chainOk = $chain.Build($presented)
                }
                finally {
                    $chain.Dispose()
                }
                if (-not $chainOk) { return $false }

                # 2. Hostname must match a SAN (DNS or IP); fall back to CN only
                #    when the certificate has no SAN extension at all.
                $dnsNames = [System.Collections.Generic.List[string]]::new()
                $ipAddresses = [System.Collections.Generic.List[System.Net.IPAddress]]::new()
                $sanExtension = $null
                foreach ($extension in $presented.Extensions) {
                    if ($null -ne $extension.Oid -and $extension.Oid.Value -eq '2.5.29.17') {
                        $sanExtension = $extension
                        break
                    }
                }
                if ($null -ne $sanExtension) {
                    $san = [System.Security.Cryptography.X509Certificates.X509SubjectAlternativeNameExtension]::new($sanExtension.RawData)
                    foreach ($dnsName in $san.EnumerateDnsNames()) {
                        if ($null -ne $dnsName) { $dnsNames.Add([string]$dnsName) }
                    }
                    foreach ($ipAddress in $san.EnumerateIPAddresses()) {
                        if ($null -ne $ipAddress) { $ipAddresses.Add($ipAddress) }
                    }
                }
                else {
                    $subjectMatch = [regex]::Match([string]$presented.Subject, '(?i)(?:^|,)\s*CN=(?<cn>(?:[^,\\]|\\.)+)')
                    if ($subjectMatch.Success) {
                        $dnsNames.Add($subjectMatch.Groups['cn'].Value.Trim().Trim('"'))
                    }
                }

                $hostMatched = $false
                $serverIp = $null
                $parsedIp = $null
                if ([System.Net.IPAddress]::TryParse($serverName, [ref]$parsedIp)) { $serverIp = $parsedIp }
                if ($null -ne $serverIp) {
                    foreach ($ipAddress in $ipAddresses) {
                        if ($ipAddress.Equals($serverIp)) { $hostMatched = $true; break }
                    }
                }
                if (-not $hostMatched) {
                    $serverLower = $serverName.ToLowerInvariant()
                    $serverLabelCount = @($serverLower -split '\.').Count
                    foreach ($dnsName in $dnsNames) {
                        $candidate = $dnsName.Trim().TrimEnd('.').ToLowerInvariant()
                        if (-not $candidate) { continue }
                        if ($candidate -eq $serverLower) { $hostMatched = $true; break }
                        if ($candidate.StartsWith('*.')) {
                            # Wildcard covers exactly one left-most label.
                            $suffix = $candidate.Substring(2)
                            $suffixLabelCount = @($suffix -split '\.').Count
                            if ($serverLabelCount -eq ($suffixLabelCount + 1)) {
                                $tail = (@($serverLower -split '\.')[1..($serverLabelCount - 1)] -join '.')
                                if ($tail -eq $suffix) { $hostMatched = $true; break }
                            }
                        }
                    }
                }
                return $hostMatched
            }
            catch {
                return $false
            }
        }.GetNewClosure()
        return [System.DirectoryServices.Protocols.VerifyServerCertificateCallback]$callback
    }
    return $null
}
