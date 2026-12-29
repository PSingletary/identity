#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
<#
    Regression tests for the AD targeting-safety review findings:

      AD-1  an -Identity that matches more than one object must be an error
            (IdEntityAmbiguousIdentity), never "pick the first match"
      AD-2  a distinguished-name identity must not skip the object type
            check (IdEntityObjectTypeMismatch); class filter fragments and
            the Test-IdEntityObjectClass helper
      AD-3  New-IdEntityCertificateValidator returns a real
            VerifyServerCertificateCallback delegate that validates the chain
            against the configured CA AND the server hostname (SAN DNS/IP,
            wildcard rules, CN fallback), failing closed on any exception

    Domain-free and cross-platform: LDAP transport is mocked, certificates
    are generated in-test with .NET CertificateRequest, and no LDAP
    connection is ever opened.
#>
BeforeAll {
    $moduleManifest = Join-Path -Path (Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent) -ChildPath 'src/IdEntity.psd1'
    Import-Module $moduleManifest -Force -ErrorAction Stop
    . (Join-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -ChildPath 'Fakes/TestHelpers.ps1')

    function Set-TestAdEntries {
        param([object[]]$Entries)
        InModuleScope -ModuleName IdEntity -Parameters @{ Entries = $Entries } {
            param($Entries)
            $script:adEntries = @($Entries)
        }
    }

    function Get-TestAdFilters {
        InModuleScope -ModuleName IdEntity { @($script:searchFilters) }
    }
}
AfterAll {
    Remove-Module -Name IdEntity -Force -ErrorAction SilentlyContinue
}

