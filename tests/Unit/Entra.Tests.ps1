#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
<#
    Unit tests for the Entra ID layer: backend detection (Microsoft.Graph
    primary / Microsoft.Entra alternative), the command-execution seam
    (Entra name translation, adaptive parameter filtering, error wrapping),
    the CRUD cmdlet orchestration, and the hybrid bridge. All domain-free:
    backend modules are faked with New-Module dynamic modules and Pester
    mocks - neither Microsoft.Graph nor Microsoft.Entra needs to be installed.
#>
BeforeAll {
    $moduleManifest = Join-Path -Path (Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent) -ChildPath 'src/IdEntity.psd1'
    Import-Module $moduleManifest -Force -ErrorAction Stop

    function New-TestSecureString {
        param([string]$Text)
        [pscredential]::new('u', (ConvertTo-SecureString $Text -AsPlainText -Force)).Password
    }
}
AfterAll {
    Remove-Module -Name IdEntity -Force -ErrorAction SilentlyContinue
    Remove-Module -Name FakeGraph* -Force -ErrorAction SilentlyContinue
}

Describe 'Get-IdEntityEntraBackend' {
    BeforeEach {
        InModuleScope -ModuleName IdEntity {
            $script:IdEntityEntraBackend = $null
        }
    }

    It 'throws actionable guidance when no backend module is installed' {
        { InModuleScope -ModuleName IdEntity {
            Mock Get-Module { $null }
            $null = Get-IdEntityEntraBackend
        } } | Should -Throw -ErrorId 'IdEntityEntraBackendMissing'
    }

    It 'prefers Microsoft.Graph when it is installed' {
        $backend = InModuleScope -ModuleName IdEntity {
            Mock Get-Module { if ($ListAvailable) { 'Microsoft.Graph' } else { $null } } -ParameterFilter { $ListAvailable }
            Mock Get-Module { $null } -ParameterFilter { -not $ListAvailable }
            Get-IdEntityEntraBackend
        }
        $backend.ModuleName | Should -Be 'Microsoft.Graph'
        $backend.Type | Should -Be 'Graph'
    }

    It 'falls back to Microsoft.Entra when Graph is absent' {
        $backend = InModuleScope -ModuleName IdEntity {
            Mock Get-Module { if ($Name -eq 'Microsoft.Entra' -and $ListAvailable) { 'Microsoft.Entra' } else { $null } }
            Get-IdEntityEntraBackend
        }
        $backend.ModuleName | Should -Be 'Microsoft.Entra'
        $backend.Type | Should -Be 'Entra'
    }

    It 'honors -UseEntraModule when Microsoft.Entra is installed' {
        $backend = InModuleScope -ModuleName IdEntity {
            Mock Get-Module { if ($Name -eq 'Microsoft.Entra') { 'Microsoft.Entra' } else { $null } }
            Get-IdEntityEntraBackend -UseEntraModule
        }
        $backend.ModuleName | Should -Be 'Microsoft.Entra'
    }

    It 'refuses -UseEntraModule when Microsoft.Entra is not installed' {
        { InModuleScope -ModuleName IdEntity {
            Mock Get-Module { if ($Name -eq 'Microsoft.Graph') { 'Microsoft.Graph' } else { $null } }
            $null = Get-IdEntityEntraBackend -UseEntraModule
        } } | Should -Throw -ErrorId 'IdEntityEntraBackendMissing'
    }

    It 'returns a previously recorded backend without re-probing' {
        $backend = InModuleScope -ModuleName IdEntity {
            $script:IdEntityEntraBackend = @{ ModuleName = 'FakeGraph'; Type = 'Graph'; Connected = $true }
            Mock Get-Module { throw 'should not probe' }
            Get-IdEntityEntraBackend
        }
        $backend.ModuleName | Should -Be 'FakeGraph'
    }

    It 'imports the backend module with -Import when not yet loaded' {
        $imported = InModuleScope -ModuleName IdEntity {
            $script:IdEntityEntraBackend = @{ ModuleName = 'Microsoft.Graph'; Type = 'Graph'; Connected = $true }
            Mock Get-Module { $null }
            Mock Import-Module { $script:importedName = $Name }
            $null = Get-IdEntityEntraBackend -Import
            $script:importedName
        }
        $imported | Should -Be 'Microsoft.Graph'
    }
}

