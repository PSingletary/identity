#Requires -Version 7.4
<#
    Shared, domain-free test fixtures for the IdEntity Pester suites.

    Dot-source from a BeforeAll block AFTER the IdEntity module is imported:

        . (Join-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -ChildPath 'Fakes/TestHelpers.ps1')

    Contains:
      - duck-typed SearchResultEntry / SearchResultAttribute / paging-response fakes
        (same shape the Private LDAP layer reads: Name/GetValues/TestValues,
        DistinguishedName/Attributes, Entries/Controls/Cookie)
      - an in-memory AD session record (no connection is ever opened)
      - cross-platform .NET certificate builders (CertificateRequest; no openssl
        binary, no New-SelfSignedCertificate, works on macOS/Linux/Windows)
      - an LdapConnection factory that never connects (and bridges the
        LdapDirectoryIdentifier.ServerName vs .Servers API difference between
        .NET 8/9 and .NET 10)
#>

function New-TestFakeAttribute {
    param(
        [Parameter(Mandatory)]
        [string]$Name,
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        $Values
    )
    $attribute = [pscustomobject]@{ Name = $Name; TestValues = $Values }
    Add-Member -InputObject $attribute -MemberType ScriptMethod -Name GetValues -Value {
        param($type)
        # Comma-wrap single byte[]/string values so PowerShell's pipeline
        # unrolling does not flatten them into loose bytes/characters.
        if ($this.TestValues -is [byte[]] -or $this.TestValues -is [string]) {
            , $this.TestValues
        }
        else {
            $this.TestValues
        }
    }
    $attribute
}

function New-TestFakeEntry {
    param(
        [Parameter(Mandatory)]
        [string]$DistinguishedName,
        [Parameter()]
        [object[]]$Attributes = @()
    )
    [pscustomobject]@{ DistinguishedName = $DistinguishedName; Attributes = $Attributes }
}

function New-TestFakeSearchResponse {
    param(
        [Parameter()]
        [object[]]$Entries = @(),
        [Parameter()]
        [byte[]]$Cookie = @(),
        [switch]$NoPagingControl
    )
    if ($NoPagingControl) {
        return [pscustomobject]@{ Entries = $Entries; Controls = @() }
    }
    [pscustomobject]@{ Entries = $Entries; Controls = @([pscustomobject]@{ Cookie = $Cookie }) }
}

function New-TestAdSessionRecord {
    param(
        [string]$Server = 'dc01.corp.example.com'
    )
    # Options is a plain object (not [IdEntityAdSessionOption]) so this helper
    # works wherever the module-defined class is not visible; the read/write
    # code only reads Options.PageSize.
    [pscustomobject]@{
        Server     = $Server
        Port       = 636
        TlsMode    = 'Ldaps'
        AuthType   = 'Anonymous'
        UserName   = 'anonymous'
        Options    = [pscustomobject]@{
            PageSize                = 1000
            OperationTimeoutSeconds = 30
            ReferralChasing         = 'None'
            CertificateAuthorityPath = ''
            SkipCertificateValidation = $false
        }
        Connection = [pscustomobject]@{ Disposed = $false }
        Key        = 'test-session-key'
    }
}

function New-TestCertificateAuthority {
    param(
        [string]$Subject = 'CN=IdEntity Test Root CA'
    )
    $now = [System.DateTimeOffset]::UtcNow
    $key = [System.Security.Cryptography.RSA]::Create(2048)
    $request = [System.Security.Cryptography.X509Certificates.CertificateRequest]::new(
        $Subject,
        $key,
        [System.Security.Cryptography.HashAlgorithmName]::SHA256,
        [System.Security.Cryptography.RSASignaturePadding]::Pkcs1)
    $request.CertificateExtensions.Add(
        [System.Security.Cryptography.X509Certificates.X509BasicConstraintsExtension]::new($true, $false, 0, $true))
    $request.CertificateExtensions.Add(
        [System.Security.Cryptography.X509Certificates.X509KeyUsageExtension]::new(
            [System.Security.Cryptography.X509Certificates.X509KeyUsageFlags]::KeyCertSign -bor
            [System.Security.Cryptography.X509Certificates.X509KeyUsageFlags]::CrlSign,
            $true))
    $request.CertificateExtensions.Add(
        [System.Security.Cryptography.X509Certificates.X509SubjectKeyIdentifierExtension]::new($request.PublicKey, $false))
    return $request.CreateSelfSigned($now.AddDays(-1), $now.AddDays(365))
}

