#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
<#
    Regression tests for the filter and result-limit review findings:

      GEN-1  typed read cmdlets send an objectCategory term so computers can
             never leak into Get-AdUser results
      GEN-2  strict comparison operators: -gt/-lt exclude the boundary value
             (inclusive bound AND inequality exclusion); -ge/-le unchanged
      GEN-3  -ResultSetSize truncates locally with one warning instead of
             setting SearchRequest.SizeLimit (which AD answers with
             sizeLimitExceeded)

    Domain-free: the LDAP search/request layer is mocked inside module scope.
#>
BeforeAll {
    $moduleManifest = Join-Path -Path (Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent) -ChildPath 'src/IdEntity.psd1'
    Import-Module $moduleManifest -Force -ErrorAction Stop
    . (Join-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -ChildPath 'Fakes/TestHelpers.ps1')
}
AfterAll {
    Remove-Module -Name IdEntity -Force -ErrorAction SilentlyContinue
}

Describe 'GEN-1 typed class filters on the read cmdlets' {
    BeforeEach {
        InModuleScope -ModuleName IdEntity -Parameters @{ Session = (New-TestAdSessionRecord) } {
            param($Session)
            $script:IdEntityAdSessions.Clear()
            $script:IdEntityDefaultAdSessionKey = $null
            $script:reviewSession = $Session
            $script:reviewFilters = [System.Collections.Generic.List[string]]::new()
            Mock Get-IdEntityActiveSession { $script:reviewSession }
            Mock Get-IdEntityDefaultNamingContext { 'DC=corp,DC=example,DC=com' }
            Mock Invoke-IdEntityLdapSearch {
                [void]$script:reviewFilters.Add([string]$Filter)
                return @()
            }
        }
    }

    It 'Get-AdUser -Filter ANDs objectClass=user with objectCategory=person' {
        $null = Get-AdUser -Filter "Name -eq 'John'"
        $filter = InModuleScope -ModuleName IdEntity { [string]$script:reviewFilters[-1] }
        $filter | Should -Match '\(objectCategory=person\)'
        $filter | Should -Match '\(objectClass=user\)'
        $filter | Should -Match '\(name=John\)'
    }

    It 'Get-AdGroup -Filter includes objectCategory=group' {
        $null = Get-AdGroup -Filter "Name -eq 'Lab'"
        $filter = InModuleScope -ModuleName IdEntity { [string]$script:reviewFilters[-1] }
        $filter | Should -Match '\(objectCategory=group\)'
        $filter | Should -Match '\(objectClass=group\)'
        $filter | Should -Match '\(name=Lab\)'
    }

    It 'Get-AdComputer -Filter includes objectCategory=computer' {
        $null = Get-AdComputer -Filter "Name -eq 'PC1'"
        $filter = InModuleScope -ModuleName IdEntity { [string]$script:reviewFilters[-1] }
        $filter | Should -Match '\(objectCategory=computer\)'
        $filter | Should -Match '\(objectClass=computer\)'
    }

    It 'Get-AdOrganizationalUnit -Filter includes objectCategory=organizationalUnit' {
        $null = Get-AdOrganizationalUnit -Filter "Name -like 'Lab*'"
        $filter = InModuleScope -ModuleName IdEntity { [string]$script:reviewFilters[-1] }
        $filter | Should -Match '\(objectCategory=organizationalUnit\)'
        $filter | Should -Match '\(objectClass=organizationalUnit\)'
    }

    It 'Get-AdUser -LdapFilter keeps objectClass=user and objectCategory=person ANDed' {
        $null = Get-AdUser -LdapFilter '(displayName=John*)'
        $filter = InModuleScope -ModuleName IdEntity { [string]$script:reviewFilters[-1] }
        $filter | Should -Match '^\(&'
        $filter | Should -Match '\(objectClass=user\)'
        $filter | Should -Match '\(objectCategory=person\)'
        $filter | Should -Match '\(displayName=John\*\)'
    }

    It 'Get-AdObject stays a generic search with no class or objectCategory restriction' {
        $null = Get-AdObject -Filter "Name -eq 'printer1'"
        $filter = InModuleScope -ModuleName IdEntity { [string]$script:reviewFilters[-1] }
        $filter | Should -Match '\(name=printer1\)'
        $filter | Should -Not -Match 'objectCategory'
        $filter | Should -Not -Match 'objectClass='
    }
}