Describe 'Invoke-IdEntityEntraCommand' {
    BeforeAll {
        # A dynamic module that stands in for a loaded Graph backend.
        # NOTE: fake functions must NOT collide with IdEntity's own exported
        # names (a dynamic-module export shadows the module's export and
        # poisons resolution even after Remove-Module) - hence the translation
        # test uses Get-MgAuditLogSignIn -> Get-EntraAuditLogSignIn, which
        # IdEntity never exports.
        New-Module -Name FakeGraph {
            $script:seenSplat = $null
            $script:fakeBehavior = 'ok'
            function Get-MgUser {
                [CmdletBinding()]
                param($UserId)
                $script:seenSplat = $PSBoundParameters
                if ($script:fakeBehavior -eq 'throw') { throw 'Graph said no' }
                [pscustomobject]@{ Id = $UserId; Backend = 'Graph' }
            }
            function Get-EntraAuditLogSignIn {
                [CmdletBinding()]
                param($Top)
                $script:seenSplat = $PSBoundParameters
                [pscustomobject]@{ Top = $Top; Backend = 'Entra' }
            }
            Export-ModuleMember -Function Get-MgUser, Get-EntraAuditLogSignIn
        } | Import-Module
    }
    AfterAll {
        Remove-Module -Name FakeGraph -Force -ErrorAction SilentlyContinue
    }
    BeforeEach {
        InModuleScope -ModuleName IdEntity {
            $script:IdEntityEntraBackend = @{ ModuleName = 'FakeGraph'; Type = 'Graph'; Connected = $true }
        }
        & (Get-Module FakeGraph) { $script:fakeBehavior = 'ok'; $script:seenSplat = $null }
    }

    It 'invokes the resolved backend command and returns its output' {
        $result = InModuleScope -ModuleName IdEntity { Invoke-IdEntityEntraCommand -Command 'Get-MgUser' -Parameters @{ UserId = 'jdoe' } }
        $result.Id | Should -Be 'jdoe'
        $result.Backend | Should -Be 'Graph'
    }

    It 'translates -Mg commands to -Entra commands for the Entra backend' {
        InModuleScope -ModuleName IdEntity { $script:IdEntityEntraBackend = @{ ModuleName = 'FakeGraph'; Type = 'Entra'; Connected = $true } }
        $result = InModuleScope -ModuleName IdEntity { Invoke-IdEntityEntraCommand -Command 'Get-MgAuditLogSignIn' -Parameters @{ Top = 5 } }
        $result.Backend | Should -Be 'Entra'
        $result.Top | Should -Be 5
    }

    It 'drops parameters the resolved command does not accept' {
        $seen = InModuleScope -ModuleName IdEntity {
            $null = Invoke-IdEntityEntraCommand -Command 'Get-MgUser' -Parameters @{ UserId = 'jdoe'; BogusParameter = 'x' }
            'done'
        }
        $seen | Should -Be 'done'
        $bound = & (Get-Module FakeGraph) { $script:seenSplat }
        $bound.Keys | Should -Not -Contain 'BogusParameter'
        $bound['UserId'] | Should -Be 'jdoe'
    }

    It 'throws a clean error for commands the backend does not expose' {
        { InModuleScope -ModuleName IdEntity { Invoke-IdEntityEntraCommand -Command 'Get-MgNoSuchThing' -Parameters @{} } } | Should -Throw -ErrorId 'IdEntityEntraCommandNotFound'
    }

    It 'wraps backend failures as IdEntityGraphError' {
        & (Get-Module FakeGraph) { $script:fakeBehavior = 'throw' }
        { InModuleScope -ModuleName IdEntity { Invoke-IdEntityEntraCommand -Command 'Get-MgUser' -Parameters @{ UserId = 'jdoe' } } } | Should -Throw -ErrorId 'IdEntityGraphError'
    }
}