Describe 'AD-1 exact-match identity resolution' {
    BeforeEach {
        InModuleScope -ModuleName IdEntity {
            $script:IdEntityAdSessions.Clear()
            $script:IdEntityDefaultAdSessionKey = $null
            $script:adEntries = @()
            $script:searchFilters = [System.Collections.Generic.List[string]]::new()
            $script:deletedDns = [System.Collections.Generic.List[string]]::new()
            $script:testSession = [pscustomobject]@{
                Server     = 'dc01.corp.example.com'
                Options    = [IdEntityAdSessionOption]::new()
                Connection = [pscustomobject]@{ Disposed = $false }
                Key        = 'ad-safety-test-session'
            }
            Mock Get-IdEntityActiveSession { $script:testSession }
            Mock Get-IdEntityDefaultNamingContext { 'DC=corp,DC=example,DC=com' }
            Mock Invoke-IdEntityLdapSearch {
                [void]$script:searchFilters.Add([string]$Filter)
                return $script:adEntries
            }
            Mock Invoke-IdEntityLdapDelete {
                [void]$script:deletedDns.Add([string]$DistinguishedName)
            }
        }
    }

    It 'throws IdEntityAmbiguousIdentity and names both DNs when two objects match' {
        Set-TestAdEntries -Entries @(
            (New-TestFakeEntry -DistinguishedName 'CN=Dup One,OU=Users,DC=corp,DC=example,DC=com' -Attributes @(
                    (New-TestFakeAttribute -Name 'sAMAccountName' -Values @('dup')),
                    (New-TestFakeAttribute -Name 'objectClass' -Values @('top', 'person', 'user')),
                    (New-TestFakeAttribute -Name 'objectCategory' -Values @('CN=Person,CN=Schema,CN=Configuration,DC=corp,DC=example,DC=com')))),
            (New-TestFakeEntry -DistinguishedName 'CN=Dup Two,OU=Users,DC=corp,DC=example,DC=com' -Attributes @(
                    (New-TestFakeAttribute -Name 'sAMAccountName' -Values @('dup')),
                    (New-TestFakeAttribute -Name 'objectClass' -Values @('top', 'person', 'user')),
                    (New-TestFakeAttribute -Name 'objectCategory' -Values @('CN=Person,CN=Schema,CN=Configuration,DC=corp,DC=example,DC=com'))))
        )
        $errorRecord = $null
        try {
            InModuleScope -ModuleName IdEntity { Get-IdEntityAdObjectDn -Session $script:testSession -Identity 'dup' }
        }
        catch {
            $errorRecord = $_
        }
        $errorRecord | Should -Not -BeNullOrEmpty
        $errorRecord.FullyQualifiedErrorId | Should -Be 'IdEntityAmbiguousIdentity'
        $message = [string]$errorRecord.Exception.Message
        $message | Should -Match 'CN=Dup One,OU=Users,DC=corp,DC=example,DC=com'
        $message | Should -Match 'CN=Dup Two,OU=Users,DC=corp,DC=example,DC=com'
        $message | Should -Match '2'
        $message | Should -Match 'dup'
        $message | Should -Match '(?i)distinguished name|objectGUID|objectSID'
    }

    It 'truncates the DN list after five matches and reports how many more there are' {
        $entries = @(1..7 | ForEach-Object {
                New-TestFakeEntry -DistinguishedName ("CN=Dup {0},OU=Users,DC=corp,DC=example,DC=com" -f $_) -Attributes @(
                    (New-TestFakeAttribute -Name 'sAMAccountName' -Values @('dup')),
                    (New-TestFakeAttribute -Name 'objectClass' -Values @('top', 'person', 'user')),
                    (New-TestFakeAttribute -Name 'objectCategory' -Values @('CN=Person,CN=Schema,CN=Configuration,DC=corp,DC=example,DC=com')))
            })
        Set-TestAdEntries -Entries $entries
        $errorRecord = $null
        try {
            InModuleScope -ModuleName IdEntity { Get-IdEntityAdObjectDn -Session $script:testSession -Identity 'dup' }
        }
        catch {
            $errorRecord = $_
        }
        $errorRecord | Should -Not -BeNullOrEmpty
        $errorRecord.FullyQualifiedErrorId | Should -Be 'IdEntityAmbiguousIdentity'
        $message = [string]$errorRecord.Exception.Message
        $message | Should -Match '7'
        $message | Should -Match '(?i)and 2 more'
    }

    It 'returns the single matching entry' {
        Set-TestAdEntries -Entries @(
            (New-TestFakeEntry -DistinguishedName 'CN=John Doe,OU=Users,DC=corp,DC=example,DC=com' -Attributes @(
                    (New-TestFakeAttribute -Name 'sAMAccountName' -Values @('jdoe'))))
        )
        $entry = InModuleScope -ModuleName IdEntity { Get-IdEntityAdObjectDn -Session $script:testSession -Identity 'jdoe' }
        $entry | Should -Not -BeNullOrEmpty
        $entry.DistinguishedName | Should -Be 'CN=John Doe,OU=Users,DC=corp,DC=example,DC=com'
    }

    It 'throws IdEntityObjectNotFound when nothing matches' {
        Set-TestAdEntries -Entries @()
        { InModuleScope -ModuleName IdEntity { Get-IdEntityAdObjectDn -Session $script:testSession -Identity 'nobody' } } |
            Should -Throw -ErrorId 'IdEntityObjectNotFound'
    }

    It 'Remove-AdUser throws IdEntityAmbiguousIdentity and never calls delete when two users match' {
        Set-TestAdEntries -Entries @(
            (New-TestFakeEntry -DistinguishedName 'CN=Dup One,OU=Users,DC=corp,DC=example,DC=com' -Attributes @(
                    (New-TestFakeAttribute -Name 'objectClass' -Values @('top', 'person', 'user')),
                    (New-TestFakeAttribute -Name 'objectCategory' -Values @('CN=Person,CN=Schema,CN=Configuration,DC=corp,DC=example,DC=com')))),
            (New-TestFakeEntry -DistinguishedName 'CN=Dup Two,OU=Users,DC=corp,DC=example,DC=com' -Attributes @(
                    (New-TestFakeAttribute -Name 'objectClass' -Values @('top', 'person', 'user')),
                    (New-TestFakeAttribute -Name 'objectCategory' -Values @('CN=Person,CN=Schema,CN=Configuration,DC=corp,DC=example,DC=com'))))
        )
        { Remove-AdUser -Identity 'jdoe' -Confirm:$false } | Should -Throw -ErrorId 'IdEntityAmbiguousIdentity'
        $deleted = InModuleScope -ModuleName IdEntity { @($script:deletedDns).Count }
        $deleted | Should -Be 0
    }

    It 'Get-AdGroupMember throws IdEntityAmbiguousIdentity when the group name matches two groups' {
        Set-TestAdEntries -Entries @(
            (New-TestFakeEntry -DistinguishedName 'CN=Lab Users,OU=One,DC=corp,DC=example,DC=com' -Attributes @(
                    (New-TestFakeAttribute -Name 'objectClass' -Values @('top', 'group')),
                    (New-TestFakeAttribute -Name 'objectCategory' -Values @('CN=Group,CN=Schema,CN=Configuration,DC=corp,DC=example,DC=com')))),
            (New-TestFakeEntry -DistinguishedName 'CN=Lab Users,OU=Two,DC=corp,DC=example,DC=com' -Attributes @(
                    (New-TestFakeAttribute -Name 'objectClass' -Values @('top', 'group')),
                    (New-TestFakeAttribute -Name 'objectCategory' -Values @('CN=Group,CN=Schema,CN=Configuration,DC=corp,DC=example,DC=com'))))
        )
        { Get-AdGroupMember -Identity 'Lab Users' } | Should -Throw -ErrorId 'IdEntityAmbiguousIdentity'
    }

    It 'Get-AdGroupMember keeps IdEntityGroupNotFound when no group matches' {
        Set-TestAdEntries -Entries @()
        { Get-AdGroupMember -Identity 'NoSuchGroup' } | Should -Throw -ErrorId 'IdEntityGroupNotFound'
    }
}

