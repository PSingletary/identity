#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
<#
    Regression and contract tests for the Entra / Graph backend seam findings:

      EN-1  UseDeviceCode (not the alias) is the splat key and is never
            silently dropped; auth-flow parameters fail loud when unbound;
            alias binding works
      EN-2 / EN-4  one explicit Graph->Entra command map (no wildcard
            replacement), resolved across Microsoft.Graph* / Microsoft.Entra*
            submodule names, parameter renames applied, filter-constraining
            parameters never silently dropped
      EN-3  Remove-EntraGroupMember calls
            Remove-MgGroupMemberDirectoryObjectByRef (Graph) or
            Remove-EntraGroupMember with DirectoryObjectId->MemberId (Entra)
      EN-5  Get-EntraUser -SearchString filters on BOTH backends (Graph:
            Search + ConsistencyLevel=eventual; Entra: SearchString)
      EN-6  OData string literals are escaped (apostrophe doubled)

    Domain-free: fake backend modules are dynamic modules that record the
    splats they receive. Fakes never export a name IdEntity also exports
    (a dynamic-module export shadows IdEntity's command); colliding Entra
    target names are exercised through proxy functions returned by a mocked
    Get-Command.
#>
BeforeAll {
    $moduleManifest = Join-Path -Path (Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent) -ChildPath 'src/IdEntity.psd1'
    Import-Module $moduleManifest -Force -ErrorAction Stop
    . (Join-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -ChildPath 'Fakes/TestHelpers.ps1')

    function Set-TestRecordedBackend {
        param([hashtable]$Backend)
        InModuleScope -ModuleName IdEntity -Parameters @{ Backend = $Backend } {
            param($Backend)
            $script:IdEntityEntraBackend = $Backend
        }
    }

    function Set-TestBackendMock {
        param([hashtable]$Backend)
        InModuleScope -ModuleName IdEntity -Parameters @{ Backend = $Backend } {
            param($Backend)
            $script:IdEntityEntraBackend = $null
            $script:reviewBackend = $Backend
            Mock Get-IdEntityEntraBackend { $script:reviewBackend }
            Mock Import-Module { }
        }
    }
}
AfterAll {
    Remove-Module -Name IdEntity -Force -ErrorAction SilentlyContinue
}

Describe 'Get-IdEntityEntraCommandMap (EN-2)' {
    It '<GraphCommand> maps to <EntraCommand>' -ForEach @(
        @{ GraphCommand = 'Get-MgUser';                                  EntraCommand = 'Get-EntraUser' }
        @{ GraphCommand = 'Update-MgUser';                               EntraCommand = 'Set-EntraUser' }
        @{ GraphCommand = 'New-MgUser';                                  EntraCommand = 'New-EntraUser' }
        @{ GraphCommand = 'Remove-MgUser';                               EntraCommand = 'Remove-EntraUser' }
        @{ GraphCommand = 'Get-MgGroup';                                 EntraCommand = 'Get-EntraGroup' }
        @{ GraphCommand = 'New-MgGroup';                                 EntraCommand = 'New-EntraGroup' }
        @{ GraphCommand = 'Remove-MgGroup';                              EntraCommand = 'Remove-EntraGroup' }
        @{ GraphCommand = 'New-MgGroupMember';                           EntraCommand = 'New-EntraGroupMember' }
        @{ GraphCommand = 'Remove-MgGroupMemberDirectoryObjectByRef';    EntraCommand = 'Remove-EntraGroupMember' }
        @{ GraphCommand = 'Get-MgAuditLogSignIn';                        EntraCommand = 'Get-EntraAuditSignInLog' }
        @{ GraphCommand = 'Get-MgServicePrincipal';                      EntraCommand = 'Get-EntraServicePrincipal' }
    ) {
        $entry = InModuleScope -ModuleName IdEntity -Parameters @{ GraphCommand = $_.GraphCommand } {
            param($GraphCommand)
            $map = Get-IdEntityEntraCommandMap
            $map[$GraphCommand]
        }
        $entry | Should -Not -BeNullOrEmpty
        $entry['Entra'] | Should -BeExactly $_.EntraCommand
    }

    It 'declares the parameter renames (Search->SearchString, DirectoryObjectId->MemberId)' -ForEach @(
        @{ GraphCommand = 'Get-MgUser';                               GraphParameter = 'Search';           EntraParameter = 'SearchString' }
        @{ GraphCommand = 'Get-MgGroup';                              GraphParameter = 'Search';           EntraParameter = 'SearchString' }
        @{ GraphCommand = 'Get-MgServicePrincipal';                   GraphParameter = 'Search';           EntraParameter = 'SearchString' }
        @{ GraphCommand = 'New-MgGroupMember';                        GraphParameter = 'DirectoryObjectId'; EntraParameter = 'MemberId' }
        @{ GraphCommand = 'Remove-MgGroupMemberDirectoryObjectByRef'; GraphParameter = 'DirectoryObjectId'; EntraParameter = 'MemberId' }
    ) {
        $rename = InModuleScope -ModuleName IdEntity -Parameters @{ GraphCommand = $_.GraphCommand } {
            param($GraphCommand)
            $map = Get-IdEntityEntraCommandMap
            $entry = $map[$GraphCommand]
            if ($entry -and $entry['Parameters']) { $entry['Parameters'] } else { @{} }
        }
        $rename | Should -Not -BeNullOrEmpty
        $rename[$_.GraphParameter] | Should -BeExactly $_.EntraParameter
    }

    It 'returns a hashtable and does not silently map an unknown Graph command' {
        $result = InModuleScope -ModuleName IdEntity {
            $map = Get-IdEntityEntraCommandMap
            [pscustomobject]@{
                IsHashtable   = $map -is [hashtable]
                UnknownExists = $map.ContainsKey('Get-MgNoSuchThing')
                Entries       = $map.Count
            }
        }
        $result.IsHashtable | Should -BeTrue
        $result.UnknownExists | Should -BeFalse
        $result.Entries | Should -BeGreaterThan 10
    }
}

Describe 'Connect-IdEntityEntra sends UseDeviceCode (EN-1)' {
    BeforeAll {
        New-Module -Name FakeConnectGraphReview -ScriptBlock {
            $script:connectSplat = $null
            function Connect-MgGraph {
                [CmdletBinding()]
                param(
                    [Alias('UseDeviceAuthentication')]
                    [switch]$UseDeviceCode,
                    [string[]]$Scopes,
                    [string]$ClientId,
                    [string]$TenantId,
                    [string]$CertificateThumbprint,
                    [pscredential]$ClientSecretCredential,
                    [string]$Environment,
                    [switch]$NoWelcome
                )
                $script:connectSplat = @{}
                foreach ($key in $PSBoundParameters.Keys) { $script:connectSplat[$key] = $PSBoundParameters[$key] }
            }
            Export-ModuleMember -Function Connect-MgGraph
        } | Import-Module
    }
    AfterAll {
        Remove-Module -Name FakeConnectGraphReview -Force -ErrorAction SilentlyContinue
    }
    BeforeEach {
        & (Get-Module FakeConnectGraphReview) { $script:connectSplat = $null }
        Set-TestBackendMock -Backend @{ ModuleName = 'FakeConnectGraphReview'; Type = 'Graph'; Connected = $false }
    }

    It 'binds UseDeviceCode (not UseDeviceAuthentication) on the fake Connect-MgGraph' {
        Connect-IdEntityEntra -Scopes 'User.Read.All' -UseDeviceCode
        $splat = & (Get-Module FakeConnectGraphReview) { $script:connectSplat }
        $splat | Should -Not -BeNullOrEmpty
        $splat.ContainsKey('UseDeviceCode') | Should -BeTrue
        $splat['UseDeviceCode'] | Should -BeTrue
        $splat.ContainsKey('UseDeviceAuthentication') | Should -BeFalse
        $splat['Scopes'] | Should -Be @('User.Read.All')
        $backend = InModuleScope -ModuleName IdEntity { $script:IdEntityEntraBackend }
        $backend.Connected | Should -BeTrue
    }

    It 'passes app-only auth parameters through to the backend' {
        Connect-IdEntityEntra -AppOnly -TenantId 'tid' -ClientId 'cid' -CertificateThumbprint 'abc123' -NoWelcome
        $splat = & (Get-Module FakeConnectGraphReview) { $script:connectSplat }
        $splat['TenantId'] | Should -Be 'tid'
        $splat['ClientId'] | Should -Be 'cid'
        $splat['CertificateThumbprint'] | Should -Be 'abc123'
        $splat['NoWelcome'] | Should -BeTrue
    }
}

Describe 'Connect-IdEntityEntra fails loud on unsupported auth-flow parameters (EN-1)' {
    BeforeAll {
        New-Module -Name FakeConnectNoDevice -ScriptBlock {
            function Connect-MgGraph {
                [CmdletBinding()]
                param([string[]]$Scopes, [string]$TenantId, [string]$ClientId)
            }
            Export-ModuleMember -Function Connect-MgGraph
        } | Import-Module
    }
    AfterAll {
        Remove-Module -Name FakeConnectNoDevice -Force -ErrorAction SilentlyContinue
    }
    BeforeEach {
        Set-TestBackendMock -Backend @{ ModuleName = 'FakeConnectNoDevice'; Type = 'Graph'; Connected = $false }
    }

    It 'throws IdEntityEntraParameterUnsupported for -UseDeviceCode when neither the parameter nor its alias exists' {
        $errorRecord = $null
        try {
            Connect-IdEntityEntra -UseDeviceCode
        }
        catch {
            $errorRecord = $_
        }
        $errorRecord | Should -Not -BeNullOrEmpty
        $errorRecord.FullyQualifiedErrorId | Should -Be 'IdEntityEntraParameterUnsupported'
        [string]$errorRecord.TargetObject | Should -Be 'UseDeviceCode'
    }

    It 'throws IdEntityEntraParameterUnsupported for -Environment when the backend does not accept it' {
        $errorRecord = $null
        try {
            Connect-IdEntityEntra -Environment 'USGov'
        }
        catch {
            $errorRecord = $_
        }
        $errorRecord | Should -Not -BeNullOrEmpty
        $errorRecord.FullyQualifiedErrorId | Should -Be 'IdEntityEntraParameterUnsupported'
        [string]$errorRecord.TargetObject | Should -Be 'Environment'
    }

    It 'throws IdEntityEntraParameterUnsupported for -NoWelcome when the backend does not accept it' {
        $errorRecord = $null
        try {
            Connect-IdEntityEntra -Scopes 'User.Read.All' -NoWelcome
        }
        catch {
            $errorRecord = $_
        }
        $errorRecord | Should -Not -BeNullOrEmpty
        $errorRecord.FullyQualifiedErrorId | Should -Be 'IdEntityEntraParameterUnsupported'
        [string]$errorRecord.TargetObject | Should -Be 'NoWelcome'
    }
}

Describe 'Connect-IdEntityEntra binds a splat key that is a parameter alias (EN-1)' {
    BeforeAll {
        New-Module -Name FakeConnectAlias -ScriptBlock {
            $script:connectSplat = $null
            function Connect-MgGraph {
                [CmdletBinding()]
                param(
                    [Alias('UseDeviceCode')]
                    [switch]$UseDeviceAuthentication,
                    [string[]]$Scopes,
                    [string]$TenantId,
                    [string]$ClientId
                )
                $script:connectSplat = @{}
                foreach ($key in $PSBoundParameters.Keys) { $script:connectSplat[$key] = $PSBoundParameters[$key] }
            }
            Export-ModuleMember -Function Connect-MgGraph
        } | Import-Module
    }
    AfterAll {
        Remove-Module -Name FakeConnectAlias -Force -ErrorAction SilentlyContinue
    }

    It 'binds the requested UseDeviceCode key to a parameter that declares it as an alias' {
        & (Get-Module FakeConnectAlias) { $script:connectSplat = $null }
        Set-TestBackendMock -Backend @{ ModuleName = 'FakeConnectAlias'; Type = 'Graph'; Connected = $false }
        Connect-IdEntityEntra -Scopes 'User.Read.All' -UseDeviceCode
        $splat = & (Get-Module FakeConnectAlias) { $script:connectSplat }
        $splat | Should -Not -BeNullOrEmpty
        $splat['UseDeviceAuthentication'] | Should -BeTrue
    }
}

Describe 'Connect-IdEntityEntra uses Connect-Entra on the Entra backend (EN-1/EN-2)' {
    BeforeAll {
        New-Module -Name FakeEntraConnect -ScriptBlock {
            $script:connectSplat = $null
            function Connect-Entra {
                [CmdletBinding()]
                param(
                    [Alias('UseDeviceAuthentication')]
                    [switch]$UseDeviceCode,
                    [string[]]$Scopes,
                    [string]$ClientId,
                    [string]$TenantId,
                    [string]$CertificateThumbprint,
                    [string]$CertificateSubjectName,
                    [pscredential]$ClientSecretCredential,
                    [string]$Environment,
                    [switch]$NoWelcome
                )
                $script:connectSplat = @{}
                foreach ($key in $PSBoundParameters.Keys) { $script:connectSplat[$key] = $PSBoundParameters[$key] }
            }
            Export-ModuleMember -Function Connect-Entra
        } | Import-Module
    }
    AfterAll {
        Remove-Module -Name FakeEntraConnect -Force -ErrorAction SilentlyContinue
    }

    It 'invokes Connect-Entra with UseDeviceCode and scopes' {
        & (Get-Module FakeEntraConnect) { $script:connectSplat = $null }
        Set-TestBackendMock -Backend @{ ModuleName = 'FakeEntraConnect'; Type = 'Entra'; Connected = $false }
        Connect-IdEntityEntra -Scopes 'User.Read.All' -UseDeviceCode
        $splat = & (Get-Module FakeEntraConnect) { $script:connectSplat }
        $splat | Should -Not -BeNullOrEmpty
        $splat['UseDeviceCode'] | Should -BeTrue
        $splat.ContainsKey('UseDeviceAuthentication') | Should -BeFalse
        $splat['Scopes'] | Should -Be @('User.Read.All')
        $backend = InModuleScope -ModuleName IdEntity { $script:IdEntityEntraBackend }
        $backend.Type | Should -Be 'Entra'
        $backend.Connected | Should -BeTrue
    }
}

Describe 'Get-EntraUser -SearchString semantics (EN-5)' {
    BeforeAll {
        New-Module -Name FakeEntraUserGraph -ScriptBlock {
            $script:userCalls = [System.Collections.Generic.List[object]]::new()
            function Get-MgUser {
                [CmdletBinding()]
                param(
                    [string]$UserId,
                    [string]$Filter,
                    [string]$Search,
                    [int]$Top,
                    [string]$ConsistencyLevel,
                    [switch]$All,
                    [string[]]$Property,
                    [string[]]$ExpandProperty,
                    [int]$PageSize,
                    [string]$CountVariable,
                    [hashtable]$Headers
                )
                $copy = @{}
                foreach ($key in $PSBoundParameters.Keys) { $copy[$key] = $PSBoundParameters[$key] }
                $script:userCalls.Add($copy)
                [pscustomobject]@{ Id = $UserId; Search = $Search; Filter = $Filter; Backend = 'GraphFake' }
            }
            Export-ModuleMember -Function Get-MgUser
        } | Import-Module
    }
    AfterAll {
        Remove-Module -Name FakeEntraUserGraph -Force -ErrorAction SilentlyContinue
    }
    BeforeEach {
        & (Get-Module FakeEntraUserGraph) { $script:userCalls = [System.Collections.Generic.List[object]]::new() }
        InModuleScope -ModuleName IdEntity { $script:IdEntityEntraBackend = $null }
    }

    Context 'Graph backend (end-to-end through the seam)' {
        BeforeEach {
            Set-TestRecordedBackend -Backend @{ ModuleName = 'FakeEntraUserGraph'; Type = 'Graph'; Connected = $true }
        }

        It 'sends Search (displayName/userPrincipalName/mail) and ConsistencyLevel=eventual, never an unfiltered call' {
            $null = Get-EntraUser -SearchString 'jdoe'
            $calls = @(& (Get-Module FakeEntraUserGraph) { @($script:userCalls) })
            @($calls).Count | Should -Be 1
            $call = $calls[0]
            [string]$call['Search'] | Should -Not -BeNullOrEmpty
            [string]$call['Search'] | Should -Match 'jdoe'
            [string]$call['Search'] | Should -Match 'displayName'
            [string]$call['Search'] | Should -Match 'userPrincipalName'
            [string]$call['Search'] | Should -Match 'mail'
            [string]$call['ConsistencyLevel'] | Should -Be 'eventual'
            $call.ContainsKey('SearchString') | Should -BeFalse
            $unfiltered = @($calls | Where-Object { -not $_.ContainsKey('Search') -and -not $_.ContainsKey('Filter') })
            $unfiltered.Count | Should -Be 0
        }
    }

    Context 'Graph backend (parameters reaching the seam)' {
        BeforeEach {
            Set-TestRecordedBackend -Backend @{ ModuleName = 'FakeEntraUserGraph'; Type = 'Graph'; Connected = $true }
        }

        It 'passes -Filter through unchanged and does not invent a search' {
            $captured = @(InModuleScope -ModuleName IdEntity {
                    $script:captured = [System.Collections.Generic.List[object]]::new()
                    Mock Invoke-IdEntityEntraCommand {
                        $script:captured.Add($Parameters)
                        [pscustomobject]@{ Id = 'result' }
                    }
                    $null = Get-EntraUser -Filter "startswith(displayName,'j')"
                    @($script:captured)
                })
            @($captured).Count | Should -Be 1
            $captured[0]['Filter'] | Should -Be "startswith(displayName,'j')"
        }

        It 'escapes double quotes and backslashes in the Graph $search expression' {
            $captured = @(InModuleScope -ModuleName IdEntity {
                    $script:captured = [System.Collections.Generic.List[object]]::new()
                    Mock Invoke-IdEntityEntraCommand {
                        $script:captured.Add($Parameters)
                        [pscustomobject]@{ Id = 'result' }
                    }
                    $null = Get-EntraUser -SearchString 'a"b'
                    $null = Get-EntraUser -SearchString 'a\b'
                    @($script:captured)
                })
            @($captured).Count | Should -Be 2
            [string]$captured[0]['Search'] | Should -Match 'displayName:a\\"b'
            [string]$captured[1]['Search'] | Should -Match 'displayName:a\\\\b'
            $captured[0]['ConsistencyLevel'] | Should -Be 'eventual'
            $captured[1]['ConsistencyLevel'] | Should -Be 'eventual'
        }
    }

    Context 'Entra backend' {
        BeforeEach {
            Set-TestRecordedBackend -Backend @{ ModuleName = 'FakeEntraUserGraph'; Type = 'Entra'; Connected = $true }
        }

        It 'passes SearchString (the constraining parameter) to the seam' {
            $captured = @(InModuleScope -ModuleName IdEntity {
                    $script:captured = [System.Collections.Generic.List[object]]::new()
                    Mock Invoke-IdEntityEntraCommand {
                        $script:captured.Add($Parameters)
                        [pscustomobject]@{ Id = 'result' }
                    }
                    $null = Get-EntraUser -SearchString 'jdoe'
                    @($script:captured)
                })
            @($captured).Count | Should -Be 1
            $captured[0]['SearchString'] | Should -Be 'jdoe'
            $unfiltered = @($captured | Where-Object { -not $_.ContainsKey('SearchString') -and -not $_.ContainsKey('Filter') -and -not $_.ContainsKey('Search') })
            $unfiltered.Count | Should -Be 0
        }
    }
}

Describe 'Get-AdHybridUser OData escaping (EN-6)' {
    It '<Value> => <Expected>' -ForEach @(
        @{ Value = "a'b"; Expected = "a''b" }
        @{ Value = "o'brien@corp.example.com"; Expected = "o''brien@corp.example.com" }
        @{ Value = "a'b'c"; Expected = "a''b''c" }
        @{ Value = 'plain'; Expected = 'plain' }
        @{ Value = ''; Expected = '' }
    ) {
        $result = InModuleScope -ModuleName IdEntity -Parameters @{ Value = $_.Value } {
            param($Value)
            ConvertTo-IdEntityODataEscapedString -Value $Value
        }
        $result | Should -BeExactly $_.Expected
    }

    It 'doubles apostrophes in the userPrincipalName fallback Filter sent to Get-MgUser' {
        $sidBytes = [byte[]](0x01, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x05, 0x12, 0x00, 0x00, 0x00)
        $entry = New-TestFakeEntry -DistinguishedName "CN=O'Brien,OU=Users,DC=corp,DC=example,DC=com" -Attributes @(
            (New-TestFakeAttribute -Name 'objectSid' -Values $sidBytes),
            (New-TestFakeAttribute -Name 'userPrincipalName' -Values @("o'brien@corp.example.com")),
            (New-TestFakeAttribute -Name 'sAMAccountName' -Values @('obrien')),
            (New-TestFakeAttribute -Name 'displayName' -Values @("O'Brien"))
        )
        $result = InModuleScope -ModuleName IdEntity -Parameters @{ Entry = $entry } {
            param($Entry)
            $script:IdEntityAdSessions.Clear()
            $script:IdEntityDefaultAdSessionKey = $null
            $script:IdEntityEntraBackend = $null
            $script:hybridEntry = $Entry
            $script:hybridCalls = [System.Collections.Generic.List[object]]::new()
            Mock Get-IdEntityActiveSession { [pscustomobject]@{ Server = 'dc01'; Options = [IdEntityAdSessionOption]::new(); Connection = [pscustomobject]@{}; Key = 'k' } }
            Mock Get-IdEntityAdObjectDn { $script:hybridEntry }
            Mock Invoke-IdEntityEntraCommand {
                $copy = @{}
                foreach ($key in $Parameters.Keys) { $copy[$key] = $Parameters[$key] }
                $script:hybridCalls.Add($copy)
                if ($Parameters.ContainsKey('Filter') -and [string]$Parameters['Filter'] -like 'onPremisesSecurityIdentifier*') { return $null }
                [pscustomobject]@{ Id = 'entra-user'; UserPrincipalName = "o'brien@corp.example.com" }
            }
            $hybrid = Get-AdHybridUser -Identity obrien
            [pscustomobject]@{ Result = $hybrid; Calls = @($script:hybridCalls) }
        }
        $result.Result.MatchedOn | Should -Be 'userPrincipalName'
        @($result.Calls).Count | Should -Be 2
        $upnFilter = [string]$result.Calls[1]['Filter']
        $upnFilter | Should -Be "userPrincipalName eq 'o''brien@corp.example.com'"
        $upnFilter | Should -Match "o''brien@corp\.example\.com"
    }
}

Describe 'Resolve-IdEntityEntraCommand (EN-2/EN-4)' {
    BeforeAll {
        New-Module -Name FakeGraphReviewResolve -ScriptBlock {
            function Get-MgUser {
                [CmdletBinding()]
                param([string]$UserId, [string]$Filter, [string]$Search, [int]$Top, [string]$ConsistencyLevel, [switch]$All, [string[]]$Property)
                [pscustomobject]@{ Id = $UserId }
            }
            Export-ModuleMember -Function Get-MgUser
        } | Import-Module
        New-Module -Name FakeEntraReviewResolve -ScriptBlock {
            $script:groupMemberSplat = $null
            function New-EntraGroupMember {
                [CmdletBinding()]
                param([string]$GroupId, [string]$MemberId)
                $script:groupMemberSplat = @{}
                foreach ($key in $PSBoundParameters.Keys) { $script:groupMemberSplat[$key] = $PSBoundParameters[$key] }
            }
            function Get-EntraReviewProxy {
                [CmdletBinding()]
                param([string]$UserId, [string]$Filter, [string]$SearchString, [string]$GroupId, [string]$MemberId)
            }
            Export-ModuleMember -Function New-EntraGroupMember, Get-EntraReviewProxy
        } | Import-Module
    }
    AfterAll {
        Remove-Module -Name FakeGraphReviewResolve, FakeEntraReviewResolve -Force -ErrorAction SilentlyContinue
    }

    It 'resolves a Graph command from a fake module by exact backend module name' {
        $result = InModuleScope -ModuleName IdEntity {
            Resolve-IdEntityEntraCommand -Command 'Get-MgUser' -Backend @{ ModuleName = 'FakeGraphReviewResolve'; Type = 'Graph' }
        }
        $result | Should -Not -BeNullOrEmpty
        $result['Name'] | Should -Be 'Get-MgUser'
        $result['Command'].ModuleName | Should -Be 'FakeGraphReviewResolve'
        $result['ParameterMap'].Count | Should -Be 0
    }

    It 'resolves New-MgGroupMember to New-EntraGroupMember with the DirectoryObjectId->MemberId map' {
        $result = InModuleScope -ModuleName IdEntity {
            Resolve-IdEntityEntraCommand -Command 'New-MgGroupMember' -Backend @{ ModuleName = 'FakeEntraReviewResolve'; Type = 'Entra' }
        }
        $result | Should -Not -BeNullOrEmpty
        $result['Name'] | Should -Be 'New-EntraGroupMember'
        $result['Command'].ModuleName | Should -Be 'FakeEntraReviewResolve'
        $result['ParameterMap']['DirectoryObjectId'] | Should -Be 'MemberId'
    }

    It 'returns $null for an Entra command that is not in the map (no wildcard guessing)' {
        $result = InModuleScope -ModuleName IdEntity {
            $script:reviewUnexpectedLookup = $false
            Mock Get-Command {
                $script:reviewUnexpectedLookup = $true
                return $null
            }
            Resolve-IdEntityEntraCommand -Command 'Get-MgNoSuchThing' -Backend @{ ModuleName = 'FakeEntraReviewResolve'; Type = 'Entra' }
        }
        $result | Should -BeNullOrEmpty
        $lookedUp = InModuleScope -ModuleName IdEntity { $script:reviewUnexpectedLookup }
        $lookedUp | Should -BeFalse
    }

    It 'applies the map for <GraphCommand> using the parameter map (<GraphParameter> -> <EntraParameter>)' -ForEach @(
        @{ GraphCommand = 'Get-MgUser';                               EntraCommand = 'Get-EntraUser';      GraphParameter = 'Search';           EntraParameter = 'SearchString' }
        @{ GraphCommand = 'Update-MgUser';                            EntraCommand = 'Set-EntraUser';      GraphParameter = 'DisplayName';      EntraParameter = 'DisplayName' }
        @{ GraphCommand = 'Remove-MgGroupMemberDirectoryObjectByRef'; EntraCommand = 'Remove-EntraGroupMember'; GraphParameter = 'DirectoryObjectId'; EntraParameter = 'MemberId' }
    ) {
        $result = InModuleScope -ModuleName IdEntity -Parameters @{ GraphCommand = $_.GraphCommand } {
            param($GraphCommand)
            $script:reviewResolveProxy = Get-Command -Name 'Get-EntraReviewProxy' -ErrorAction SilentlyContinue
            Mock Get-Command { $script:reviewResolveProxy }
            Mock Import-Module { }
            Resolve-IdEntityEntraCommand -Command $GraphCommand -Backend @{ ModuleName = 'FakeEntraReviewResolve'; Type = 'Entra' }
        }
        $result | Should -Not -BeNullOrEmpty
        $result['Name'] | Should -BeExactly $_.EntraCommand
        $result['Command'].ModuleName | Should -Be 'FakeEntraReviewResolve'
        if ($_.GraphParameter -ne $_.EntraParameter) {
            $result['ParameterMap'][$_.GraphParameter] | Should -BeExactly $_.EntraParameter
        }
    }
}

Describe 'Resolve/Invoke across submodule-prefixed module names (EN-2/EN-4)' {
    BeforeAll {
        New-Module -Name 'Microsoft.Graph.ReviewFake' -ScriptBlock {
            $script:probeSplat = $null
            function Get-MgReviewProbe {
                [CmdletBinding()]
                param([int]$Top)
                $script:probeSplat = @{}
                foreach ($key in $PSBoundParameters.Keys) { $script:probeSplat[$key] = $PSBoundParameters[$key] }
                [pscustomobject]@{ Backend = 'GraphPrefix'; Top = $Top }
            }
            Export-ModuleMember -Function Get-MgReviewProbe
        } | Import-Module
        New-Module -Name 'Microsoft.Entra.ReviewFake' -ScriptBlock {
            $script:auditSplat = $null
            function Get-EntraAuditSignInLog {
                [CmdletBinding()]
                param([int]$Top, [switch]$All, [string]$Filter)
                $script:auditSplat = @{}
                foreach ($key in $PSBoundParameters.Keys) { $script:auditSplat[$key] = $PSBoundParameters[$key] }
                [pscustomobject]@{ Backend = 'EntraPrefix'; Top = $Top }
            }
            Export-ModuleMember -Function Get-EntraAuditSignInLog
        } | Import-Module
    }
    AfterAll {
        Remove-Module -Name 'Microsoft.Graph.ReviewFake', 'Microsoft.Entra.ReviewFake' -Force -ErrorAction SilentlyContinue
    }

    It 'resolves a Graph command from a Microsoft.Graph.* submodule' {
        $result = InModuleScope -ModuleName IdEntity {
            Resolve-IdEntityEntraCommand -Command 'Get-MgReviewProbe' -Backend @{ ModuleName = 'Microsoft.Graph'; Type = 'Graph' }
        }
        $result | Should -Not -BeNullOrEmpty
        $result['Name'] | Should -Be 'Get-MgReviewProbe'
        $result['Command'].ModuleName | Should -Be 'Microsoft.Graph.ReviewFake'
    }

    It 'resolves an Entra command from a Microsoft.Entra.* submodule via the map' {
        $result = InModuleScope -ModuleName IdEntity {
            Resolve-IdEntityEntraCommand -Command 'Get-MgAuditLogSignIn' -Backend @{ ModuleName = 'Microsoft.Entra'; Type = 'Entra' }
        }
        $result | Should -Not -BeNullOrEmpty
        $result['Name'] | Should -Be 'Get-EntraAuditSignInLog'
        $result['Command'].ModuleName | Should -Be 'Microsoft.Entra.ReviewFake'
    }

    It 'invokes a Graph command resolved from a Microsoft.Graph.* submodule end-to-end' {
        $result = InModuleScope -ModuleName IdEntity {
            $script:IdEntityEntraBackend = @{ ModuleName = 'Microsoft.Graph'; Type = 'Graph'; Connected = $true }
            Invoke-IdEntityEntraCommand -Command 'Get-MgReviewProbe' -Parameters @{ Top = 3 }
        }
        $result.Backend | Should -Be 'GraphPrefix'
        $result.Top | Should -Be 3
    }

    It 'invokes an Entra command resolved from a Microsoft.Entra.* submodule end-to-end' {
        $result = InModuleScope -ModuleName IdEntity {
            $script:IdEntityEntraBackend = @{ ModuleName = 'Microsoft.Entra'; Type = 'Entra'; Connected = $true }
            Invoke-IdEntityEntraCommand -Command 'Get-MgAuditLogSignIn' -Parameters @{ Top = 5 }
        }
        $result.Backend | Should -Be 'EntraPrefix'
        $result.Top | Should -Be 5
    }
}

Describe 'Invoke-IdEntityEntraCommand translation and unknown commands (EN-2/EN-3)' {
    BeforeAll {
        New-Module -Name FakeEntraTranslation -ScriptBlock {
            $script:groupMemberSplat = $null
            function New-EntraGroupMember {
                [CmdletBinding()]
                param([string]$GroupId, [string]$MemberId)
                $script:groupMemberSplat = @{}
                foreach ($key in $PSBoundParameters.Keys) { $script:groupMemberSplat[$key] = $PSBoundParameters[$key] }
            }
            Export-ModuleMember -Function New-EntraGroupMember
        } | Import-Module
    }
    AfterAll {
        Remove-Module -Name FakeEntraTranslation -Force -ErrorAction SilentlyContinue
    }
    BeforeEach {
        & (Get-Module FakeEntraTranslation) { $script:groupMemberSplat = $null }
        Set-TestRecordedBackend -Backend @{ ModuleName = 'FakeEntraTranslation'; Type = 'Entra'; Connected = $true }
    }

    It 'renames New-MgGroupMember to New-EntraGroupMember and DirectoryObjectId to MemberId' {
        InModuleScope -ModuleName IdEntity {
            $null = Invoke-IdEntityEntraCommand -Command 'New-MgGroupMember' -Parameters @{ GroupId = 'g1'; DirectoryObjectId = 'u1' }
        }
        $splat = & (Get-Module FakeEntraTranslation) { $script:groupMemberSplat }
        $splat | Should -Not -BeNullOrEmpty
        $splat['GroupId'] | Should -Be 'g1'
        $splat['MemberId'] | Should -Be 'u1'
        $splat.ContainsKey('DirectoryObjectId') | Should -BeFalse
    }

    It 'throws IdEntityEntraCommandNotFound for an unknown Entra command (no -Mg -> -Entra wildcard)' {
        {
            InModuleScope -ModuleName IdEntity {
                Invoke-IdEntityEntraCommand -Command 'Get-MgNoSuchThing' -Parameters @{}
            }
        } | Should -Throw -ErrorId 'IdEntityEntraCommandNotFound'
    }
}

Describe 'Invoke-IdEntityEntraCommand binds parameters by alias (EN-1/EN-2)' {
    BeforeAll {
        New-Module -Name FakeGraphAliasReview -ScriptBlock {
            $script:aliasSplat = $null
            # Deliberately NOT a name that exists in the real Microsoft.Graph
            # module: a fake called Get-MgUser loses to the installed SDK
            # cmdlet on CI runners that ship Microsoft.Graph preinstalled.
            function Get-MgReviewAliasUser {
                [CmdletBinding()]
                param(
                    [string]$UserId,
                    [Alias('SearchString')]
                    [string]$Search
                )
                $script:aliasSplat = @{}
                foreach ($key in $PSBoundParameters.Keys) { $script:aliasSplat[$key] = $PSBoundParameters[$key] }
                [pscustomobject]@{ Id = $UserId; Search = $Search }
            }
            Export-ModuleMember -Function Get-MgReviewAliasUser
        } | Import-Module
    }
    AfterAll {
        Remove-Module -Name FakeGraphAliasReview -Force -ErrorAction SilentlyContinue
    }
    BeforeEach {
        & (Get-Module FakeGraphAliasReview) { $script:aliasSplat = $null }
        Set-TestRecordedBackend -Backend @{ ModuleName = 'FakeGraphAliasReview'; Type = 'Graph'; Connected = $true }
    }

    It 'binds SearchString through the Search parameter alias instead of dropping it' {
        InModuleScope -ModuleName IdEntity {
            $null = Invoke-IdEntityEntraCommand -Command 'Get-MgReviewAliasUser' -Parameters @{ SearchString = 'jdoe' }
        }
        $splat = & (Get-Module FakeGraphAliasReview) { $script:aliasSplat }
        $splat | Should -Not -BeNullOrEmpty
        $splat['Search'] | Should -Be 'jdoe'
    }
}

Describe 'Invoke-IdEntityEntraCommand fails loud on dropped filter parameters (EN-2/EN-4)' {
    BeforeAll {
        New-Module -Name FakeGraphLimitedReview -ScriptBlock {
            $script:userSplat = $null
            # Unique name (not Get-MgUser) so an installed Microsoft.Graph
            # module on the runner can never shadow the fake.
            function Get-MgReviewLimitedUser {
                [CmdletBinding()]
                param([string]$UserId, [int]$Top)
                $script:userSplat = @{}
                foreach ($key in $PSBoundParameters.Keys) { $script:userSplat[$key] = $PSBoundParameters[$key] }
                [pscustomobject]@{ Id = $UserId }
            }
            Export-ModuleMember -Function Get-MgReviewLimitedUser
        } | Import-Module
        New-Module -Name FakeEntraLimitedReview -ScriptBlock {
            $script:auditSplat = $null
            function Get-EntraAuditSignInLog {
                [CmdletBinding()]
                param([int]$Top, [switch]$All)
                $script:auditSplat = @{}
                foreach ($key in $PSBoundParameters.Keys) { $script:auditSplat[$key] = $PSBoundParameters[$key] }
                [pscustomobject]@{ Backend = 'EntraLimited'; Top = $Top }
            }
            Export-ModuleMember -Function Get-EntraAuditSignInLog
        } | Import-Module
    }
    AfterAll {
        Remove-Module -Name FakeGraphLimitedReview, FakeEntraLimitedReview -Force -ErrorAction SilentlyContinue
    }

    It 'throws IdEntityEntraParameterUnsupported when the Graph command drops <Key>' -ForEach @(
        @{ Key = 'Filter' }
        @{ Key = 'Search' }
        @{ Key = 'SearchString' }
        @{ Key = 'ConsistencyLevel' }
    ) {
        Set-TestRecordedBackend -Backend @{ ModuleName = 'FakeGraphLimitedReview'; Type = 'Graph'; Connected = $true }
        {
            InModuleScope -ModuleName IdEntity -Parameters @{ Key = $_.Key } {
                param($Key)
                $parameters = @{}
                $parameters[$Key] = 'value'
                Invoke-IdEntityEntraCommand -Command 'Get-MgReviewLimitedUser' -Parameters $parameters
            }
        } | Should -Throw -ErrorId 'IdEntityEntraParameterUnsupported'
    }

    It 'throws IdEntityEntraParameterUnsupported when the Entra command drops Filter' {
        Set-TestRecordedBackend -Backend @{ ModuleName = 'FakeEntraLimitedReview'; Type = 'Entra'; Connected = $true }
        {
            InModuleScope -ModuleName IdEntity {
                Invoke-IdEntityEntraCommand -Command 'Get-MgAuditLogSignIn' -Parameters @{ Filter = 'createdDateTime ge 2026-01-01' }
            }
        } | Should -Throw -ErrorId 'IdEntityEntraParameterUnsupported'
    }

    It 'maps Get-MgAuditLogSignIn to Get-EntraAuditSignInLog (not a wildcard -EntraAuditLogSignIn name)' {
        Set-TestRecordedBackend -Backend @{ ModuleName = 'FakeEntraLimitedReview'; Type = 'Entra'; Connected = $true }
        $result = InModuleScope -ModuleName IdEntity {
            Invoke-IdEntityEntraCommand -Command 'Get-MgAuditLogSignIn' -Parameters @{ Top = 7 }
        }
        $result.Backend | Should -Be 'EntraLimited'
        $result.Top | Should -Be 7
    }

    It 'still warns and continues for a non-filter unknown parameter' {
        Set-TestRecordedBackend -Backend @{ ModuleName = 'FakeGraphLimitedReview'; Type = 'Graph'; Connected = $true }
        & (Get-Module FakeGraphLimitedReview) { $script:userSplat = $null }
        $outcome = InModuleScope -ModuleName IdEntity {
            $warnings = $null
            $null = Invoke-IdEntityEntraCommand -Command 'Get-MgReviewLimitedUser' -Parameters @{ UserId = 'jdoe'; BogusParameter = 'x' } -WarningVariable warnings -WarningAction SilentlyContinue
            [pscustomobject]@{ Warnings = @($warnings | ForEach-Object { "$_" }) }
        }
        @($outcome.Warnings).Count | Should -Be 1
        $outcome.Warnings[0] | Should -Match 'BogusParameter'
        $splat = & (Get-Module FakeGraphLimitedReview) { $script:userSplat }
        $splat['UserId'] | Should -Be 'jdoe'
        $splat.ContainsKey('BogusParameter') | Should -BeFalse
    }
}

Describe 'Remove-EntraGroupMember (EN-3)' {
    BeforeAll {
        New-Module -Name FakeEntraRemoveProxy -ScriptBlock {
            $script:removeProxySplat = $null
            function Invoke-EntraRemoveGroupMemberProxy {
                [CmdletBinding()]
                param([string]$GroupId, [string]$MemberId)
                $script:removeProxySplat = @{}
                foreach ($key in $PSBoundParameters.Keys) { $script:removeProxySplat[$key] = $PSBoundParameters[$key] }
            }
            Export-ModuleMember -Function Invoke-EntraRemoveGroupMemberProxy
        } | Import-Module
    }
    AfterAll {
        Remove-Module -Name FakeEntraRemoveProxy -Force -ErrorAction SilentlyContinue
    }

    It 'Graph backend: invokes Remove-MgGroupMemberDirectoryObjectByRef with GroupId and DirectoryObjectId' {
        InModuleScope -ModuleName IdEntity {
            $script:entraCalls = [System.Collections.Generic.List[object]]::new()
            Mock Invoke-IdEntityEntraCommand {
                $script:entraCalls.Add([pscustomobject]@{ Command = $Command; Parameters = $Parameters })
                [pscustomobject]@{ Id = 'result' }
            }
        }
        Remove-EntraGroupMember -Identity 'Lab Users' -Members 'a@x' -Confirm:$false
        $call = (InModuleScope -ModuleName IdEntity { $script:entraCalls })[0]
        $call.Command | Should -Be 'Remove-MgGroupMemberDirectoryObjectByRef'
        $call.Parameters['GroupId'] | Should -Be 'Lab Users'
        $call.Parameters['DirectoryObjectId'] | Should -Be 'a@x'
        $call.Parameters.ContainsKey('MemberId') | Should -BeFalse
    }

    It 'Entra backend: invokes Remove-EntraGroupMember with GroupId and MemberId (DirectoryObjectId renamed)' {
        & (Get-Module FakeEntraRemoveProxy) { $script:removeProxySplat = $null }
        InModuleScope -ModuleName IdEntity {
            $script:IdEntityEntraBackend = @{ ModuleName = 'FakeEntraRemoveProxy'; Type = 'Entra'; Connected = $true }
            $script:reviewRemoveProxy = Get-Command -Name 'Invoke-EntraRemoveGroupMemberProxy' -ErrorAction SilentlyContinue
            Mock Get-Command { $script:reviewRemoveProxy }
            Mock Import-Module { }
        }
        Remove-EntraGroupMember -Identity 'Lab Users' -Members 'a@x' -Confirm:$false
        $splat = & (Get-Module FakeEntraRemoveProxy) { $script:removeProxySplat }
        $splat | Should -Not -BeNullOrEmpty
        $splat['GroupId'] | Should -Be 'Lab Users'
        $splat['MemberId'] | Should -Be 'a@x'
        $splat.ContainsKey('DirectoryObjectId') | Should -BeFalse
    }
}