Describe 'Connect-IdEntityEntra' {
    BeforeAll {
        New-Module -Name FakeGraphConnect {
            $script:connectSplat = $null
            function Connect-MgGraph {
                [CmdletBinding()]
                param($Scopes, $UseDeviceAuthentication, $TenantId, $ClientId, $CertificateThumbprint, $ClientSecretCredential, $Environment)
                # NOTE: deliberately NO -NoWelcome parameter (tests adaptation).
                $script:connectSplat = $PSBoundParameters
            }
            function Connect-Entra {
                [CmdletBinding()]
                param($Scopes, $TenantId, $ClientId, $CertificateThumbprint)
                $script:connectSplat = $PSBoundParameters
            }
            Export-ModuleMember -Function Connect-MgGraph, Connect-Entra
        } | Import-Module
    }
    AfterAll {
        Remove-Module -Name FakeGraphConnect -Force -ErrorAction SilentlyContinue
    }
    BeforeEach {
        InModuleScope -ModuleName IdEntity {
            $script:IdEntityEntraBackend = $null
            Mock Get-IdEntityEntraBackend { @{ ModuleName = 'FakeGraphConnect'; Type = 'Graph'; Connected = $false } }
        }
    }

    It 'connects with delegated scopes and the device-code switch mapped' {
        Connect-IdEntityEntra -Scopes 'User.Read.All' -UseDeviceCode
        $splat = & (Get-Module FakeGraphConnect) { $script:connectSplat }
        $splat['Scopes'] | Should -Be @('User.Read.All')
        $splat['UseDeviceAuthentication'] | Should -BeTrue
        $backend = InModuleScope -ModuleName IdEntity { $script:IdEntityEntraBackend }
        $backend.Connected | Should -BeTrue
    }

    It 'passes app-only parameters through' {
        Connect-IdEntityEntra -AppOnly -TenantId 'tid' -ClientId 'cid' -CertificateThumbprint 'abc123'
        $splat = & (Get-Module FakeGraphConnect) { $script:connectSplat }
        $splat['TenantId'] | Should -Be 'tid'
        $splat['ClientId'] | Should -Be 'cid'
        $splat['CertificateThumbprint'] | Should -Be 'abc123'
    }

    It 'adapts the splat: parameters the SDK does not accept are skipped' {
        Connect-IdEntityEntra -Scopes 'User.Read.All' -NoWelcome
        $splat = & (Get-Module FakeGraphConnect) { $script:connectSplat }
        $splat.Keys | Should -Not -Contain 'NoWelcome'   # fake has no -NoWelcome
        $splat.Keys | Should -Contain 'Scopes'
    }

    It 'converts -ClientSecret into the SDK ClientSecretCredential' {
        Connect-IdEntityEntra -AppOnly -TenantId 'tid' -ClientId 'cid' -ClientSecret (New-TestSecureString 'sekrit')
        $splat = & (Get-Module FakeGraphConnect) { $script:connectSplat }
        $splat['ClientSecretCredential'].GetNetworkCredential().Password | Should -Be 'sekrit'
    }
}