Describe 'GEN-2 strict comparison operators' {
    It '<Filter> => <Expected>' -ForEach @(
        @{ Filter = "Name -gt 'B'";                       Expected = '(&(name>=B)(!(name=B)))' }
        @{ Filter = "Name -ge 'B'";                       Expected = '(name>=B)' }
        @{ Filter = "Name -lt 'B'";                       Expected = '(&(name<=B)(!(name=B)))' }
        @{ Filter = "Name -le 'B'";                       Expected = '(name<=B)' }
        @{ Filter = "Name -gt 'a*b'";                     Expected = '(&(name>=a\2ab)(!(name=a\2ab)))' }
        @{ Filter = 'pwdLastSet -gt 131000000000000000';  Expected = '(&(pwdLastSet>=131000000000000000)(!(pwdLastSet=131000000000000000)))' }
        @{ Filter = 'pwdLastSet -ge 131000000000000000';  Expected = '(pwdLastSet>=131000000000000000)' }
        @{ Filter = "LastLogonDate -gt '2026-01-01'";     Expected = '(&(lastLogonTimestamp>=134116992000000000)(!(lastLogonTimestamp=134116992000000000)))' }
        @{ Filter = "LastLogonDate -lt '2026-01-01'";     Expected = '(&(lastLogonTimestamp<=134116992000000000)(!(lastLogonTimestamp=134116992000000000)))' }
        @{ Filter = "LastLogonDate -ge '2026-01-01'";     Expected = '(lastLogonTimestamp>=134116992000000000)' }
        @{ Filter = "LastLogonDate -le '2026-01-01'";     Expected = '(lastLogonTimestamp<=134116992000000000)' }
        @{ Filter = 'AccountExpirationDate -lt 9223372036854775807'; Expected = '(&(accountExpires<=9223372036854775807)(!(accountExpires=9223372036854775807)))' }
    ) {
        $result = InModuleScope -ModuleName IdEntity -Parameters @{ Filter = $_.Filter } {
            param($Filter)
            ConvertTo-IdEntityLdapFilter -Filter $Filter
        }
        $result | Should -BeExactly $_.Expected
    }

    It 'keeps userAccountControl flag comparisons limited to -eq/-ne' {
        { InModuleScope -ModuleName IdEntity { ConvertTo-IdEntityLdapFilter -Filter 'Enabled -gt $true' } } | Should -Throw
        { InModuleScope -ModuleName IdEntity { ConvertTo-IdEntityLdapFilter -Filter 'Enabled -lt $true' } } | Should -Throw
    }

    It 'nests a strict comparison inside a compound -and expression' {
        $result = InModuleScope -ModuleName IdEntity {
            ConvertTo-IdEntityLdapFilter -Filter "Name -gt 'B' -and Enabled -eq `$true"
        }
        $result | Should -BeExactly '(&(&(name>=B)(!(name=B)))(!(userAccountControl:1.2.840.113556.1.4.803:=2)))'
    }
}

