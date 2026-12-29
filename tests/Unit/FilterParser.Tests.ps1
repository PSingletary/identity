#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
<#
    Unit tests for the RSAT-style -Filter parser (ConvertTo-IdEntityLdapFilter)
    and the RFC 4515 escaping helper. Domain-free.
#>
BeforeAll {
    $moduleManifest = Join-Path -Path (Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent) -ChildPath 'src/IdEntity.psd1'
    Import-Module $moduleManifest -Force -ErrorAction Stop
}
AfterAll {
    Remove-Module -Name IdEntity -Force -ErrorAction SilentlyContinue
}

Describe 'ConvertTo-IdEntityLdapFilter' {
    Context 'simple comparisons' {
        It '<Filter> => <Expected>' -ForEach @(
            @{ Filter = "Name -eq 'John'";                            Expected = '(name=John)' }
            @{ Filter = "Surname -eq 'Doe'";                          Expected = '(sn=Doe)' }
            @{ Filter = "SamAccountName -like 'j*'";                  Expected = '(sAMAccountName=j*)' }
            @{ Filter = "SamAccountName -notlike 'svc*'";             Expected = '(!(sAMAccountName=svc*))' }
            @{ Filter = "UserPrincipalName -eq 'jdoe@corp.example.com'"; Expected = '(userPrincipalName=jdoe@corp.example.com)' }
            @{ Filter = 'pwdLastSet -ge 131000000000000000';          Expected = '(pwdLastSet>=131000000000000000)' }
        ) {
            $result = InModuleScope -ModuleName IdEntity -Parameters @{ Filter = $_.Filter } {
                param($Filter)
                ConvertTo-IdEntityLdapFilter -Filter $Filter
            }
            $result | Should -BeExactly $_.Expected
        }
    }

    Context 'userAccountControl flag properties' {
        It '<Filter> => <Expected>' -ForEach @(
            @{ Filter = 'Enabled -eq $true';             Expected = '(!(userAccountControl:1.2.840.113556.1.4.803:=2))' }
            @{ Filter = 'Enabled -eq $false';             Expected = '(userAccountControl:1.2.840.113556.1.4.803:=2)' }
            @{ Filter = 'Enabled -ne $true';              Expected = '(!(!(userAccountControl:1.2.840.113556.1.4.803:=2)))' }
            @{ Filter = 'PasswordNeverExpires -eq $true'; Expected = '(userAccountControl:1.2.840.113556.1.4.803:=65536)' }
            @{ Filter = 'SmartcardRequired -eq $false';   Expected = '(!(userAccountControl:1.2.840.113556.1.4.803:=262144))' }
            @{ Filter = 'LockedOut -eq $true';            Expected = '(lockoutTime>=1)' }
            @{ Filter = 'LockedOut -eq $false';           Expected = '(lockoutTime=0)' }
        ) {
            $result = InModuleScope -ModuleName IdEntity -Parameters @{ Filter = $_.Filter } {
                param($Filter)
                ConvertTo-IdEntityLdapFilter -Filter $Filter
            }
            $result | Should -BeExactly $_.Expected
        }

        It "rejects a non-boolean value for Enabled" {
            { InModuleScope -ModuleName IdEntity { ConvertTo-IdEntityLdapFilter -Filter "Enabled -eq 'yes'" } } | Should -Throw
        }

        It "rejects -like for a flag property" {
            { InModuleScope -ModuleName IdEntity { ConvertTo-IdEntityLdapFilter -Filter 'Enabled -like $true' } } | Should -Throw
        }
    }

    Context 'timestamps' {
        It 'converts date values to FILETIME comparisons' {
            $result = InModuleScope -ModuleName IdEntity { ConvertTo-IdEntityLdapFilter -Filter "LastLogonDate -gt '2026-01-01'" }
            # 134116992000000000 = 2026-01-01T00:00:00Z (verified independently).
            # -gt is strict: inclusive bound AND inequality exclusion.
            $result | Should -BeExactly '(&(lastLogonTimestamp>=134116992000000000)(!(lastLogonTimestamp=134116992000000000)))'
        }

        It 'accepts raw FILETIME integers for timestamp properties' {
            $result = InModuleScope -ModuleName IdEntity { ConvertTo-IdEntityLdapFilter -Filter 'AccountExpirationDate -lt 9223372036854775807' }
            # -lt is strict: inclusive bound AND inequality exclusion.
            $result | Should -BeExactly '(&(accountExpires<=9223372036854775807)(!(accountExpires=9223372036854775807)))'
        }

        It "rejects an invalid date string" {
            { InModuleScope -ModuleName IdEntity { ConvertTo-IdEntityLdapFilter -Filter "LastLogonDate -gt 'not-a-date'" } } | Should -Throw
        }
    }

    Context 'null / presence tests' {
        It '<Filter> => <Expected>' -ForEach @(
            @{ Filter = 'Mail -eq $null'; Expected = '(!(mail=*))' }
            @{ Filter = 'Mail -ne $null'; Expected = '(mail=*)' }
        ) {
            $result = InModuleScope -ModuleName IdEntity -Parameters @{ Filter = $_.Filter } {
                param($Filter)
                ConvertTo-IdEntityLdapFilter -Filter $Filter
            }
            $result | Should -BeExactly $_.Expected
        }
    }

    Context 'boolean operators and grouping' {
        It '<Filter> => <Expected>' -ForEach @(
            @{ Filter = "Name -eq 'John' -and Enabled -eq `$false"
               Expected = '(&(name=John)(userAccountControl:1.2.840.113556.1.4.803:=2))' }
            @{ Filter = "(Name -like 'a*' -or Name -like 'b*') -and -not (Surname -eq 'x')"
               Expected = '(&(|(name=a*)(name=b*))(!(sn=x)))' }
            @{ Filter = "Name -eq 'a' -or Name -eq 'b' -or Name -eq 'c'"
               Expected = '(|(name=a)(name=b)(name=c))' }
            @{ Filter = "-not (Enabled -eq `$false)"
               Expected = '(!(userAccountControl:1.2.840.113556.1.4.803:=2))' }
        ) {
            $result = InModuleScope -ModuleName IdEntity -Parameters @{ Filter = $_.Filter } {
                param($Filter)
                ConvertTo-IdEntityLdapFilter -Filter $Filter
            }
            $result | Should -BeExactly $_.Expected
        }

        It 'parses scriptblock filters (RSAT -Filter { ... } style)' {
            $result = InModuleScope -ModuleName IdEntity { ConvertTo-IdEntityLdapFilter -Filter { Name -like 'j*' } }
            $result | Should -BeExactly '(name=j*)'
        }
    }

    Context 'escaping and wildcards' {
        It '<Filter> => <Expected>' -ForEach @(
            @{ Filter = "Name -eq 'a*b'";              Expected = '(name=a\2ab)' }
            @{ Filter = "Name -eq 'a(b)c'";            Expected = '(name=a\28b\29c)' }
            @{ Filter = 'Name -eq ''back\slash''';     Expected = '(name=back\5cslash)' }
            @{ Filter = "Name -like 'a?c*'";           Expected = '(name=a*c*)' }
            @{ Filter = "Name -eq ' (paren'";           Expected = '(name=\20\28paren)' }
        ) {
            $result = InModuleScope -ModuleName IdEntity -Parameters @{ Filter = $_.Filter } {
                param($Filter)
                ConvertTo-IdEntityLdapFilter -Filter $Filter
            }
            $result | Should -BeExactly $_.Expected
        }

        It "accepts single-quote doubling inside values" {
            $result = InModuleScope -ModuleName IdEntity { ConvertTo-IdEntityLdapFilter -Filter "Name -eq 'O''Brien'" }
            $result | Should -BeExactly "(name=O'Brien)" -Because "the doubled '' unescapes to a literal single quote"
        }
    }

    Context 'unknown property pass-through' {
        It 'passes raw LDAP attribute names through verbatim' {
            $result = InModuleScope -ModuleName IdEntity { ConvertTo-IdEntityLdapFilter -Filter "msDS-AllowedToDelegateTo -eq 'x'" }
            $result | Should -BeExactly '(msDS-AllowedToDelegateTo=x)'
        }
    }

    Context 'error handling' {
        It 'rejects an incomplete expression' {
            { InModuleScope -ModuleName IdEntity { ConvertTo-IdEntityLdapFilter -Filter 'Name' } } | Should -Throw
        }

        It 'rejects trailing tokens' {
            { InModuleScope -ModuleName IdEntity { ConvertTo-IdEntityLdapFilter -Filter "Name -eq 'a' -and" } } | Should -Throw
        }

        It 'rejects unbalanced parentheses' {
            { InModuleScope -ModuleName IdEntity { ConvertTo-IdEntityLdapFilter -Filter "(Name -eq 'a'" } } | Should -Throw
        }

        It 'rejects unsupported operators' {
            { InModuleScope -ModuleName IdEntity { ConvertTo-IdEntityLdapFilter -Filter 'Name -band 2' } } | Should -Throw
        }

        It 'wraps parse failures in an IdEntity.InvalidFilter error' {
            $errorRecord = $null
            try {
                InModuleScope -ModuleName IdEntity { ConvertTo-IdEntityLdapFilter -Filter 'Name' }
            }
            catch {
                $errorRecord = $_
            }
            $errorRecord | Should -Not -BeNullOrEmpty
            $errorRecord.FullyQualifiedErrorId | Should -Be 'IdEntityInvalidFilter'
        }
    }
}

