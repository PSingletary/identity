#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
<#
    Unit tests for the pure AD value converters (SID, GUID, FILETIME).
    These run with NO domain controller and NO network access.
#>
BeforeAll {
    $moduleManifest = Join-Path -Path (Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent) -ChildPath 'src/IdEntity.psd1'
    Import-Module $moduleManifest -Force -ErrorAction Stop
}
AfterAll {
    Remove-Module -Name IdEntity -Force -ErrorAction SilentlyContinue
}

Describe 'SID converters' {
    Context 'ConvertFrom-AdSecurityIdentifier (binary -> SDDL)' {
        It 'decodes the Everyone SID S-1-1-0' {
            $bytes = [byte[]](1, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0)
            $result = InModuleScope -ModuleName IdEntity -Parameters @{ Bytes = $bytes } {
                param($Bytes)
                ConvertFrom-AdSecurityIdentifier -Sid $Bytes
            }
            $result | Should -Be 'S-1-1-0'
        }

        It 'decodes the LOCAL_SYSTEM SID S-1-5-18' {
            $bytes = [byte[]](1, 1, 0, 0, 0, 0, 0, 5, 18, 0, 0, 0)
            $result = InModuleScope -ModuleName IdEntity -Parameters @{ Bytes = $bytes } {
                param($Bytes)
                ConvertFrom-AdSecurityIdentifier -Sid $Bytes
            }
            $result | Should -Be 'S-1-5-18'
        }

        It 'decodes a domain SID with 5 subauthorities' {
            # S-1-5-21-3623811015-3361044348-30300820-1013 (bytes verified against [MS-DTYP] encoding)
            $bytes = [byte[]](0x01, 0x05, 0x00, 0x00, 0x00, 0x00, 0x00, 0x05, 0x15, 0x00, 0x00, 0x00, 0xC7, 0xF7, 0xFE, 0xD7, 0x7C, 0x77, 0x55, 0xC8, 0x94, 0x5A, 0xCE, 0x01, 0xF5, 0x03, 0x00, 0x00)
            $result = InModuleScope -ModuleName IdEntity -Parameters @{ Bytes = $bytes } {
                param($Bytes)
                ConvertFrom-AdSecurityIdentifier -Sid $Bytes
            }
            $result | Should -Be 'S-1-5-21-3623811015-3361044348-30300820-1013'
        }

        It 'rejects input shorter than the 8-byte header' {
            { InModuleScope -ModuleName IdEntity -Parameters @{ Bytes = [byte[]](1, 1, 0, 0) } {
                param($Bytes)
                ConvertFrom-AdSecurityIdentifier -Sid $Bytes
            } } | Should -Throw -ErrorId 'IdEntityInvalidSidLength'
        }

        It 'rejects a truncated subauthority list' {
            # Header claims 2 subauthorities (16 bytes needed) but only 1 is present.
            $bytes = [byte[]](1, 2, 0, 0, 0, 0, 0, 5, 1, 0, 0, 0)
            { InModuleScope -ModuleName IdEntity -Parameters @{ Bytes = $bytes } {
                param($Bytes)
                ConvertFrom-AdSecurityIdentifier -Sid $Bytes
            } } | Should -Throw -ErrorId 'IdEntityInvalidSidTruncated'
        }
    }

    Context 'ConvertTo-AdSecurityIdentifierBinary (SDDL -> binary)' {
        It 'encodes a domain SID to the expected bytes' {
            $result = InModuleScope -ModuleName IdEntity { ConvertTo-AdSecurityIdentifierBinary -Sid 'S-1-5-21-3623811015-3361044348-30300820-1013' }
            $expected = [byte[]](0x01, 0x05, 0x00, 0x00, 0x00, 0x00, 0x00, 0x05, 0x15, 0x00, 0x00, 0x00, 0xC7, 0xF7, 0xFE, 0xD7, 0x7C, 0x77, 0x55, 0xC8, 0x94, 0x5A, 0xCE, 0x01, 0xF5, 0x03, 0x00, 0x00)
            ($result -join ',') | Should -Be ($expected -join ',')
        }

        It 'accepts lowercase SDDL form' {
            $result = InModuleScope -ModuleName IdEntity { ConvertTo-AdSecurityIdentifierBinary -Sid 's-1-5-18' }
            ($result -join ',') | Should -Be (([byte[]](1, 1, 0, 0, 0, 0, 0, 5, 18, 0, 0, 0)) -join ',')
        }

        It 'round-trips binary -> string -> binary' {
            $original = [byte[]](0x01, 0x05, 0x00, 0x00, 0x00, 0x00, 0x00, 0x05, 0x15, 0x00, 0x00, 0x00, 0xC7, 0xF7, 0xFE, 0xD7, 0x7C, 0x77, 0x55, 0xC8, 0x94, 0x5A, 0xCE, 0x01, 0xF5, 0x03, 0x00, 0x00)
            $result = InModuleScope -ModuleName IdEntity -Parameters @{ Original = $original } {
                param($Original)
                $asText = ConvertFrom-AdSecurityIdentifier -Sid $Original
                ConvertTo-AdSecurityIdentifierBinary -Sid $asText
            }
            ($result -join ',') | Should -Be ($original -join ',')
        }

        It 'rejects revision other than 1' {
            { InModuleScope -ModuleName IdEntity { ConvertTo-AdSecurityIdentifierBinary -Sid 'S-2-1-0' } } | Should -Throw -ErrorId 'IdEntityInvalidSidRevision'
        }

        It 'rejects malformed SID strings at parameter binding' {
            { InModuleScope -ModuleName IdEntity { ConvertTo-AdSecurityIdentifierBinary -Sid 'not-a-sid' } } | Should -Throw
        }
    }
}

