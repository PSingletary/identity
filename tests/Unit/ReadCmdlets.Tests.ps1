#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
<#
    Unit tests for the read cmdlets: identity filter building, attribute
    decoding, entry projection, paged search, ranged member retrieval, group
    membership, and Test-AdCredential. All tests are domain-free: LDAP
    transport is mocked with fake SearchResultEntry-shaped objects.
#>
BeforeAll {
    $moduleManifest = Join-Path -Path (Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent) -ChildPath 'src/IdEntity.psd1'
    Import-Module $moduleManifest -Force -ErrorAction Stop

    # ---- fakes shaped like S.D.S.P objects (duck-typed) --------------------

    function New-TestFakeAttribute {
        # $Values: a single scalar/byte[] value, or an array of values.
        # GetValues comma-wraps single byte[] values so PowerShell's pipeline
        # unrolling does not flatten them into individual bytes.
        param([string]$Name, $Values)
        $attribute = [pscustomobject]@{ Name = $Name; TestValues = $Values }
        Add-Member -InputObject $attribute -MemberType ScriptMethod -Name GetValues -Value {
            param($type)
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
        param([string]$DistinguishedName, [object[]]$Attributes)
        [pscustomobject]@{ DistinguishedName = $DistinguishedName; Attributes = $Attributes }
    }

    function New-TestFakeResponse {
        param([object[]]$Entries, [byte[]]$Cookie = @())
        $control = [pscustomobject]@{ Cookie = $Cookie }
        [pscustomobject]@{ Entries = $Entries; Controls = @($control) }
    }

    function New-TestFakeSession {
        param([string]$Server = 'dc01.corp.example.com')
        [pscustomobject]@{
            Server    = $Server
            Port      = 636
            TlsMode   = 'Ldaps'
            AuthType  = 'Anonymous'
            UserName  = 'anonymous'
            Options   = [IdEntityAdSessionOption]::new()
            Connection = [pscustomobject]@{ Disposed = $false }
            Key       = 'test-session-key'
        }
    }

    $testUserSidBytes = [byte[]](0x01, 0x05, 0x00, 0x00, 0x00, 0x00, 0x00, 0x05, 0x15, 0x00, 0x00, 0x00, 0xC7, 0xF7, 0xFE, 0xD7, 0x7C, 0x77, 0x55, 0xC8, 0x94, 0x5A, 0xCE, 0x01, 0xF5, 0x03, 0x00, 0x00)
    $testUserGuidBytes = [byte[]](0..15)
}
AfterAll {
    Remove-Module -Name IdEntity -Force -ErrorAction SilentlyContinue
}

Describe 'ConvertFrom-AdGeneralizedTime' {
    It 'parses the standard .0Z form' {
        $result = InModuleScope -ModuleName IdEntity { ConvertFrom-AdGeneralizedTime -Value '20260125120530.0Z' }
        $result | Should -Be ([datetimeoffset]'2026-01-25T12:05:30Z')
    }

    It 'parses the plain Z form' {
        $result = InModuleScope -ModuleName IdEntity { ConvertFrom-AdGeneralizedTime -Value '20250601101522Z' }
        $result | Should -Be ([datetimeoffset]'2025-06-01T10:15:22Z')
    }

    It 'parses raw numeric offsets (+HHMM) by normalizing them' {
        $result = InModuleScope -ModuleName IdEntity { ConvertFrom-AdGeneralizedTime -Value '20260125120530.0+0200' }
        $result | Should -Be ([datetimeoffset]'2026-01-25T10:05:30Z')
    }

    It 'rejects invalid values' {
        { InModuleScope -ModuleName IdEntity { ConvertFrom-AdGeneralizedTime -Value 'not-a-time' } } | Should -Throw -ErrorId 'IdEntityInvalidGeneralizedTime'
    }
}

Describe 'Get-IdEntityObjectLdapFilter' {
    It 'builds an escaped objectGuid filter with 16 hex pairs (one per GUID byte)' {
        $plan = InModuleScope -ModuleName IdEntity { Get-IdEntityObjectLdapFilter -Identity '36238110-1111-2222-3333-444444444444' -NameAttribute 'sAMAccountName' -Base 'DC=corp,DC=example,DC=com' }
        $plan.Filter | Should -Match '^\(objectGuid=(\\[0-9a-f]{2}){16}\)$'
        $plan.Scope | Should -Be 'Subtree'
    }

    It 'builds an escaped objectSid filter from an SDDL SID' {
        $plan = InModuleScope -ModuleName IdEntity { Get-IdEntityObjectLdapFilter -Identity 'S-1-5-18' -NameAttribute 'sAMAccountName' -Base 'DC=corp,DC=example,DC=com' }
        $plan.Filter | Should -BeExactly '(objectSid=\01\01\00\00\00\00\00\05\12\00\00\00)'
    }

    It 'searches a DN identity with a base-scope read on the DN itself' {
        $plan = InModuleScope -ModuleName IdEntity { Get-IdEntityObjectLdapFilter -Identity 'CN=jdoe,OU=Users,DC=corp,DC=example,DC=com' -NameAttribute 'sAMAccountName' -Base 'DC=corp,DC=example,DC=com' }
        $plan.Filter | Should -Be '(objectClass=*)'
        $plan.Base | Should -Be 'CN=jdoe,OU=Users,DC=corp,DC=example,DC=com'
        $plan.Scope | Should -Be 'Base'
    }

    It 'matches plain names against the given name attribute' {
        $plan = InModuleScope -ModuleName IdEntity { Get-IdEntityObjectLdapFilter -Identity 'jdoe' -NameAttribute 'sAMAccountName' -Base 'DC=corp,DC=example,DC=com' }
        $plan.Filter | Should -Be '(sAMAccountName=jdoe)'
    }

    It 'escapes special characters in name identities' {
        $plan = InModuleScope -ModuleName IdEntity { Get-IdEntityObjectLdapFilter -Identity 'a*b' -NameAttribute 'name' -Base '' }
        $plan.Filter | Should -Be '(name=a\2ab)'
    }
}

Describe 'ConvertFrom-AdLdapAttributeValue' {
    It 'decodes objectSid bytes to an SDDL string' {
        $result = InModuleScope -ModuleName IdEntity -Parameters @{ Name = 'objectSid'; Values = $testUserSidBytes } {
            param($Name, $Values)
            ConvertFrom-AdLdapAttributeValue -Name $Name -Values @($Values)
        }
        $result | Should -Be 'S-1-5-21-3623811015-3361044348-30300820-1013'
    }

    It 'decodes objectGuid bytes to a Guid' {
        $result = InModuleScope -ModuleName IdEntity -Parameters @{ Name = 'objectGuid'; Values = $testUserGuidBytes } {
            param($Name, $Values)
            ConvertFrom-AdLdapAttributeValue -Name $Name -Values @($Values)
        }
        $result | Should -Be ([guid]'03020100-0504-0706-0809-0a0b0c0d0e0f')
    }

    It 'decodes userAccountControl from the wire string form (bytes or string)' {
        $result = InModuleScope -ModuleName IdEntity { ConvertFrom-AdLdapAttributeValue -Name 'userAccountControl' -Values @('514') }
        $result | Should -Be 514
        $resultBytes = InModuleScope -ModuleName IdEntity -Parameters @{ Bytes = [System.Text.Encoding]::UTF8.GetBytes('514') } {
            param($Bytes)
            ConvertFrom-AdLdapAttributeValue -Name 'userAccountControl' -Values @($Bytes)
        }
        $resultBytes | Should -Be 514
    }

    It 'decodes FILETIME attributes from the decimal string form' {
        $result = InModuleScope -ModuleName IdEntity { ConvertFrom-AdLdapAttributeValue -Name 'pwdLastSet' -Values @('134260002450000000') }
        $result | Should -Be ([datetimeoffset]'2026-06-15T12:30:45Z')
    }

    It 'decodes generalized time attributes' {
        $result = InModuleScope -ModuleName IdEntity { ConvertFrom-AdLdapAttributeValue -Name 'whenCreated' -Values @('20260125120530.0Z') }
        $result | Should -Be ([datetimeoffset]'2026-01-25T12:05:30Z')
    }

    It 'keeps non-text binary values as raw byte arrays' {
        $junk = [byte[]](0x00, 0x01, 0xFF, 0xFE)
        $result = InModuleScope -ModuleName IdEntity -Parameters @{ Name = 'thumbnailPhoto'; Values = $junk } {
            param($Name, $Values)
            ConvertFrom-AdLdapAttributeValue -Name $Name -Values @($Values)
        }
        ($result -join ',') | Should -Be ($junk -join ',')
    }

    It 'surfaces multi-valued attributes as arrays' {
        $result = InModuleScope -ModuleName IdEntity { ConvertFrom-AdLdapAttributeValue -Name 'memberOf' -Values @('CN=g1,DC=x', 'CN=g2,DC=x') }
        @($result).Count | Should -Be 2
        $result[0] | Should -Be 'CN=g1,DC=x'
    }
}

Describe 'ConvertFrom-AdSearchResultEntry' {
    It 'projects attributes, computes Enabled, and stamps the type' {
        $entry = New-TestFakeEntry -DistinguishedName 'CN=John Doe,OU=Users,DC=corp,DC=example,DC=com' @(
            (New-TestFakeAttribute -Name 'name' -Values @('John Doe')),
            (New-TestFakeAttribute -Name 'sAMAccountName' -Values @('jdoe')),
            (New-TestFakeAttribute -Name 'objectClass' -Values @('top', 'person', 'user')),
            (New-TestFakeAttribute -Name 'userAccountControl' -Values @('514')),
            (New-TestFakeAttribute -Name 'memberOf' -Values @('CN=g1,DC=x', 'CN=g2,DC=x'))
        )
        $object = InModuleScope -ModuleName IdEntity -Parameters @{ Entry = $entry } {
            param($Entry)
            ConvertFrom-AdSearchResultEntry -Entry $Entry -PSTypeName 'IdEntity.AdUser' -EnsureProperties @('UserPrincipalName')
        }
        $object.DistinguishedName | Should -Be 'CN=John Doe,OU=Users,DC=corp,DC=example,DC=com'
        $object.Name | Should -Be 'John Doe'
        $object.SamAccountName | Should -Be 'jdoe'
        $object.ObjectClass | Should -Be 'user'
        $object.Enabled | Should -BeFalse   # 514 = disabled normal account
        $object.PSObject.TypeNames[0] | Should -Be 'IdEntity.AdUser'
        @($object.memberOf).Count | Should -Be 2
        $object.UserPrincipalName | Should -BeNullOrEmpty   # ensured but absent
    }

    It 'computes GroupCategory and GroupScope from groupType' {
        $entry = New-TestFakeEntry -DistinguishedName 'CN=Lab Users,DC=corp,DC=example,DC=com' @(
            (New-TestFakeAttribute -Name 'name' -Values @('Lab Users')),
            (New-TestFakeAttribute -Name 'objectClass' -Values @('top', 'group')),
            (New-TestFakeAttribute -Name 'groupType' -Values @('-2147483646')) # 0x80000002: security, global
        )
        $object = InModuleScope -ModuleName IdEntity -Parameters @{ Entry = $entry } {
            param($Entry)
            ConvertFrom-AdSearchResultEntry -Entry $Entry -PSTypeName 'IdEntity.AdGroup'
        }
        $object.GroupCategory | Should -Be 'Security'
        $object.GroupScope | Should -Be 'Global'
    }

    It 'treats a positive groupType as a distribution group' {
        $entry = New-TestFakeEntry -DistinguishedName 'CN=Readers,DC=corp,DC=example,DC=com' @(
            (New-TestFakeAttribute -Name 'objectClass' -Values @('group')),
            (New-TestFakeAttribute -Name 'groupType' -Values @('4')) # domain local, distribution
        )
        $object = InModuleScope -ModuleName IdEntity -Parameters @{ Entry = $entry } {
            param($Entry)
            ConvertFrom-AdSearchResultEntry -Entry $Entry
        }
        $object.GroupCategory | Should -Be 'Distribution'
        $object.GroupScope | Should -Be 'DomainLocal'
    }

    It 'infers the PSTypeName from objectClass when asked' {
        $entry = New-TestFakeEntry -DistinguishedName 'CN=PC1,DC=corp,DC=example,DC=com' @(
            (New-TestFakeAttribute -Name 'objectClass' -Values @('top', 'person', 'computer')),
            (New-TestFakeAttribute -Name 'userAccountControl' -Values @('4096'))
        )
        $object = InModuleScope -ModuleName IdEntity -Parameters @{ Entry = $entry } {
            param($Entry)
            ConvertFrom-AdSearchResultEntry -Entry $Entry -PSTypeName 'IdEntity.AdObject' -InferTypeFromObjectClass
        }
        $object.PSObject.TypeNames[0] | Should -Be 'IdEntity.AdComputer'
        $object.Enabled | Should -BeTrue   # 4096 = 0x1000: enabled workstation
    }
}

Describe 'Invoke-IdEntityLdapSearch (paging)' {
    It 'follows the paging cookie across pages' {
        $result = InModuleScope -ModuleName IdEntity {
            $script:pageCount = 0
            Mock Invoke-IdEntityLdapRequest {
                $script:pageCount++
                if ($script:pageCount -eq 1) {
                    [pscustomobject]@{ Entries = @('entry-one'); Controls = @([pscustomobject]@{ Cookie = [byte[]](1, 2) }) }
                }
                else {
                    [pscustomobject]@{ Entries = @('entry-two'); Controls = @([pscustomobject]@{ Cookie = [byte[]]@() }) }
                }
            }
            $session = [pscustomobject]@{ Server = 'dc01'; Options = [IdEntityAdSessionOption]::new(); Connection = $null }
            $entries = @(Invoke-IdEntityLdapSearch -Session $session -Base 'DC=x' -Filter '(objectClass=*)' -Scope 'Subtree' -Attributes $null -PageSize 1000 -SizeLimit 0)
            [pscustomobject]@{ Entries = $entries; Pages = $script:pageCount }
        }
        @($result.Entries) | Should -Be @('entry-one', 'entry-two')
        $result.Pages | Should -Be 2
    }

    It 'stops at the local ResultSetSize' {
        $result = InModuleScope -ModuleName IdEntity {
            Mock Invoke-IdEntityLdapRequest {
                [pscustomobject]@{ Entries = @('e1', 'e2', 'e3'); Controls = @([pscustomobject]@{ Cookie = [byte[]](1) }) }
            }
            $session = [pscustomobject]@{ Server = 'dc01'; Options = [IdEntityAdSessionOption]::new(); Connection = $null }
            @(Invoke-IdEntityLdapSearch -Session $session -Base 'DC=x' -Filter '(objectClass=*)' -Scope 'Subtree' -Attributes $null -PageSize 1000 -SizeLimit 2)
        }
        @($result).Count | Should -Be 2
    }

    It 'treats a missing paging control as a complete single-page result' {
        $result = InModuleScope -ModuleName IdEntity {
            Mock Invoke-IdEntityLdapRequest {
                [pscustomobject]@{ Entries = @('e1'); Controls = @() }
            }
            $session = [pscustomobject]@{ Server = 'dc01'; Options = [IdEntityAdSessionOption]::new(); Connection = $null }
            @(Invoke-IdEntityLdapSearch -Session $session -Base 'DC=x' -Filter '(objectClass=*)' -Scope 'Subtree' -Attributes $null -PageSize 1000 -SizeLimit 0)
        }
        @($result).Count | Should -Be 1
    }
}

Describe 'Get-IdEntityRangedAttribute' {
    It 'follows member;range chunks to the final starred page' {
        $result = InModuleScope -ModuleName IdEntity {
            $script:requestedAttributes = [System.Collections.Generic.List[string]]::new()
            Mock Invoke-IdEntityLdapRequest {
                $requested = @($Request.Attributes)[0]
                $script:requestedAttributes.Add($requested)
                if ($requested -eq 'member') {
                    $attribute = [pscustomobject]@{ Name = 'member;range=0-1499'; TestValues = @('CN=u1,DC=x', 'CN=u2,DC=x', 'CN=u3,DC=x') }
                    Add-Member -InputObject $attribute -MemberType ScriptMethod -Name GetValues -Value { param($type) $this.TestValues }
                    [pscustomobject]@{ Entries = @([pscustomobject]@{ DistinguishedName = 'CN=g,DC=x'; Attributes = @($attribute) }); Controls = @() }
                }
                else {
                    $attribute = [pscustomobject]@{ Name = 'member;range=1500-*'; TestValues = @('CN=u4,DC=x', 'CN=u5,DC=x') }
                    Add-Member -InputObject $attribute -MemberType ScriptMethod -Name GetValues -Value { param($type) $this.TestValues }
                    [pscustomobject]@{ Entries = @([pscustomobject]@{ DistinguishedName = 'CN=g,DC=x'; Attributes = @($attribute) }); Controls = @() }
                }
            }
            $session = [pscustomobject]@{ Server = 'dc01'; Options = [IdEntityAdSessionOption]::new(); Connection = $null }
            $values = @(Get-IdEntityRangedAttribute -Session $session -DistinguishedName 'CN=g,DC=x' -Attribute 'member')
            [pscustomobject]@{ Values = $values; Requests = $script:requestedAttributes }
        }
        @($result.Values) | Should -Be @('CN=u1,DC=x', 'CN=u2,DC=x', 'CN=u3,DC=x', 'CN=u4,DC=x', 'CN=u5,DC=x')
        @($result.Requests) | Should -Be @('member', 'member;range=1500-*')
    }
}

Describe 'Get-AdUser (mocked transport)' {
    BeforeEach {
        InModuleScope -ModuleName IdEntity {
            $script:IdEntityAdSessions.Clear()
            $script:IdEntityDefaultAdSessionKey = $null
            Mock New-IdEntityLdapConnection { [pscustomobject]@{ SessionOptions = [pscustomobject]@{} } }
            Mock Invoke-IdEntityLdapBind { }
            # Router: rootDSE lookups vs. the actual object search.
            Mock Invoke-IdEntityLdapRequest {
                if ($Request.DistinguishedName -eq '') {
                    $attribute = New-Object pscustomobject -Property @{ Name = 'defaultNamingContext'; TestValues = @('DC=corp,DC=example,DC=com') }
                    Add-Member -InputObject $attribute -MemberType ScriptMethod -Name GetValues -Value { param($type) $this.TestValues }
                    [pscustomobject]@{ Entries = @([pscustomobject]@{ DistinguishedName = ''; Attributes = @($attribute) }); Controls = @() }
                }
                else {
                    $name = New-Object pscustomobject -Property @{ Name = 'name'; TestValues = @('John Doe') }
                    Add-Member -InputObject $name -MemberType ScriptMethod -Name GetValues -Value { param($type) $this.TestValues }
                    $sam = New-Object pscustomobject -Property @{ Name = 'sAMAccountName'; TestValues = @('jdoe') }
                    Add-Member -InputObject $sam -MemberType ScriptMethod -Name GetValues -Value { param($type) $this.TestValues }
                    $class = New-Object pscustomobject -Property @{ Name = 'objectClass'; TestValues = @('top', 'person', 'user') }
                    Add-Member -InputObject $class -MemberType ScriptMethod -Name GetValues -Value { param($type) $this.TestValues }
                    $uac = New-Object pscustomobject -Property @{ Name = 'userAccountControl'; TestValues = @('512') }
                    Add-Member -InputObject $uac -MemberType ScriptMethod -Name GetValues -Value { param($type) $this.TestValues }
                    $guid = New-Object pscustomobject -Property @{ Name = 'objectGuid'; TestValues = @([byte[]](0..15)) }
                    Add-Member -InputObject $guid -MemberType ScriptMethod -Name GetValues -Value { param($type) $this.TestValues }
                    [pscustomobject]@{
                        Entries = @([pscustomobject]@{ DistinguishedName = 'CN=John Doe,DC=corp,DC=example,DC=com'; Attributes = @($name, $sam, $class, $uac, $guid) })
                        Controls = @()
                    }
                }
            }
        }
        $null = Connect-AdDirectory -Server 'dc01.corp.example.com' -AuthType Anonymous
    }

    It 'resolves a user by name and projects a typed, decoded object' {
        $user = Get-AdUser -Identity jdoe
        $user | Should -Not -BeNullOrEmpty
        $user.SamAccountName | Should -Be 'jdoe'
        $user.Name | Should -Be 'John Doe'
        $user.Enabled | Should -BeTrue
        $user.ObjectClass | Should -Be 'user'
        $user.ObjectGUID | Should -Be ([guid]'03020100-0504-0706-0809-0a0b0c0d0e0f')
        $user.PSObject.TypeNames[0] | Should -Be 'IdEntity.AdUser'
    }

    It 'searches with the objectClass-restricted identity filter' {
        $filters = InModuleScope -ModuleName IdEntity {
            $script:seenFilters = [System.Collections.Generic.List[string]]::new()
            Mock Invoke-IdEntityLdapRequest -MockWith {
                $script:seenFilters.Add($Request.Filter)
                if ($Request.DistinguishedName -eq '') {
                    $attribute = [pscustomobject]@{ Name = 'defaultNamingContext'; TestValues = @('DC=corp,DC=example,DC=com') }
                    Add-Member -InputObject $attribute -MemberType ScriptMethod -Name GetValues -Value { param($type) $this.TestValues }
                    [pscustomobject]@{ Entries = @([pscustomobject]@{ DistinguishedName = ''; Attributes = @($attribute) }); Controls = @() }
                }
                else {
                    [pscustomobject]@{ Entries = @([pscustomobject]@{ DistinguishedName = 'CN=jdoe,OU=Users,DC=corp,DC=example,DC=com'; Attributes = @() }); Controls = @() }
                }
            }
            $null = Get-AdUser -Identity jdoe
            $script:seenFilters
        }
        $filters | Should -Contain '(&(objectClass=user)(sAMAccountName=jdoe))'
    }

    It 'performs a base-scope read for a DN identity' {
        $info = InModuleScope -ModuleName IdEntity {
            $script:seenBases = [System.Collections.Generic.List[string]]::new()
            $script:seenScopes = [System.Collections.Generic.List[string]]::new()
            Mock Invoke-IdEntityLdapRequest -MockWith {
                $script:seenBases.Add($Request.DistinguishedName)
                $script:seenScopes.Add("$($Request.Scope)")
                if ($Request.DistinguishedName -eq '') {
                    $attribute = [pscustomobject]@{ Name = 'defaultNamingContext'; TestValues = @('DC=corp,DC=example,DC=com') }
                    Add-Member -InputObject $attribute -MemberType ScriptMethod -Name GetValues -Value { param($type) $this.TestValues }
                    [pscustomobject]@{ Entries = @([pscustomobject]@{ DistinguishedName = ''; Attributes = @($attribute) }); Controls = @() }
                }
                else {
                    [pscustomobject]@{ Entries = @([pscustomobject]@{ DistinguishedName = 'CN=jdoe,OU=Users,DC=corp,DC=example,DC=com'; Attributes = @() }); Controls = @() }
                }
            }
            $null = Get-AdUser -Identity 'CN=jdoe,OU=Users,DC=corp,DC=example,DC=com'
            [pscustomobject]@{ Bases = $script:seenBases; Scopes = $script:seenScopes }
        }
        @($info.Bases) | Should -Be @('', 'CN=jdoe,OU=Users,DC=corp,DC=example,DC=com')
        @($info.Scopes) | Should -Be @('Base', 'Base')
    }

    It 'refuses -Identity combined with -Filter or -LdapFilter' {
        { Get-AdUser -Identity jdoe -Filter "Name -eq 'x'" } | Should -Throw -ErrorId 'IdEntityIdentityWithFilter'
        { Get-AdUser -Identity jdoe -LdapFilter '(name=x)' } | Should -Throw -ErrorId 'IdEntityIdentityWithFilter'
    }

    It 'requires one of -Identity/-Filter/-LdapFilter' {
        { Get-AdUser } | Should -Throw -ErrorId 'IdEntityIdentityFilterRequired'
    }
}

Describe 'Get-AdGroupMember (mocked transport)' {
    BeforeEach {
        InModuleScope -ModuleName IdEntity {
            $script:IdEntityAdSessions.Clear()
            $script:IdEntityDefaultAdSessionKey = $null
            Mock New-IdEntityLdapConnection { [pscustomobject]@{ SessionOptions = [pscustomobject]@{} } }
            Mock Invoke-IdEntityLdapBind { }
            function script:New-TestMemberAttribute { param($Name_, $Values_)
                $attribute = New-Object pscustomobject -Property @{ Name = $Name_; TestValues = $Values_ }
                Add-Member -InputObject $attribute -MemberType ScriptMethod -Name GetValues -Value { param($type) $this.TestValues }
                $attribute
            }
            Mock Invoke-IdEntityLdapRequest {
                if ($Request.DistinguishedName -eq '') {
                    [pscustomobject]@{ Entries = @([pscustomobject]@{ DistinguishedName = ''; Attributes = @((script:New-TestMemberAttribute 'defaultNamingContext' @('DC=corp,DC=example,DC=com'))) }); Controls = @() }
                }
                elseif ($Request.Filter -like '(&(objectClass=group)*') {
                    [pscustomobject]@{ Entries = @([pscustomobject]@{ DistinguishedName = 'CN=Lab Users,DC=corp,DC=example,DC=com'; Attributes = @() }); Controls = @() }
                }
                elseif ($Request.Attributes -and @($Request.Attributes)[0] -eq 'member') {
                    [pscustomobject]@{
                        Entries = @([pscustomobject]@{
                            DistinguishedName = 'CN=Lab Users,DC=corp,DC=example,DC=com'
                            Attributes = @((script:New-TestMemberAttribute 'member' @('CN=John Doe,DC=corp,DC=example,DC=com', 'CN=PC1,DC=corp,DC=example,DC=com', 'CN=Nested,DC=corp,DC=example,DC=com')))
                        })
                        Controls = @()
                    }
                }
                else {
                    # Member resolution: one user, one computer, one nested group.
                    $entries = @(
                        [pscustomobject]@{ DistinguishedName = 'CN=John Doe,DC=corp,DC=example,DC=com'; Attributes = @(
                            (script:New-TestMemberAttribute 'name' @('John Doe')), (script:New-TestMemberAttribute 'sAMAccountName' @('jdoe')),
                            (script:New-TestMemberAttribute 'objectClass' @('top', 'person', 'user')) ) },
                        [pscustomobject]@{ DistinguishedName = 'CN=PC1,DC=corp,DC=example,DC=com'; Attributes = @(
                            (script:New-TestMemberAttribute 'name' @('PC1')), (script:New-TestMemberAttribute 'sAMAccountName' @('PC1$')),
                            (script:New-TestMemberAttribute 'objectClass' @('top', 'computer')) ) },
                        [pscustomobject]@{ DistinguishedName = 'CN=Nested,DC=corp,DC=example,DC=com'; Attributes = @(
                            (script:New-TestMemberAttribute 'name' @('Nested')), (script:New-TestMemberAttribute 'sAMAccountName' @('Nested')),
                            (script:New-TestMemberAttribute 'objectClass' @('top', 'group')) ) }
                    )
                    [pscustomobject]@{ Entries = $entries; Controls = @() }
                }
            }
        }
        $null = Connect-AdDirectory -Server 'dc01.corp.example.com' -AuthType Anonymous
    }

    It 'returns direct members with inferred types' {
        $members = @(Get-AdGroupMember -Identity 'Lab Users')
        $members.Count | Should -Be 3
        $members[0].PSObject.TypeNames[0] | Should -Be 'IdEntity.AdUser'
        $members[1].PSObject.TypeNames[0] | Should -Be 'IdEntity.AdComputer'
        $members[2].PSObject.TypeNames[0] | Should -Be 'IdEntity.AdGroup'
        $members[0].SamAccountName | Should -Be 'jdoe'
    }

    It 'uses the transitive matching rule for -Recursive and excludes groups' {
        $info = InModuleScope -ModuleName IdEntity {
            $script:recursiveFilters = [System.Collections.Generic.List[string]]::new()
            Mock Invoke-IdEntityLdapRequest -MockWith {
                if ($Request.DistinguishedName -eq '') {
                    $attribute = [pscustomobject]@{ Name = 'defaultNamingContext'; TestValues = @('DC=corp,DC=example,DC=com') }
                    Add-Member -InputObject $attribute -MemberType ScriptMethod -Name GetValues -Value { param($type) $this.TestValues }
                    [pscustomobject]@{ Entries = @([pscustomobject]@{ DistinguishedName = ''; Attributes = @($attribute) }); Controls = @() }
                }
                elseif ($Request.Filter -like '(&(objectClass=group)*') {
                    [pscustomobject]@{ Entries = @([pscustomobject]@{ DistinguishedName = 'CN=Lab Users,DC=corp,DC=example,DC=com'; Attributes = @() }); Controls = @() }
                }
                else {
                    $script:recursiveFilters.Add($Request.Filter)
                    [pscustomobject]@{ Entries = @(); Controls = @() }
                }
            }
            $null = Get-AdGroupMember -Identity 'Lab Users' -Recursive
            $script:recursiveFilters
        }
        $info = @($info)
        $info[0] | Should -Match '1\.2\.840\.113556\.1\.4\.1941:=CN=Lab Users'
        $info[0] | Should -Match '\(!\(objectClass=group\)\)'
    }

    It 'throws a clean error when the group does not exist' {
        { InModuleScope -ModuleName IdEntity {
            Mock Invoke-IdEntityLdapRequest -MockWith {
                if ($Request.DistinguishedName -eq '') {
                    $attribute = [pscustomobject]@{ Name = 'defaultNamingContext'; TestValues = @('DC=corp,DC=example,DC=com') }
                    Add-Member -InputObject $attribute -MemberType ScriptMethod -Name GetValues -Value { param($type) $this.TestValues }
                    [pscustomobject]@{ Entries = @([pscustomobject]@{ DistinguishedName = ''; Attributes = @($attribute) }); Controls = @() }
                }
                else {
                    [pscustomobject]@{ Entries = @(); Controls = @() }
                }
            }
            Get-AdGroupMember -Identity 'NoSuchGroup'
        } } | Should -Throw -ErrorId 'IdEntityGroupNotFound'
    }
}

Describe 'Test-AdCredential' {
    BeforeEach {
        InModuleScope -ModuleName IdEntity {
            $script:IdEntityAdSessions.Clear()
            $script:IdEntityDefaultAdSessionKey = $null
        }
    }

    It 'returns $true on a successful bind' {
        $result = InModuleScope -ModuleName IdEntity {
            Mock New-IdEntityLdapConnection {
                $fake = New-Object pscustomobject
                Add-Member -InputObject $fake -MemberType ScriptMethod -Name Bind -Value { param($credential) $true }
                $fake
            }
            $credential = [pscredential]::new('CORP\admin', (ConvertTo-SecureString 'pw' -AsPlainText -Force))
            Test-AdCredential -Server 'dc01.corp.example.com' -Credential $credential
        }
        $result | Should -BeTrue
    }

    It 'returns $false on rejected credentials (wire code 49)' {
        $result = InModuleScope -ModuleName IdEntity {
            Mock New-IdEntityLdapConnection {
                $fake = New-Object pscustomobject
                Add-Member -InputObject $fake -MemberType ScriptMethod -Name Bind -Value {
                    param($credential)
                    throw [System.DirectoryServices.Protocols.LdapException]::new(49)
                }
                $fake
            }
            $credential = [pscredential]::new('CORP\admin', (ConvertTo-SecureString 'wrong' -AsPlainText -Force))
            Test-AdCredential -Server 'dc01.corp.example.com' -Credential $credential
        }
        $result | Should -BeFalse
    }

    It 'throws on infrastructure failures (server down, code 52)' {
        { InModuleScope -ModuleName IdEntity {
            Mock New-IdEntityLdapConnection {
                $fake = New-Object pscustomobject
                Add-Member -InputObject $fake -MemberType ScriptMethod -Name Bind -Value {
                    param($credential)
                    throw [System.DirectoryServices.Protocols.LdapException]::new(52)
                }
                $fake
            }
            $credential = [pscredential]::new('CORP\admin', (ConvertTo-SecureString 'pw' -AsPlainText -Force))
            Test-AdCredential -Server 'dc01.corp.example.com' -Credential $credential
        } } | Should -Throw -ErrorId 'IdEntityCredentialTestFailed'
    }
}