Describe 'ConvertTo-IdEntityLdapEscapedString' {
    It '<Value> (PreserveWildcards=<PreserveWildcards>) => <Expected>' -ForEach @(
        @{ Value = 'plain';              PreserveWildcards = $false; Expected = 'plain' }
        @{ Value = 'a*b';                PreserveWildcards = $false; Expected = 'a\2ab' }
        @{ Value = 'a*b';                PreserveWildcards = $true;  Expected = 'a*b' }
        @{ Value = 'a?c';                PreserveWildcards = $true;  Expected = 'a*c' }
        @{ Value = 'paren(open)';        PreserveWildcards = $false; Expected = 'paren\28open\29' }
        @{ Value = ' trailing ';         PreserveWildcards = $false; Expected = '\20trailing\20' }
        @{ Value = '';                   PreserveWildcards = $false; Expected = '' }
        @{ Value = "tab`tx";                  PreserveWildcards = $false; Expected = "tab\09x" }
    ) {
        $result = InModuleScope -ModuleName IdEntity -Parameters @{ Value = $_.Value; KeepWildcards = $_.PreserveWildcards } {
            param($Value, $KeepWildcards)
            if ($KeepWildcards) {
                ConvertTo-IdEntityLdapEscapedString -Value $Value -PreserveWildcards
            }
            else {
                ConvertTo-IdEntityLdapEscapedString -Value $Value
            }
        }
        $result | Should -BeExactly $_.Expected
    }
}