Describe 'objectGuid converter' {
    It 'ConvertFrom-AdObjectGuid decodes 16 bytes to the expected Guid' {
        $bytes = [byte[]](0..15)
        $result = InModuleScope -ModuleName IdEntity -Parameters @{ Bytes = $bytes } {
            param($Bytes)
            ConvertFrom-AdObjectGuid -ObjectGuid $Bytes
        }
        # Guid(byte[]) renders the first three blocks little-endian.
        $result.ToString() | Should -Be '03020100-0504-0706-0809-0a0b0c0d0e0f'
    }

    It 'rejects byte arrays whose length is not 16' {
        { InModuleScope -ModuleName IdEntity -Parameters @{ Bytes = [byte[]](1, 2, 3) } {
            param($Bytes)
            ConvertFrom-AdObjectGuid -ObjectGuid $Bytes
        } } | Should -Throw -ErrorId 'IdEntityInvalidGuidLength'
    }
}

Describe 'FILETIME converters' {
    Context 'ConvertFrom-AdFileTime' {
        It 'converts a known FILETIME to UTC' {
            # 134260002450000000 = 2026-06-15T12:30:45Z (verified independently)
            $result = InModuleScope -ModuleName IdEntity { ConvertFrom-AdFileTime -FileTime 134260002450000000 -AsUtc }
            $result | Should -Be ([datetimeoffset]'2026-06-15T12:30:45Z')
        }

        It 'converts an 8-byte little-endian array' {
            $bytes = [byte[]](0x80, 0x48, 0x93, 0xC9, 0xC2, 0xFC, 0xDC, 0x01)
            $result = InModuleScope -ModuleName IdEntity -Parameters @{ Bytes = $bytes } {
                param($Bytes)
                ConvertFrom-AdFileTime -FileTime $Bytes -AsUtc
            }
            $result | Should -Be ([datetimeoffset]'2026-06-15T12:30:45Z')
        }

        It 'converts a decimal string' {
            $result = InModuleScope -ModuleName IdEntity { ConvertFrom-AdFileTime -FileTime '134260002450000000' -AsUtc }
            $result | Should -Be ([datetimeoffset]'2026-06-15T12:30:45Z')
        }

        It 'returns $null for FILETIME 0 (never set)' {
            $result = InModuleScope -ModuleName IdEntity { ConvertFrom-AdFileTime -FileTime 0 }
            $result | Should -BeNullOrEmpty
        }

        It 'returns $null for FILETIME Int64.MaxValue (never expires)' {
            $result = InModuleScope -ModuleName IdEntity { ConvertFrom-AdFileTime -FileTime ([long]::MaxValue) }
            $result | Should -BeNullOrEmpty
        }

        It 'rejects unsupported input types' {
            { InModuleScope -ModuleName IdEntity { ConvertFrom-AdFileTime -FileTime (Get-Date) } } | Should -Throw -ErrorId 'IdEntityInvalidFileTimeType'
        }
    }

    Context 'ConvertTo-AdFileTime' {
        It 'converts a UTC DateTimeOffset to the known FILETIME' {
            $result = InModuleScope -ModuleName IdEntity { ConvertTo-AdFileTime -DateTime ([datetimeoffset]'2026-06-15T12:30:45Z') }
            $result | Should -Be 134260002450000000
        }

        It 'accepts a DateTime input via implicit conversion' {
            $result = InModuleScope -ModuleName IdEntity { ConvertTo-AdFileTime -DateTime ([datetime]'2026-06-15T12:30:45Z') }
            $result | Should -Be 134260002450000000
        }
    }
}
