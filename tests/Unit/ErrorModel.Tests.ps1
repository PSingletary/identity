#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
<#
    Unit tests for the error model (ConvertTo-IdEntityErrorRecord and the
    IdEntityLdapException / IdEntityGraphException classes). Domain-free.
#>
BeforeAll {
    $moduleManifest = Join-Path -Path (Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent) -ChildPath 'src/IdEntity.psd1'
    Import-Module $moduleManifest -Force -ErrorAction Stop
}
AfterAll {
    Remove-Module -Name IdEntity -Force -ErrorAction SilentlyContinue
}

Describe 'ConvertTo-IdEntityErrorRecord' {
    It 'produces an ErrorRecord with the given id, category, and message' {
        $record = InModuleScope -ModuleName IdEntity {
            ConvertTo-IdEntityErrorRecord -Message 'kaboom' -ErrorId 'IdEntityTest' -Category InvalidArgument -TargetObject 'some-target'
        }
        $record | Should -BeOfType [System.Management.Automation.ErrorRecord]
        $record.FullyQualifiedErrorId | Should -Be 'IdEntityTest'
        $record.CategoryInfo.Category | Should -Be 'InvalidArgument'
        $record.Exception.Message | Should -Be 'kaboom'
        $record.TargetObject | Should -Be 'some-target'
    }

    It 'throws cleanly as a terminating error' {
        { InModuleScope -ModuleName IdEntity {
            throw (ConvertTo-IdEntityErrorRecord -Message 'nope' -ErrorId 'IdEntityTestThrow' -Category OperationStopped)
        } } | Should -Throw -ErrorId 'IdEntityTestThrow'
    }
}

Describe 'IdEntityLdapException' {
    It 'carries the LDAP result code, server, and DN' {
        $exception = InModuleScope -ModuleName IdEntity {
            $e = [IdEntityLdapException]::new('LDAP unavailable')
            $e.ResultCode = [System.DirectoryServices.Protocols.ResultCode]::Unavailable
            $e.ServerName = 'dc01.corp.example.com'
            $e.DistinguishedName = 'CN=jdoe,OU=Users,DC=corp,DC=example,DC=com'
            $e
        }
        $exception.Message | Should -Be 'LDAP unavailable'
        $exception.ResultCode.ToString() | Should -Be 'Unavailable'
        $exception.ServerName | Should -Be 'dc01.corp.example.com'
        $exception.DistinguishedName | Should -Be 'CN=jdoe,OU=Users,DC=corp,DC=example,DC=com'
    }

    It 'supports an inner exception' {
        $exception = InModuleScope -ModuleName IdEntity {
            $inner = [System.Net.Sockets.SocketException]::new(11001) # HostNotFound
            [IdEntityLdapException]::new('resolve failed', $inner)
        }
        $exception.InnerException | Should -BeOfType [System.Net.Sockets.SocketException]
    }
}

Describe 'IdEntityGraphException' {
    It 'carries the HTTP status, error code, and request id' {
        $exception = InModuleScope -ModuleName IdEntity {
            $e = [IdEntityGraphException]::new('Graph call failed')
            $e.HttpStatusCode = 403
            $e.ErrorCode = 'Authorization_RequestDenied'
            $e.RequestId = '6f6a4f6c-1a2b-4c3d-9e8f-0a1b2c3d4e5f'
            $e
        }
        $exception.Message | Should -Be 'Graph call failed'
        $exception.HttpStatusCode | Should -Be 403
        $exception.ErrorCode | Should -Be 'Authorization_RequestDenied'
        $exception.RequestId | Should -Be '6f6a4f6c-1a2b-4c3d-9e8f-0a1b2c3d4e5f'
    }
}