Describe 'Entra CRUD cmdlets (mocked seam)' {
    BeforeEach {
        InModuleScope -ModuleName IdEntity {
            $script:entraCalls = [System.Collections.Generic.List[object]]::new()
            Mock Invoke-IdEntityEntraCommand {
                $script:entraCalls.Add([pscustomobject]@{ Command = $Command; Parameters = $Parameters })
                [pscustomobject]@{ Id = 'result' }
            }
        }
    }

    It 'Get-EntraUser by identity maps to Get-MgUser -UserId' {
        Get-EntraUser -Identity 'jdoe@corp.example.com'
        $calls = InModuleScope -ModuleName IdEntity { $script:entraCalls }
        $calls[0].Command | Should -Be 'Get-MgUser'
        $calls[0].Parameters['UserId'] | Should -Be 'jdoe@corp.example.com'
    }

    It 'Get-EntraUser with -Filter and -All maps the search parameters' {
        Get-EntraUser -Filter "startsWith(displayName,'j')" -All
        $calls = InModuleScope -ModuleName IdEntity { $script:entraCalls }
        $calls[0].Parameters['Filter'] | Should -Be "startsWith(displayName,'j')"
        $calls[0].Parameters['All'] | Should -BeTrue
    }

    It 'Get-EntraUser requires a criterion' {
        { Get-EntraUser } | Should -Throw -ErrorId 'IdEntityEntraUserCriteriaRequired'
    }

    It 'New-EntraUser builds a passwordProfile and enables the account' {
        New-EntraUser -DisplayName 'Jane' -UserPrincipalName 'jj@corp.example.com' -MailNickname jj -Password (New-TestSecureString 'P@ss') -ForceChangePasswordNextSignIn -Confirm:$false
        $call = (InModuleScope -ModuleName IdEntity { $script:entraCalls })[0]
        $call.Command | Should -Be 'New-MgUser'
        $call.Parameters['AccountEnabled'] | Should -BeTrue
        $call.Parameters['PasswordProfile']['password'] | Should -Be 'P@ss'
        $call.Parameters['PasswordProfile']['forceChangePasswordNextSignIn'] | Should -BeTrue
    }

    It 'New-EntraUser without -Password creates a disabled account' {
        New-EntraUser -DisplayName 'Jane' -UserPrincipalName 'jj@corp.example.com' -MailNickname jj -Confirm:$false
        $call = (InModuleScope -ModuleName IdEntity { $script:entraCalls })[0]
        $call.Parameters['AccountEnabled'] | Should -BeFalse
        $call.Parameters.ContainsKey('PasswordProfile') | Should -BeFalse
    }

    It 'New-EntraUser -WhatIf sends nothing' {
        New-EntraUser -DisplayName 'Ghost' -UserPrincipalName 'g@x' -MailNickname g -WhatIf
        (InModuleScope -ModuleName IdEntity { @($script:entraCalls).Count }) | Should -Be 0
    }

    It 'Set-EntraUser sends only the provided properties' {
        Set-EntraUser -Identity 'jdoe@corp.example.com' -DisplayName 'John Q. Doe' -Confirm:$false
        $call = (InModuleScope -ModuleName IdEntity { $script:entraCalls })[0]
        $call.Command | Should -Be 'Update-MgUser'
        $call.Parameters['UserId'] | Should -Be 'jdoe@corp.example.com'
        $call.Parameters['DisplayName'] | Should -Be 'John Q. Doe'
        $call.Parameters.Keys | Should -Not -Contain 'JobTitle'
    }

    It 'Remove-EntraUser maps to Remove-MgUser' {
        Remove-EntraUser -Identity 'jdoe@corp.example.com' -Confirm:$false
        $call = (InModuleScope -ModuleName IdEntity { $script:entraCalls })[0]
        $call.Command | Should -Be 'Remove-MgUser'
    }

    It 'Get-EntraGroup by identity maps to Get-MgGroup -GroupId' {
        Get-EntraGroup -Identity 'Lab Users'
        $call = (InModuleScope -ModuleName IdEntity { $script:entraCalls })[0]
        $call.Command | Should -Be 'Get-MgGroup'
        $call.Parameters['GroupId'] | Should -Be 'Lab Users'
    }

    It 'New-EntraGroup -Unified sets the Unified group type' {
        New-EntraGroup -DisplayName 'Lab' -MailNickname 'lab' -Unified -Confirm:$false
        $call = (InModuleScope -ModuleName IdEntity { $script:entraCalls })[0]
        $call.Command | Should -Be 'New-MgGroup'
        $call.Parameters['GroupTypes'] | Should -Be @('Unified')
    }

    It 'Add-EntraGroupMember issues one member call per member' {
        Add-EntraGroupMember -Identity 'Lab Users' -Members 'a@x', 'b@x' -Confirm:$false
        $calls = InModuleScope -ModuleName IdEntity { @($script:entraCalls) }
        $calls.Count | Should -Be 2
        $calls[0].Command | Should -Be 'New-MgGroupMember'
        $calls[0].Parameters['DirectoryObjectId'] | Should -Be 'a@x'
        $calls[1].Parameters['DirectoryObjectId'] | Should -Be 'b@x'
    }

    It 'Remove-EntraGroupMember maps to Remove-MgGroupMember' {
        Remove-EntraGroupMember -Identity 'Lab Users' -Members 'a@x' -Confirm:$false
        $call = (InModuleScope -ModuleName IdEntity { $script:entraCalls })[0]
        $call.Command | Should -Be 'Remove-MgGroupMember'
    }

    It 'Get-EntraServicePrincipal by identity maps to Get-MgServicePrincipal' {
        Get-EntraServicePrincipal -Identity 'SharePoint Online'
        $call = (InModuleScope -ModuleName IdEntity { $script:entraCalls })[0]
        $call.Command | Should -Be 'Get-MgServicePrincipal'
        $call.Parameters['ServicePrincipalId'] | Should -Be 'SharePoint Online'
    }

    It 'Set-EntraUserPassword builds the passwordProfile' {
        Set-EntraUserPassword -Identity 'jdoe@corp.example.com' -New (New-TestSecureString 'NewP@ss') -ForceChangePasswordNextSignIn -Confirm:$false
        $call = (InModuleScope -ModuleName IdEntity { $script:entraCalls })[0]
        $call.Command | Should -Be 'Update-MgUser'
        $call.Parameters['PasswordProfile']['password'] | Should -Be 'NewP@ss'
        $call.Parameters['PasswordProfile']['forceChangePasswordNextSignIn'] | Should -BeTrue
    }

    It 'Get-EntraSignInLog maps -Top and -All' {
        Get-EntraSignInLog -Top 50
        Get-EntraSignInLog -All
        $calls = InModuleScope -ModuleName IdEntity { @($script:entraCalls) }
        $calls[0].Command | Should -Be 'Get-MgAuditLogSignIn'
        $calls[0].Parameters['Top'] | Should -Be 50
        $calls[1].Parameters['All'] | Should -BeTrue
    }
}

