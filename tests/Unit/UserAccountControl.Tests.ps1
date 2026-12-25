#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
<#
    Unit tests for Get-AdUserAccountControlFlags (userAccountControl decoding).
    Domain-free; no network access.
#>
BeforeAll {
    $moduleManifest = Join-Path -Path (Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent) -ChildPath 'src/IdEntity.psd1'
    Import-Module $moduleManifest -Force -ErrorAction Stop
}
AfterAll {
    Remove-Module -Name IdEntity -Force -ErrorAction SilentlyContinue
}

Describe 'Get-AdUserAccountControlFlags' {
    It 'returns an IdEntityUserAccountControl enum value' {
        $result = InModuleScope -ModuleName IdEntity { Get-AdUserAccountControlFlags -UserAccountControl 512 }
        $result.GetType().Name | Should -Be 'IdEntityUserAccountControl'
    }

    It 'decodes 512 as NormalAccount' {
        $result = InModuleScope -ModuleName IdEntity {
            Get-AdUserAccountControlFlags -UserAccountControl 512 | ForEach-Object { $_.ToString() }
        }
        $result | Should -Be 'NormalAccount'
    }

    It 'decodes 514 as disabled normal account (bit 2 + 512)' {
        $result = InModuleScope -ModuleName IdEntity {
            $flags = Get-AdUserAccountControlFlags -UserAccountControl 514
            @(
                $flags.HasFlag([IdEntityUserAccountControl]::AccountDisable),
                $flags.HasFlag([IdEntityUserAccountControl]::NormalAccount)
            )
        }
        $result[0] | Should -BeTrue
        $result[1] | Should -BeTrue
    }

    It 'decodes 66048 (512 + 65536) as a normal account with a non-expiring password' {
        $result = InModuleScope -ModuleName IdEntity {
            $flags = Get-AdUserAccountControlFlags -UserAccountControl 66048
            @(
                $flags.HasFlag([IdEntityUserAccountControl]::NormalAccount),
                $flags.HasFlag([IdEntityUserAccountControl]::DontExpirePassword)
            )
        }
        $result[0] | Should -BeTrue
        $result[1] | Should -BeTrue
    }

    It 'decodes a typical computer account 4098 (0x1002 = WorkstationTrustAccount + AccountDisable)' {
        $result = InModuleScope -ModuleName IdEntity {
            $flags = Get-AdUserAccountControlFlags -UserAccountControl 4098
            @(
                $flags.HasFlag([IdEntityUserAccountControl]::WorkstationTrustAccount),
                $flags.HasFlag([IdEntityUserAccountControl]::AccountDisable)
            )
        }
        $result[0] | Should -BeTrue
        $result[1] | Should -BeTrue
    }

    It 'decodes 0 without throwing' {
        $result = InModuleScope -ModuleName IdEntity { Get-AdUserAccountControlFlags -UserAccountControl 0 }
        ([int]$result) | Should -Be 0
    }

    It 'tolerates undefined future bits instead of throwing' {
        $result = InModuleScope -ModuleName IdEntity { Get-AdUserAccountControlFlags -UserAccountControl 1073741824 }
        ([int]$result) | Should -Be 1073741824
    }

    It 'rejects out-of-range values at parameter binding' {
        { InModuleScope -ModuleName IdEntity { Get-AdUserAccountControlFlags -UserAccountControl -1 } } | Should -Throw
    }
}
