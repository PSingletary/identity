#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
<#
    Unit tests for the Entra ID layer: backend detection (Microsoft.Graph
    primary / Microsoft.Entra alternative), the command-execution seam
    (explicit Entra name map, adaptive parameter filtering, error wrapping),
    the CRUD cmdlet orchestration, and the hybrid bridge. All domain-free:
    backend modules are faked with New-Module dynamic modules and Pester
    mocks - neither Microsoft.Graph nor Microsoft.Entra needs to be installed.

    The fakes declare the real SDK parameter surface (see the conformance
    Describe at the bottom, which compares them to the installed modules and
    skips with an explicit reason when the real modules are absent).
#>
BeforeAll {
    $moduleManifest = Join-Path -Path (Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent) -ChildPath 'src/IdEntity.psd1'
    Import-Module $moduleManifest -Force -ErrorAction Stop

    function New-TestSecureString {
        param([string]$Text)
        [pscredential]::new('u', (ConvertTo-SecureString $Text -AsPlainText -Force)).Password
    }

    # ---- fake backend modules ------------------------------------------------
    # NOTE: fake functions must NOT collide with IdEntity's own exported names
    # (a dynamic-module export shadows the module's export and poisons
    # resolution even after Remove-Module). The Entra translation test uses
    # Get-MgAuditLogSignIn -> Get-EntraAuditSignInLog, which IdEntity never
    # exports. Parameters mirror the real cmdlets (conformance-tested below).
    New-Module -Name FakeGraph {
        $script:seenSplat = $null
        $script:fakeBehavior = 'ok'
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
            $script:seenSplat = $PSBoundParameters
            if ($script:fakeBehavior -eq 'throw') { throw 'Graph said no' }
            [pscustomobject]@{ Id = $UserId; Backend = 'Graph' }
        }
        function Get-EntraAuditSignInLog {
            [CmdletBinding()]
            param([string]$SignInId, [int]$Top, [switch]$All, [string]$Filter)
            $script:seenSplat = $PSBoundParameters
            [pscustomobject]@{ Top = $Top; Backend = 'Entra' }
        }
        function Update-MgUser {
            [CmdletBinding()]
            param(
                [string]$UserId,
                [bool]$AccountEnabled,
                [string]$DisplayName,
                [string]$JobTitle,
                [string]$Department,
                [string]$City,
                [string]$State,
                [string]$PostalCode,
                [string]$MobilePhone,
                [string]$StreetAddress,
                [string]$GivenName,
                [string]$Surname,
                [System.Collections.IDictionary]$PasswordProfile,
                [string]$MailNickname,
                [string]$UserPrincipalName,
                [string]$CompanyName,
                [string]$OfficeLocation,
                [string]$Country,
                [string]$UsageLocation
            )
            [pscustomobject]@{ Id = $UserId; Backend = 'Graph' }
        }
        function New-MgUser {
            [CmdletBinding()]
            param(
                [bool]$AccountEnabled,
                [string]$DisplayName,
                [string]$UserPrincipalName,
                [string]$MailNickname,
                [System.Collections.IDictionary]$PasswordProfile,
                [string]$GivenName,
                [string]$Surname,
                [string]$CompanyName,
                [string]$OfficeLocation,
                [string]$UsageLocation
            )
            [pscustomobject]@{ Id = $UserPrincipalName; Backend = 'Graph' }
        }
        function Remove-MgUser {
            [CmdletBinding()]
            param([string]$UserId)
        }
        function Get-MgGroup {
            [CmdletBinding()]
            param(
                [string]$GroupId,
                [string]$Filter,
                [string]$Search,
                [int]$Top,
                [string]$ConsistencyLevel,
                [switch]$All,
                [string[]]$Property,
                [string[]]$ExpandProperty,
                [int]$PageSize,
                [string]$CountVariable
            )
            [pscustomobject]@{ Id = $GroupId; Backend = 'Graph' }
        }
        function New-MgGroup {
            [CmdletBinding()]
            param(
                [string]$DisplayName,
                [string]$MailNickname,
                [string[]]$GroupTypes,
                [string]$Description,
                [bool]$SecurityEnabled,
                [bool]$MailEnabled
            )
            [pscustomobject]@{ DisplayName = $DisplayName; Backend = 'Graph' }
        }
        function Remove-MgGroup {
            [CmdletBinding()]
            param([string]$GroupId)
        }
        function New-MgGroupMember {
            [CmdletBinding()]
            param([string]$GroupId, [string]$DirectoryObjectId)
        }
        function Remove-MgGroupMemberDirectoryObjectByRef {
            [CmdletBinding()]
            param([string]$GroupId, [string]$DirectoryObjectId)
        }
        function Get-MgAuditLogSignIn {
            [CmdletBinding()]
            param([string]$Filter, [int]$Top, [switch]$All, [string]$SignInId)
            [pscustomobject]@{ Top = $Top; Backend = 'Graph' }
        }
        function Get-MgServicePrincipal {
            [CmdletBinding()]
            param(
                [string]$ServicePrincipalId,
                [string]$Filter,
                [string]$Search,
                [int]$Top,
                [string]$ConsistencyLevel,
                [switch]$All,
                [string[]]$Property,
                [int]$PageSize,
                [string]$CountVariable
            )
            [pscustomobject]@{ Id = $ServicePrincipalId; Backend = 'Graph' }
        }
        Export-ModuleMember -Function Get-MgUser, Get-EntraAuditSignInLog, Update-MgUser, New-MgUser, Remove-MgUser, Get-MgGroup, New-MgGroup, Remove-MgGroup, New-MgGroupMember, Remove-MgGroupMemberDirectoryObjectByRef, Get-MgAuditLogSignIn, Get-MgServicePrincipal
    } | Import-Module

    New-Module -Name FakeGraphConnect {
        $script:connectSplat = $null
        function Connect-MgGraph {
            [CmdletBinding()]
            param(
                [Alias('UseDeviceAuthentication')]
                [switch]$UseDeviceCode,
                [string[]]$Scopes,
                [string]$TenantId,
                [string]$ClientId,
                [string]$CertificateThumbprint,
                [pscredential]$ClientSecretCredential,
                [string]$Environment
            )
            # NOTE: deliberately NO -NoWelcome parameter (EN-1: auth-flow
            # parameters that cannot bind must fail loud, not be skipped).
            $script:connectSplat = $PSBoundParameters
        }
        function Connect-Entra {
            [CmdletBinding()]
            param(
                [Alias('UseDeviceAuthentication')]
                [switch]$UseDeviceCode,
                [string[]]$Scopes,
                [string]$TenantId,
                [string]$ClientId,
                [string]$CertificateThumbprint,
                [string]$CertificateSubjectName,
                [pscredential]$ClientSecretCredential,
                [string]$Environment
            )
            $script:connectSplat = $PSBoundParameters
        }
        Export-ModuleMember -Function Connect-MgGraph, Connect-Entra
    } | Import-Module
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
            $script:reviewInstalled = @('Microsoft.Graph')
            Mock Get-Module {
                if (-not $ListAvailable) { return $null }
                $pattern = if ($Name) { $Name } else { '*' }
                @($script:reviewInstalled | Where-Object { $_ -like $pattern } | ForEach-Object { [pscustomobject]@{ Name = $_; Version = [version]'2.42.0' } })
            }
            Get-IdEntityEntraBackend
        }
        $backend.ModuleName | Should -Be 'Microsoft.Graph'
        $backend.Type | Should -Be 'Graph'
    }

    It 'falls back to Microsoft.Entra when Graph is absent' {
        $backend = InModuleScope -ModuleName IdEntity {
            $script:reviewInstalled = @('Microsoft.Entra')
            Mock Get-Module {
                if (-not $ListAvailable) { return $null }
                $pattern = if ($Name) { $Name } else { '*' }
                @($script:reviewInstalled | Where-Object { $_ -like $pattern } | ForEach-Object { [pscustomobject]@{ Name = $_; Version = [version]'1.3.0' } })
            }
            Get-IdEntityEntraBackend
        }
        $backend.ModuleName | Should -Be 'Microsoft.Entra'
        $backend.Type | Should -Be 'Entra'
    }

    It 'treats a submodule-only install (Microsoft.Graph.Authentication) as available' {
        $backend = InModuleScope -ModuleName IdEntity {
            $script:reviewInstalled = @('Microsoft.Graph.Authentication', 'Microsoft.Graph.Users')
            Mock Get-Module {
                if (-not $ListAvailable) { return $null }
                $pattern = if ($Name) { $Name } else { '*' }
                @($script:reviewInstalled | Where-Object { $_ -like $pattern } | ForEach-Object { [pscustomobject]@{ Name = $_; Version = [version]'2.42.0' } })
            }
            Get-IdEntityEntraBackend
        }
        $backend.ModuleName | Should -Be 'Microsoft.Graph'
        $backend.Type | Should -Be 'Graph'
    }

    It 'honors -UseEntraModule when Microsoft.Entra is installed' {
        $backend = InModuleScope -ModuleName IdEntity {
            $script:reviewInstalled = @('Microsoft.Entra')
            Mock Get-Module {
                if (-not $ListAvailable) { return $null }
                $pattern = if ($Name) { $Name } else { '*' }
                @($script:reviewInstalled | Where-Object { $_ -like $pattern } | ForEach-Object { [pscustomobject]@{ Name = $_; Version = [version]'1.3.0' } })
            }
            Get-IdEntityEntraBackend -UseEntraModule
        }
        $backend.ModuleName | Should -Be 'Microsoft.Entra'
    }

    It 'refuses -UseEntraModule when Microsoft.Entra is not installed' {
        { InModuleScope -ModuleName IdEntity {
            $script:reviewInstalled = @('Microsoft.Graph')
            Mock Get-Module {
                if (-not $ListAvailable) { return $null }
                $pattern = if ($Name) { $Name } else { '*' }
                @($script:reviewInstalled | Where-Object { $_ -like $pattern } | ForEach-Object { [pscustomobject]@{ Name = $_; Version = [version]'2.42.0' } })
            }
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

    It 'imports the meta module with -Import when it is available' {
        $imported = InModuleScope -ModuleName IdEntity {
            $script:IdEntityEntraBackend = @{ ModuleName = 'Microsoft.Graph'; ModulePrefix = 'Microsoft.Graph'; Type = 'Graph'; Connected = $true }
            $script:reviewInstalled = @('Microsoft.Graph')
            Mock Get-Module {
                if (-not $ListAvailable) { return $null }
                $pattern = if ($Name) { $Name } else { '*' }
                @($script:reviewInstalled | Where-Object { $_ -like $pattern } | ForEach-Object { [pscustomobject]@{ Name = $_; Version = [version]'2.42.0' } })
            }
            Mock Import-Module { $script:importedName = $Name }
            $null = Get-IdEntityEntraBackend -Import
            $script:importedName
        }
        $imported | Should -Be 'Microsoft.Graph'
    }

    It 'imports the Authentication submodule with -Import when only submodules are installed' {
        $imported = InModuleScope -ModuleName IdEntity {
            $script:IdEntityEntraBackend = @{ ModuleName = 'Microsoft.Graph'; ModulePrefix = 'Microsoft.Graph'; Type = 'Graph'; Connected = $true }
            $script:reviewInstalled = @('Microsoft.Graph.Authentication', 'Microsoft.Graph.Users')
            Mock Get-Module {
                if (-not $ListAvailable) { return $null }
                $pattern = if ($Name) { $Name } else { '*' }
                @($script:reviewInstalled | Where-Object { $_ -like $pattern } | ForEach-Object { [pscustomobject]@{ Name = $_; Version = [version]'2.42.0' } })
            }
            Mock Import-Module { $script:importedName = $Name }
            $null = Get-IdEntityEntraBackend -Import
            $script:importedName
        }
        $imported | Should -Be 'Microsoft.Graph.Authentication'
    }
}

Describe 'Invoke-IdEntityEntraCommand' {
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
    BeforeEach {
        InModuleScope -ModuleName IdEntity {
            $script:IdEntityEntraBackend = $null
            Mock Get-IdEntityEntraBackend { @{ ModuleName = 'FakeGraphConnect'; Type = 'Graph'; Connected = $false } }
        }
        & (Get-Module FakeGraphConnect) { $script:connectSplat = $null }
    }

    It 'connects with delegated scopes and the device-code switch mapped' {
        Connect-IdEntityEntra -Scopes 'User.Read.All' -UseDeviceCode
        $splat = & (Get-Module FakeGraphConnect) { $script:connectSplat }
        $splat['Scopes'] | Should -Be @('User.Read.All')
        $splat['UseDeviceCode'] | Should -BeTrue
        $splat.Keys | Should -Not -Contain 'UseDeviceAuthentication'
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

    It 'fails loud when an auth-flow parameter (-NoWelcome) is not accepted by the SDK' {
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
        $splat = & (Get-Module FakeGraphConnect) { $script:connectSplat }
        $splat | Should -BeNullOrEmpty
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

    It 'Remove-EntraGroupMember maps to Remove-MgGroupMemberDirectoryObjectByRef' {
        Remove-EntraGroupMember -Identity 'Lab Users' -Members 'a@x' -Confirm:$false
        $call = (InModuleScope -ModuleName IdEntity { $script:entraCalls })[0]
        $call.Command | Should -Be 'Remove-MgGroupMemberDirectoryObjectByRef'
        $call.Parameters['GroupId'] | Should -Be 'Lab Users'
        $call.Parameters['DirectoryObjectId'] | Should -Be 'a@x'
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

Describe 'Fake module conformance with the real SDK' {
    BeforeAll {
        $script:conformanceModules = [System.Collections.Generic.List[string]]::new()
        foreach ($moduleName in @(
                'Microsoft.Graph.Users',
                'Microsoft.Graph.Authentication',
                'Microsoft.Graph.Groups',
                'Microsoft.Graph.Reports',
                'Microsoft.Graph.Applications',
                'Microsoft.Entra.Reports',
                'Microsoft.Entra.Authentication')) {
            if (Get-Module -ListAvailable -Name $moduleName) {
                $null = Import-Module -Name $moduleName -Force -ErrorAction SilentlyContinue
                $script:conformanceModules.Add($moduleName)
            }
        }
    }
    AfterAll {
        foreach ($moduleName in $script:conformanceModules) {
            Remove-Module -Name $moduleName -Force -ErrorAction SilentlyContinue
        }
    }

    It '<FakeModule>.<FakeFunction> declares only parameters the real <RealCommand> has, and covers the ones IdEntity passes' -ForEach @(
        @{ FakeModule = 'FakeGraph'; FakeFunction = 'Get-MgUser'; RealCommand = 'Get-MgUser'; RealModule = 'Microsoft.Graph.Users'; Prefix = 'Microsoft.Graph'; Required = @('UserId', 'Filter', 'Search', 'Top', 'ConsistencyLevel', 'All', 'Property') }
        @{ FakeModule = 'FakeGraph'; FakeFunction = 'Get-EntraAuditSignInLog'; RealCommand = 'Get-EntraAuditSignInLog'; RealModule = 'Microsoft.Entra.Reports'; Prefix = 'Microsoft.Entra'; Required = @('Top', 'All', 'Filter') }
        @{ FakeModule = 'FakeGraph'; FakeFunction = 'Update-MgUser'; RealCommand = 'Update-MgUser'; RealModule = 'Microsoft.Graph.Users'; Prefix = 'Microsoft.Graph'; Required = @('UserId', 'AccountEnabled', 'DisplayName', 'JobTitle', 'Department', 'City', 'State', 'PostalCode', 'MobilePhone', 'StreetAddress', 'GivenName', 'Surname', 'PasswordProfile') }
        @{ FakeModule = 'FakeGraph'; FakeFunction = 'New-MgUser'; RealCommand = 'New-MgUser'; RealModule = 'Microsoft.Graph.Users'; Prefix = 'Microsoft.Graph'; Required = @('AccountEnabled', 'DisplayName', 'UserPrincipalName', 'MailNickname', 'PasswordProfile') }
        @{ FakeModule = 'FakeGraph'; FakeFunction = 'Remove-MgUser'; RealCommand = 'Remove-MgUser'; RealModule = 'Microsoft.Graph.Users'; Prefix = 'Microsoft.Graph'; Required = @('UserId') }
        @{ FakeModule = 'FakeGraph'; FakeFunction = 'Get-MgGroup'; RealCommand = 'Get-MgGroup'; RealModule = 'Microsoft.Graph.Groups'; Prefix = 'Microsoft.Graph'; Required = @('GroupId', 'Filter', 'Search', 'Top', 'All', 'ConsistencyLevel', 'Property') }
        @{ FakeModule = 'FakeGraph'; FakeFunction = 'New-MgGroup'; RealCommand = 'New-MgGroup'; RealModule = 'Microsoft.Graph.Groups'; Prefix = 'Microsoft.Graph'; Required = @('DisplayName', 'MailNickname', 'GroupTypes') }
        @{ FakeModule = 'FakeGraph'; FakeFunction = 'Remove-MgGroup'; RealCommand = 'Remove-MgGroup'; RealModule = 'Microsoft.Graph.Groups'; Prefix = 'Microsoft.Graph'; Required = @('GroupId') }
        @{ FakeModule = 'FakeGraph'; FakeFunction = 'New-MgGroupMember'; RealCommand = 'New-MgGroupMember'; RealModule = 'Microsoft.Graph.Groups'; Prefix = 'Microsoft.Graph'; Required = @('GroupId', 'DirectoryObjectId') }
        @{ FakeModule = 'FakeGraph'; FakeFunction = 'Remove-MgGroupMemberDirectoryObjectByRef'; RealCommand = 'Remove-MgGroupMemberDirectoryObjectByRef'; RealModule = 'Microsoft.Graph.Groups'; Prefix = 'Microsoft.Graph'; Required = @('GroupId', 'DirectoryObjectId') }
        @{ FakeModule = 'FakeGraph'; FakeFunction = 'Get-MgAuditLogSignIn'; RealCommand = 'Get-MgAuditLogSignIn'; RealModule = 'Microsoft.Graph.Reports'; Prefix = 'Microsoft.Graph'; Required = @('Filter', 'Top', 'All', 'SignInId') }
        @{ FakeModule = 'FakeGraph'; FakeFunction = 'Get-MgServicePrincipal'; RealCommand = 'Get-MgServicePrincipal'; RealModule = 'Microsoft.Graph.Applications'; Prefix = 'Microsoft.Graph'; Required = @('ServicePrincipalId', 'Filter', 'Search', 'Top', 'All', 'ConsistencyLevel', 'Property') }
        @{ FakeModule = 'FakeGraphConnect'; FakeFunction = 'Connect-MgGraph'; RealCommand = 'Connect-MgGraph'; RealModule = 'Microsoft.Graph.Authentication'; Prefix = 'Microsoft.Graph'; Required = @('UseDeviceCode', 'Scopes', 'TenantId', 'ClientId', 'CertificateThumbprint', 'ClientSecretCredential', 'Environment') }
        @{ FakeModule = 'FakeGraphConnect'; FakeFunction = 'Connect-Entra'; RealCommand = 'Connect-Entra'; RealModule = 'Microsoft.Entra.Authentication'; Prefix = 'Microsoft.Entra'; Required = @('UseDeviceCode', 'Scopes', 'TenantId', 'ClientId', 'CertificateThumbprint', 'ClientSecretCredential', 'Environment') }
    ) {
        $case = $_
        if (-not (Get-Module -ListAvailable -Name $case.RealModule)) {
            Set-ItResult -Skipped -Because "$($case.RealModule) is not installed, so real-SDK conformance cannot be checked."
            return
        }
        $prefix = $case.Prefix
        $realName = $case.RealCommand
        $real = @(Get-Command -Module ($prefix + '.*') -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -eq $realName } | Select-Object -First 1)
        if (@($real).Count -eq 0 -or -not $real[0]) {
            Set-ItResult -Skipped -Because "$realName is not available in a $prefix* module."
            return
        }
        $realCommand = $real[0]
        $fakeModule = Get-Module -Name $case.FakeModule
        $fakeCommand = $fakeModule.ExportedCommands[$case.FakeFunction]
        $fakeCommand | Should -Not -BeNullOrEmpty
        $common = @([System.Management.Automation.PSCmdlet]::CommonParameters + [System.Management.Automation.PSCmdlet]::OptionalCommonParameters)
        $fakeParameterNames = @($fakeCommand.Parameters.Keys | Where-Object { $_ -notin $common })
        $realParameterNames = @()
        if ($realCommand.Parameters -is [System.Collections.IDictionary]) {
            $realParameterNames = @($realCommand.Parameters.Keys)
        }
        if ($realParameterNames.Count -eq 0) {
            # Connect-Entra exposes no parameter metadata in a fresh process;
            # validate the fake's declared names against the definition text.
            $definition = [string]$realCommand.Definition
            foreach ($name in $fakeParameterNames) {
                [bool]($definition -match ('\$' + [regex]::Escape($name) + '\b')) | Should -BeTrue -Because "$($case.FakeModule).$($case.FakeFunction) declares -$name and $realName.Definition must contain it"
            }
        }
        else {
            $accepted = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
            foreach ($key in $realParameterNames) { [void]$accepted.Add([string]$key) }
            foreach ($metadata in @($realCommand.Parameters.Values)) {
                foreach ($alias in @($metadata.Aliases)) { [void]$accepted.Add([string]$alias) }
            }
            foreach ($name in $fakeParameterNames) {
                $accepted.Contains([string]$name) | Should -BeTrue -Because "$($case.FakeModule).$($case.FakeFunction) declares -$name which must exist (by name or alias) on the real $realName"
            }
        }
        foreach ($name in @($case.Required)) {
            $present = @($fakeParameterNames | Where-Object { $_ -ieq $name }).Count -gt 0
            $present | Should -BeTrue -Because "$($case.FakeModule).$($case.FakeFunction) must declare -$name (a parameter the code under test passes)"
        }
    }
}