Describe 'AD-2 DN identities cannot skip the type check' {
    BeforeEach {
        InModuleScope -ModuleName IdEntity {
            $script:IdEntityAdSessions.Clear()
            $script:IdEntityDefaultAdSessionKey = $null
            $script:adEntries = @()
            $script:searchFilters = [System.Collections.Generic.List[string]]::new()
            $script:deletedDns = [System.Collections.Generic.List[string]]::new()
            $script:testSession = [pscustomobject]@{
                Server     = 'dc01.corp.example.com'
                Options    = [IdEntityAdSessionOption]::new()
                Connection = [pscustomobject]@{ Disposed = $false }
                Key        = 'ad-safety-test-session'
            }
            Mock Get-IdEntityActiveSession { $script:testSession }
            Mock Get-IdEntityDefaultNamingContext { 'DC=corp,DC=example,DC=com' }
            Mock Invoke-IdEntityLdapSearch {
                [void]$script:searchFilters.Add([string]$Filter)
                return $script:adEntries
            }
            Mock Invoke-IdEntityLdapDelete {
                [void]$script:deletedDns.Add([string]$DistinguishedName)
            }
        }
    }

    Context 'Get-IdEntityObjectClassFilter' {
        It '<ClassName> => <Expected>' -ForEach @(
            @{ ClassName = 'user';               Expected = '(&(objectCategory=person)(objectClass=user))' }
            @{ ClassName = 'group';              Expected = '(objectCategory=group)' }
            @{ ClassName = 'computer';           Expected = '(objectCategory=computer)' }
            @{ ClassName = 'organizationalUnit'; Expected = '(objectCategory=organizationalUnit)' }
            @{ ClassName = 'contact';            Expected = '(objectClass=contact)' }
            @{ ClassName = 'odd*class';          Expected = '(objectClass=odd\2aclass)' }
        ) {
            $result = InModuleScope -ModuleName IdEntity -Parameters @{ ClassName = $_.ClassName } {
                param($ClassName)
                Get-IdEntityObjectClassFilter -ClassName $ClassName
            }
            $result | Should -BeExactly $_.Expected
        }
    }

    Context 'Test-IdEntityObjectClass' {
        BeforeAll {
            $script:userEntry = New-TestFakeEntry -DistinguishedName 'CN=John Doe,OU=Users,DC=corp,DC=example,DC=com' -Attributes @(
                (New-TestFakeAttribute -Name 'objectClass' -Values @('top', 'person', 'user')),
                (New-TestFakeAttribute -Name 'objectCategory' -Values @('CN=Person,CN=Schema,CN=Configuration,DC=corp,DC=example,DC=com')))
            $script:computerEntry = New-TestFakeEntry -DistinguishedName 'CN=PC1,OU=Workstations,DC=corp,DC=example,DC=com' -Attributes @(
                (New-TestFakeAttribute -Name 'objectClass' -Values @('top', 'person', 'user', 'computer')),
                (New-TestFakeAttribute -Name 'objectCategory' -Values @('CN=Computer,CN=Schema,CN=Configuration,DC=corp,DC=example,DC=com')))
            $script:groupEntry = New-TestFakeEntry -DistinguishedName 'CN=Lab Users,OU=Groups,DC=corp,DC=example,DC=com' -Attributes @(
                (New-TestFakeAttribute -Name 'objectClass' -Values @('top', 'group')),
                (New-TestFakeAttribute -Name 'objectCategory' -Values @('CN=Group,CN=Schema,CN=Configuration,DC=corp,DC=example,DC=com')))
        }

        It 'classifies user, group and computer entries with the same rules as the filter fragments' {
            $results = InModuleScope -ModuleName IdEntity -Parameters @{
                UserEntry     = $script:userEntry
                GroupEntry    = $script:groupEntry
                ComputerEntry = $script:computerEntry
            } {
                param($UserEntry, $GroupEntry, $ComputerEntry)
                [pscustomobject]@{
                    UserIsUser             = Test-IdEntityObjectClass -Entry $UserEntry -ClassName 'user'
                    UserIsGroup            = Test-IdEntityObjectClass -Entry $UserEntry -ClassName 'group'
                    UserIsComputer         = Test-IdEntityObjectClass -Entry $UserEntry -ClassName 'computer'
                    GroupIsGroup           = Test-IdEntityObjectClass -Entry $GroupEntry -ClassName 'group'
                    GroupIsUser            = Test-IdEntityObjectClass -Entry $GroupEntry -ClassName 'user'
                    ComputerIsComputer     = Test-IdEntityObjectClass -Entry $ComputerEntry -ClassName 'computer'
                    ComputerIsUser         = Test-IdEntityObjectClass -Entry $ComputerEntry -ClassName 'user'
                    ComputerIsGroup        = Test-IdEntityObjectClass -Entry $ComputerEntry -ClassName 'group'
                }
            }
            $results.UserIsUser | Should -BeTrue
            $results.UserIsGroup | Should -BeFalse
            $results.UserIsComputer | Should -BeFalse
            $results.GroupIsGroup | Should -BeTrue
            $results.GroupIsUser | Should -BeFalse
            $results.ComputerIsComputer | Should -BeTrue
            $results.ComputerIsUser | Should -BeFalse
            $results.ComputerIsGroup | Should -BeFalse
        }

        It 'falls back to objectClass when objectCategory is absent' {
            $entry = New-TestFakeEntry -DistinguishedName 'OU=Lab,DC=corp,DC=example,DC=com' -Attributes @(
                (New-TestFakeAttribute -Name 'objectClass' -Values @('top', 'organizationalUnit')))
            $results = InModuleScope -ModuleName IdEntity -Parameters @{ Entry = $entry } {
                param($Entry)
                [pscustomobject]@{
                    IsOu     = Test-IdEntityObjectClass -Entry $Entry -ClassName 'organizationalUnit'
                    IsGroup  = Test-IdEntityObjectClass -Entry $Entry -ClassName 'group'
                }
            }
            $results.IsOu | Should -BeTrue
            $results.IsGroup | Should -BeFalse
        }
    }

    It 'Remove-AdUser rejects a group DN with IdEntityObjectTypeMismatch and never calls delete' {
        Set-TestAdEntries -Entries @(
            (New-TestFakeEntry -DistinguishedName 'CN=Lab,OU=Groups,DC=corp,DC=example,DC=com' -Attributes @(
                    (New-TestFakeAttribute -Name 'objectClass' -Values @('top', 'group')),
                    (New-TestFakeAttribute -Name 'objectCategory' -Values @('CN=Group,CN=Schema,CN=Configuration,DC=corp,DC=example,DC=com'))))
        )
        $errorRecord = $null
        try {
            Remove-AdUser -Identity 'CN=Lab,OU=Groups,DC=corp,DC=example,DC=com' -Confirm:$false
        }
        catch {
            $errorRecord = $_
        }
        $errorRecord | Should -Not -BeNullOrEmpty
        $errorRecord.FullyQualifiedErrorId | Should -Be 'IdEntityObjectTypeMismatch'
        $message = [string]$errorRecord.Exception.Message
        $message | Should -Match 'user'
        $message | Should -Match 'CN=Lab,OU=Groups,DC=corp,DC=example,DC=com'
        $message | Should -Match 'group'
        $deleted = InModuleScope -ModuleName IdEntity { @($script:deletedDns).Count }
        $deleted | Should -Be 0
    }

    It 'Remove-AdUser rejects a computer DN (objectClass includes user, objectCategory is Computer)' {
        Set-TestAdEntries -Entries @(
            (New-TestFakeEntry -DistinguishedName 'CN=PC1,OU=Workstations,DC=corp,DC=example,DC=com' -Attributes @(
                    (New-TestFakeAttribute -Name 'objectClass' -Values @('top', 'person', 'user', 'computer')),
                    (New-TestFakeAttribute -Name 'objectCategory' -Values @('CN=Computer,CN=Schema,CN=Configuration,DC=corp,DC=example,DC=com'))))
        )
        { Remove-AdUser -Identity 'CN=PC1,OU=Workstations,DC=corp,DC=example,DC=com' -Confirm:$false } |
            Should -Throw -ErrorId 'IdEntityObjectTypeMismatch'
        $deleted = InModuleScope -ModuleName IdEntity { @($script:deletedDns).Count }
        $deleted | Should -Be 0
    }

    It 'Remove-AdUser proceeds for a user DN' {
        Set-TestAdEntries -Entries @(
            (New-TestFakeEntry -DistinguishedName 'CN=John Doe,OU=Users,DC=corp,DC=example,DC=com' -Attributes @(
                    (New-TestFakeAttribute -Name 'objectClass' -Values @('top', 'person', 'user')),
                    (New-TestFakeAttribute -Name 'objectCategory' -Values @('CN=Person,CN=Schema,CN=Configuration,DC=corp,DC=example,DC=com'))))
        )
        Remove-AdUser -Identity 'CN=John Doe,OU=Users,DC=corp,DC=example,DC=com' -Confirm:$false
        $deleted = InModuleScope -ModuleName IdEntity { @($script:deletedDns) }
        @($deleted).Count | Should -Be 1
        @($deleted)[0] | Should -Be 'CN=John Doe,OU=Users,DC=corp,DC=example,DC=com'
    }

    It 'Remove-AdUser throws IdEntityObjectNotFound for a missing DN' {
        Set-TestAdEntries -Entries @()
        { Remove-AdUser -Identity 'CN=Missing,DC=corp,DC=example,DC=com' -Confirm:$false } |
            Should -Throw -ErrorId 'IdEntityObjectNotFound'
        $deleted = InModuleScope -ModuleName IdEntity { @($script:deletedDns).Count }
        $deleted | Should -Be 0
    }

    It 'a non-DN user lookup ANDs the class filter with the objectCategory=person fragment' {
        Set-TestAdEntries -Entries @(
            (New-TestFakeEntry -DistinguishedName 'CN=John Doe,OU=Users,DC=corp,DC=example,DC=com' -Attributes @(
                    (New-TestFakeAttribute -Name 'objectClass' -Values @('top', 'person', 'user')),
                    (New-TestFakeAttribute -Name 'objectCategory' -Values @('CN=Person,CN=Schema,CN=Configuration,DC=corp,DC=example,DC=com'))))
        )
        Remove-AdUser -Identity 'jdoe' -Confirm:$false
        $filters = @(Get-TestAdFilters)
        $filters.Count | Should -BeGreaterThan 0
        $filter = [string]$filters[-1]
        $filter | Should -Match '\(objectCategory=person\)'
        $filter | Should -Match '\(objectClass=user\)'
        $filter | Should -Match '\(sAMAccountName=jdoe\)'
    }
}