Describe 'GEN-3 ResultSetSize truncates locally with a warning' {
    It 'returns exactly N entries, warns once, never fetches another page and never sets SizeLimit (N < entries)' {
        $result = InModuleScope -ModuleName IdEntity -Parameters @{ Entries = @('e1', 'e2', 'e3', 'e4', 'e5') } {
            param($Entries)
            $script:reviewEntries = $Entries
            $script:reviewRequests = [System.Collections.Generic.List[object]]::new()
            Mock Invoke-IdEntityLdapRequest {
                [void]$script:reviewRequests.Add($Request)
                [pscustomobject]@{ Entries = $script:reviewEntries; Controls = @([pscustomobject]@{ Cookie = [byte[]](1, 2) }) }
            }
            $warnings = $null
            $session = [pscustomobject]@{ Server = 'dc01'; Options = [IdEntityAdSessionOption]::new(); Connection = $null }
            $entries = @(Invoke-IdEntityLdapSearch -Session $session -Base 'DC=x' -Filter '(objectClass=*)' -Scope 'Subtree' -Attributes $null -PageSize 1000 -SizeLimit 3 -WarningVariable warnings -WarningAction SilentlyContinue)
            [pscustomobject]@{
                Entries     = $entries
                Warnings    = @($warnings | ForEach-Object { "$_" })
                RequestCount = $script:reviewRequests.Count
                SizeLimits  = @($script:reviewRequests | ForEach-Object { $_.SizeLimit })
            }
        }
        @($result.Entries).Count | Should -Be 3
        @($result.Entries) | Should -Be @('e1', 'e2', 'e3')
        @($result.Warnings).Count | Should -Be 1
        $result.Warnings[0] | Should -Match '3'
        $result.Warnings[0] | Should -Match '(?i)truncat'
        $result.RequestCount | Should -Be 1
        @($result.SizeLimits) | Should -Be @(0)
    }

    It 'warns when the limit cuts the current page even with no paging cookie' {
        $result = InModuleScope -ModuleName IdEntity -Parameters @{ Entries = @('e1', 'e2', 'e3', 'e4', 'e5') } {
            param($Entries)
            $script:reviewEntries = $Entries
            $script:reviewRequests = [System.Collections.Generic.List[object]]::new()
            Mock Invoke-IdEntityLdapRequest {
                [void]$script:reviewRequests.Add($Request)
                [pscustomobject]@{ Entries = $script:reviewEntries; Controls = @() }
            }
            $warnings = $null
            $session = [pscustomobject]@{ Server = 'dc01'; Options = [IdEntityAdSessionOption]::new(); Connection = $null }
            $entries = @(Invoke-IdEntityLdapSearch -Session $session -Base 'DC=x' -Filter '(objectClass=*)' -Scope 'Subtree' -Attributes $null -PageSize 1000 -SizeLimit 2 -WarningVariable warnings -WarningAction SilentlyContinue)
            [pscustomobject]@{ Entries = $entries; Warnings = @($warnings | ForEach-Object { "$_" }) }
        }
        @($result.Entries).Count | Should -Be 2
        @($result.Warnings).Count | Should -Be 1
    }

    It 'returns all entries with no warning when the result set is exactly the limit' {
        $result = InModuleScope -ModuleName IdEntity -Parameters @{ Entries = @('e1', 'e2', 'e3') } {
            param($Entries)
            $script:reviewEntries = $Entries
            Mock Invoke-IdEntityLdapRequest {
                [pscustomobject]@{ Entries = $script:reviewEntries; Controls = @([pscustomobject]@{ Cookie = [byte[]]@() }) }
            }
            $warnings = $null
            $session = [pscustomobject]@{ Server = 'dc01'; Options = [IdEntityAdSessionOption]::new(); Connection = $null }
            $entries = @(Invoke-IdEntityLdapSearch -Session $session -Base 'DC=x' -Filter '(objectClass=*)' -Scope 'Subtree' -Attributes $null -PageSize 1000 -SizeLimit 3 -WarningVariable warnings -WarningAction SilentlyContinue)
            [pscustomobject]@{ Entries = $entries; Warnings = @($warnings | ForEach-Object { "$_" }) }
        }
        @($result.Entries).Count | Should -Be 3
        @($result.Warnings).Count | Should -Be 0
    }

    It 'returns every entry with no warning when SizeLimit is 0 (unlimited)' {
        $result = InModuleScope -ModuleName IdEntity -Parameters @{ Entries = @('e1', 'e2', 'e3', 'e4') } {
            param($Entries)
            $script:reviewEntries = $Entries
            Mock Invoke-IdEntityLdapRequest {
                [pscustomobject]@{ Entries = $script:reviewEntries; Controls = @([pscustomobject]@{ Cookie = [byte[]]@() }) }
            }
            $warnings = $null
            $session = [pscustomobject]@{ Server = 'dc01'; Options = [IdEntityAdSessionOption]::new(); Connection = $null }
            $entries = @(Invoke-IdEntityLdapSearch -Session $session -Base 'DC=x' -Filter '(objectClass=*)' -Scope 'Subtree' -Attributes $null -PageSize 1000 -SizeLimit 0 -WarningVariable warnings -WarningAction SilentlyContinue)
            [pscustomobject]@{ Entries = $entries; Warnings = @($warnings | ForEach-Object { "$_" }) }
        }
        @($result.Entries).Count | Should -Be 4
        @($result.Warnings).Count | Should -Be 0
    }
}