Describe 'Get-AdHybridUser' {
    BeforeEach {
        $script:sidBytes = [byte[]](0x01, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x05, 0x12, 0x00, 0x00, 0x00)  # S-1-5-18
        InModuleScope -ModuleName IdEntity -Parameters @{ SidBytes = $script:sidBytes } {
            param($SidBytes)
            $script:IdEntityAdSessions.Clear()
            $script:IdEntityDefaultAdSessionKey = $null
            $script:IdEntityEntraBackend = $null
            $script:hybridCalls = [System.Collections.Generic.List[object]]::new()
            # AD side: fake a resolved user entry.
            Mock Get-IdEntityActiveSession { [pscustomobject]@{ Server = 'dc01'; Options = [IdEntityAdSessionOption]::new(); Connection = [pscustomobject]@{}; Key = 'k' } }
            Mock Get-IdEntityAdObjectDn {
                $sidAttribute = [pscustomobject]@{ Name = 'objectSid'; TestValues = @($script:hybridSidBytes) }
                Add-Member -InputObject $sidAttribute -MemberType ScriptMethod -Name GetValues -Value { param($type) $this.TestValues }
                $upnAttribute = [pscustomobject]@{ Name = 'userPrincipalName'; TestValues = @('jdoe@corp.example.com') }
                Add-Member -InputObject $upnAttribute -MemberType ScriptMethod -Name GetValues -Value { param($type) $this.TestValues }
                $samAttribute = [pscustomobject]@{ Name = 'sAMAccountName'; TestValues = @('jdoe') }
                Add-Member -InputObject $samAttribute -MemberType ScriptMethod -Name GetValues -Value { param($type) $this.TestValues }
                $nameAttribute = [pscustomobject]@{ Name = 'displayName'; TestValues = @('John Doe') }
                Add-Member -InputObject $nameAttribute -MemberType ScriptMethod -Name GetValues -Value { param($type) $this.TestValues }
                [pscustomobject]@{ DistinguishedName = 'CN=John Doe,DC=corp,DC=example,DC=com'; Attributes = @($sidAttribute, $upnAttribute, $samAttribute, $nameAttribute) }
            }
            $script:hybridSidBytes = $SidBytes
            # Entra side: fake seam.
            Mock Invoke-IdEntityEntraCommand {
                $script:hybridCalls.Add($Parameters)
                if ($script:hybridBehavior -eq 'throw') { throw (ConvertTo-IdEntityErrorRecord -Message 'backend down' -ErrorId 'IdEntityGraphError' -Category ConnectionError) }
                if ($script:hybridBehavior -eq 'noSidMatch') {
                    if ($Parameters['Filter'] -like 'onPremisesSecurityIdentifier*') { return $null }
                }
                [pscustomobject]@{ Id = 'entra-user'; UserPrincipalName = 'jdoe@corp.example.com' }
            }
            $script:hybridBehavior = 'ok'
        }
    }

    It 'matches on onPremisesSecurityIdentifier and returns both sides' {
        $result = Get-AdHybridUser -Identity jdoe
        $result.PSObject.TypeNames[0] | Should -Be 'IdEntity.AdHybridUser'
        $result.MatchedOn | Should -Be 'onPremisesSecurityIdentifier'
        $result.OnPremises.SamAccountName | Should -Be 'jdoe'
        $result.OnPremises.objectSid | Should -Be 'S-1-5-18'
        $result.Entra.Id | Should -Be 'entra-user'
        # @() wrap: InModuleScope unrolls the returned single-element array,
        # so without it $calls would be the bare hashtable (whose .Count is
        # the KEY count - 2 - not the call count).
        $calls = @(InModuleScope -ModuleName IdEntity { @($script:hybridCalls) })
        $calls.Count | Should -Be 1
        $calls[0]['Filter'] | Should -Be "onPremisesSecurityIdentifier eq 'S-1-5-18'"
    }

    It 'falls back to userPrincipalName when the SID lookup is empty' {
        InModuleScope -ModuleName IdEntity { $script:hybridBehavior = 'noSidMatch' }
        $result = Get-AdHybridUser -Identity jdoe
        $result.MatchedOn | Should -Be 'userPrincipalName'
        $calls = InModuleScope -ModuleName IdEntity { @($script:hybridCalls) }
        $calls.Count | Should -Be 2
        $calls[1]['Filter'] | Should -Be "userPrincipalName eq 'jdoe@corp.example.com'"
    }

    It 'returns the AD side with a warning when Entra is unavailable' {
        InModuleScope -ModuleName IdEntity { $script:hybridBehavior = 'throw' }
        $result = Get-AdHybridUser -Identity jdoe
        $result.Entra | Should -BeNullOrEmpty
        $result.MatchedOn | Should -Be 'None'
        $result.OnPremises.SamAccountName | Should -Be 'jdoe'
    }
}