function New-TestLeafCertificate {
    param(
        [Parameter(Mandatory)]
        $Issuer,
        [Parameter(Mandatory)]
        [string]$Subject,
        [Parameter()]
        [string[]]$DnsNames = @(),
        [Parameter()]
        [string[]]$IpAddresses = @()
    )
    $now = [System.DateTimeOffset]::UtcNow
    $key = [System.Security.Cryptography.RSA]::Create(2048)
    $request = [System.Security.Cryptography.X509Certificates.CertificateRequest]::new(
        $Subject,
        $key,
        [System.Security.Cryptography.HashAlgorithmName]::SHA256,
        [System.Security.Cryptography.RSASignaturePadding]::Pkcs1)
    if (@($DnsNames).Count -gt 0 -or @($IpAddresses).Count -gt 0) {
        $subjectAlternativeNames = [System.Security.Cryptography.X509Certificates.SubjectAlternativeNameBuilder]::new()
        foreach ($dnsName in @($DnsNames)) {
            if ($dnsName) { $subjectAlternativeNames.AddDnsName($dnsName) }
        }
        foreach ($ipAddress in @($IpAddresses)) {
            if ($ipAddress) { $subjectAlternativeNames.AddIpAddress([System.Net.IPAddress]::Parse($ipAddress)) }
        }
        $request.CertificateExtensions.Add($subjectAlternativeNames.Build($false))
    }
    $request.CertificateExtensions.Add(
        [System.Security.Cryptography.X509Certificates.X509BasicConstraintsExtension]::new($false, $false, 0, $true))
    $issuerKeyIdentifier = @($Issuer.Extensions |
            Where-Object { $_ -is [System.Security.Cryptography.X509Certificates.X509SubjectKeyIdentifierExtension] }) |
        Select-Object -First 1
    if ($issuerKeyIdentifier) {
        $request.CertificateExtensions.Add(
            [System.Security.Cryptography.X509Certificates.X509AuthorityKeyIdentifierExtension]::CreateFromSubjectKeyIdentifier($issuerKeyIdentifier))
    }
    $serial = [byte[]]::new(8)
    [System.Security.Cryptography.RandomNumberGenerator]::Fill($serial)
    $serial[0] = $serial[0] -band 0x7F
    if ($serial[0] -eq 0) { $serial[0] = 1 }
    return $request.Create($Issuer, $now.AddDays(-1), $now.AddDays(30), $serial)
}

function New-TestLdapConnection {
    param(
        [Parameter(Mandatory)]
        [string]$Server,
        [int]$Port = 636
    )
    $identifier = [System.DirectoryServices.Protocols.LdapDirectoryIdentifier]::new($Server, $Port)
    $connection = [System.DirectoryServices.Protocols.LdapConnection]::new($identifier)
    # .NET 10 exposes LdapDirectoryIdentifier.ServerName; .NET 8/9 (pwsh 7.4/7.5)
    # exposes Servers[] instead. Add the property on older runtimes so product
    # code can read $connection.Directory.ServerName uniformly.
    $directory = $connection.Directory
    $hasServerName = @($directory.PSObject.Properties | Where-Object { $_.Name -eq 'ServerName' }).Count -gt 0
    if (-not $hasServerName) {
        Add-Member -InputObject $directory -MemberType NoteProperty -Name ServerName -Value $Server -Force
    }
    return $connection
}