Describe 'AD-3 certificate validator callback' {
    BeforeAll {
        $script:rootCa = New-TestCertificateAuthority -Subject 'CN=IdEntity Review Root CA'
        $script:otherRootCa = New-TestCertificateAuthority -Subject 'CN=IdEntity Review Untrusted CA'
        $script:leaf = New-TestLeafCertificate -Issuer $script:rootCa -Subject 'CN=dc.corp.example.com' `
            -DnsNames @('dc.corp.example.com') -IpAddresses @('10.0.0.5')
        $script:wildcardLeaf = New-TestLeafCertificate -Issuer $script:rootCa -Subject 'CN=*.corp.example.com' `
            -DnsNames @('*.corp.example.com')
        $script:cnOnlyLeaf = New-TestLeafCertificate -Issuer $script:rootCa -Subject 'CN=dc.corp.example.com'
        $script:otherRootLeaf = New-TestLeafCertificate -Issuer $script:otherRootCa -Subject 'CN=dc.corp.example.com' `
            -DnsNames @('dc.corp.example.com')
        $script:caPemPath = Join-Path -Path $TestDrive -ChildPath 'review-root-ca.pem'
        [System.IO.File]::WriteAllText($script:caPemPath, $script:rootCa.ExportCertificatePem())
        $script:caDerPath = Join-Path -Path $TestDrive -ChildPath 'review-root-ca.der'
        [System.IO.File]::WriteAllBytes($script:caDerPath, $script:rootCa.RawData)

        function New-TestValidator {
            param(
                [string]$CertificateAuthorityPath = '',
                [switch]$SkipCertificateValidation
            )
            InModuleScope -ModuleName IdEntity -Parameters @{
                CaPath = $CertificateAuthorityPath
                Skip   = [bool]$SkipCertificateValidation
            } {
                param($CaPath, $Skip)
                $option = [IdEntityAdSessionOption]::new()
                $option.CertificateAuthorityPath = $CaPath
                $option.SkipCertificateValidation = $Skip
                New-IdEntityCertificateValidator -Option $option
            }
        }
    }

    It 'returns a real VerifyServerCertificateCallback delegate with the (LdapConnection, X509Certificate) signature' {
        $delegate = New-TestValidator -CertificateAuthorityPath $script:caPemPath
        $delegate | Should -Not -BeNullOrEmpty
        $delegate.GetType().FullName | Should -Be 'System.DirectoryServices.Protocols.VerifyServerCertificateCallback'
        $invoke = $delegate.GetType().GetMethod('Invoke')
        $invoke.GetParameters().Count | Should -Be 2
        $invoke.GetParameters()[0].ParameterType.FullName | Should -Be 'System.DirectoryServices.Protocols.LdapConnection'
        $invoke.GetParameters()[1].ParameterType.FullName | Should -Be 'System.Security.Cryptography.X509Certificates.X509Certificate'
    }

    It 'returns $null when neither option is set (platform default trust store)' {
        $delegate = New-TestValidator
        $delegate | Should -BeNullOrEmpty
    }

    It 'accepts when the leaf chains to the PEM CA and the server name matches a DNS SAN' {
        $delegate = New-TestValidator -CertificateAuthorityPath $script:caPemPath
        $connection = New-TestLdapConnection -Server 'dc.corp.example.com'
        $delegate.Invoke($connection, $script:leaf) | Should -BeTrue
    }

    It 'accepts a DER-encoded CA file' {
        $delegate = New-TestValidator -CertificateAuthorityPath $script:caDerPath
        $connection = New-TestLdapConnection -Server 'dc.corp.example.com'
        $delegate.Invoke($connection, $script:leaf) | Should -BeTrue
    }

    It 'rejects when the server name does not match the certificate SAN' {
        $delegate = New-TestValidator -CertificateAuthorityPath $script:caPemPath
        $connection = New-TestLdapConnection -Server 'other.corp.example.com'
        $delegate.Invoke($connection, $script:leaf) | Should -BeFalse
    }

    It 'rejects a leaf signed by a different (untrusted) root' {
        $delegate = New-TestValidator -CertificateAuthorityPath $script:caPemPath
        $connection = New-TestLdapConnection -Server 'dc.corp.example.com'
        $delegate.Invoke($connection, $script:otherRootLeaf) | Should -BeFalse
    }

    It 'matches a wildcard SAN against exactly one left-most label' {
        $delegate = New-TestValidator -CertificateAuthorityPath $script:caPemPath
        $matching = New-TestLdapConnection -Server 'dc.corp.example.com'
        $nested = New-TestLdapConnection -Server 'a.b.corp.example.com'
        $delegate.Invoke($matching, $script:wildcardLeaf) | Should -BeTrue
        $delegate.Invoke($nested, $script:wildcardLeaf) | Should -BeFalse
    }

    It 'matches an IP literal server name against an IP SAN (and rejects a different IP)' {
        $delegate = New-TestValidator -CertificateAuthorityPath $script:caPemPath
        $matching = New-TestLdapConnection -Server '10.0.0.5'
        $different = New-TestLdapConnection -Server '10.0.0.6'
        $delegate.Invoke($matching, $script:leaf) | Should -BeTrue
        $delegate.Invoke($different, $script:leaf) | Should -BeFalse
    }

    It 'falls back to the Subject CN when the certificate has no SAN extension' {
        $delegate = New-TestValidator -CertificateAuthorityPath $script:caPemPath
        $matching = New-TestLdapConnection -Server 'dc.corp.example.com'
        $different = New-TestLdapConnection -Server 'other.corp.example.com'
        $delegate.Invoke($matching, $script:cnOnlyLeaf) | Should -BeTrue
        $delegate.Invoke($different, $script:cnOnlyLeaf) | Should -BeFalse
    }

    It 'SkipCertificateValidation (with no CA) returns $true for any certificate' {
        $delegate = New-TestValidator -SkipCertificateValidation
        $delegate | Should -Not -BeNullOrEmpty
        $delegate.GetType().FullName | Should -Be 'System.DirectoryServices.Protocols.VerifyServerCertificateCallback'
        $connection = New-TestLdapConnection -Server 'totally.wrong.example.com'
        $delegate.Invoke($connection, $script:otherRootLeaf) | Should -BeTrue
    }

    It 'throws IdEntityCaCertificateNotFound at creation for an absent CA file' {
        $missingPath = Join-Path -Path $TestDrive -ChildPath 'does-not-exist-ca.pem'
        {
            InModuleScope -ModuleName IdEntity -Parameters @{ CaPath = $missingPath } {
                param($CaPath)
                $option = [IdEntityAdSessionOption]::new()
                $option.CertificateAuthorityPath = $CaPath
                $null = New-IdEntityCertificateValidator -Option $option
            }
        } | Should -Throw -ErrorId 'IdEntityCaCertificateNotFound'
    }

    It 'fails closed for a garbage CA file (creation error or $false, never $true)' {
        $garbagePath = Join-Path -Path $TestDrive -ChildPath 'garbage-ca.pem'
        [System.IO.File]::WriteAllText($garbagePath, 'this is not a certificate')
        $outcome = $null
        try {
            $delegate = New-TestValidator -CertificateAuthorityPath $garbagePath
            if ($null -eq $delegate) {
                $outcome = 'null'
            }
            else {
                $connection = New-TestLdapConnection -Server 'dc.corp.example.com'
                $ok = $delegate.Invoke($connection, $script:leaf)
                $outcome = if ($ok) { 'invoke:True' } else { 'invoke:False' }
            }
        }
        catch {
            $outcome = 'throw:' + $_.FullyQualifiedErrorId
        }
        @('throw:IdEntityCaCertificateNotFound', 'invoke:False') | Should -Contain $outcome
    }
}

Describe 'Get-IdEntityEntryAttributeList (real vs fake Attributes shapes)' {
    It 'reads attribute objects from an IDictionary-shaped Attributes collection' {
        # A real SearchResultEntry.Attributes is a SearchResultAttributeCollection
        # (IDictionary); PowerShell hands the collection back as a single object in
        # foreach / array sub-expressions. A Hashtable models that shape.
        $attribute = [pscustomobject]@{ Name = 'objectClass'; Values = @('top', 'user') }
        $entry = [pscustomobject]@{ DistinguishedName = 'CN=x'; Attributes = @{ 'objectclass' = $attribute } }
        $list = InModuleScope -ModuleName IdEntity -Parameters @{ Entry = $entry } {
            param($Entry)
            @(Get-IdEntityEntryAttributeList -Entry $Entry)
        }
        $list.Count | Should -Be 1
        $list[0].Name | Should -Be 'objectClass'
        $list[0].PSObject.Properties['Values'] | Should -Not -BeNullOrEmpty
    }

    It 'keeps array-shaped fake Attributes working' {
        $attribute = New-TestFakeAttribute -Name 'objectCategory' -Values @('CN=Person,CN=Schema')
        $entry = New-TestFakeEntry -DistinguishedName 'CN=x' -Attributes @($attribute)
        $list = InModuleScope -ModuleName IdEntity -Parameters @{ Entry = $entry } {
            param($Entry)
            @(Get-IdEntityEntryAttributeList -Entry $Entry)
        }
        @($list).Count | Should -Be 1
        $list[0].Name | Should -Be 'objectCategory'
        $list[0].PSObject.Methods['GetValues'] | Should -Not -BeNullOrEmpty
    }
}
