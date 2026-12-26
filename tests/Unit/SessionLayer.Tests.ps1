#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
<#
    Unit tests for the AD session layer: session option normalization, TLS
    planning (incl. the plaintext-bind refusal), the session pool lifecycle,
    and LDAP result-code messaging. All tests run without a domain controller:
    the network transport (New-IdEntityLdapConnection / Invoke-IdEntityLdapBind)
    is mocked inside module scope, and only 127.0.0.1 is ever contacted.
#>
BeforeAll {
    $moduleManifest = Join-Path -Path (Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent) -ChildPath 'src/IdEntity.psd1'
    Import-Module $moduleManifest -Force -ErrorAction Stop
}
AfterAll {
    Remove-Module -Name IdEntity -Force -ErrorAction SilentlyContinue
}

Describe 'ConvertFrom-IdEntitySessionOption' {
    It 'returns defaults when no option is given' {
        $option = InModuleScope -ModuleName IdEntity { ConvertFrom-IdEntitySessionOption -SessionOption $null }
        # Type-NAME assertion, not a [type] literal: Pester 5 (CI) cannot
        # resolve module-defined classes from `Should -BeOfType [<class>]`
        # in test scope; Pester 6 can. The name check works on both.
        $option.GetType().Name | Should -Be 'IdEntityAdSessionOption'
        $option.OperationTimeoutSeconds | Should -Be 30
        $option.PageSize | Should -Be 1000
        $option.ReferralChasing | Should -Be 'None'
        $option.CertificateAuthorityPath | Should -Be ''
        $option.SkipCertificateValidation | Should -BeFalse
    }

    It 'maps a hashtable with known keys' {
        $option = InModuleScope -ModuleName IdEntity {
            ConvertFrom-IdEntitySessionOption -SessionOption @{ PageSize = 250; OperationTimeoutSeconds = 60; SkipCertificateValidation = $true }
        }
        $option.PageSize | Should -Be 250
        $option.OperationTimeoutSeconds | Should -Be 60
        $option.SkipCertificateValidation | Should -BeTrue
    }

    It 'converts the ReferralChasing string value to the enum' {
        $option = InModuleScope -ModuleName IdEntity { ConvertFrom-IdEntitySessionOption -SessionOption @{ ReferralChasing = 'All' } }
        $option.ReferralChasing | Should -Be ([System.DirectoryServices.Protocols.ReferralChasingOptions]::All)
    }

    It 'rejects unknown keys' {
        { InModuleScope -ModuleName IdEntity { ConvertFrom-IdEntitySessionOption -SessionOption @{ NotAnOption = 1 } } } | Should -Throw -ErrorId 'IdEntityUnknownSessionOption'
    }

    It 'rejects unsupported input types' {
        { InModuleScope -ModuleName IdEntity { ConvertFrom-IdEntitySessionOption -SessionOption 42 } } | Should -Throw -ErrorId 'IdEntityInvalidSessionOption'
    }
}

Describe 'Resolve-IdEntityTlsPlan' {
    Context 'Auto' {
        It 'resolves to LDAPS only on macOS/Linux' -Skip:$IsWindows {
            $plan = InModuleScope -ModuleName IdEntity { Resolve-IdEntityTlsPlan -TlsMode Auto -AuthType Negotiate }
            @($plan).Count | Should -Be 1
            $plan[0].Mode | Should -Be 'Ldaps'
            $plan[0].Port | Should -Be 636
            $plan[0].UseSsl | Should -BeTrue
            $plan[0].UseStartTls | Should -BeFalse
        }

        It 'resolves to LDAPS then StartTLS on Windows' -Skip:(-not $IsWindows) {
            $plan = InModuleScope -ModuleName IdEntity { Resolve-IdEntityTlsPlan -TlsMode Auto -AuthType Negotiate }
            @($plan).Count | Should -Be 2
            $plan[0].Mode | Should -Be 'Ldaps'
            $plan[1].Mode | Should -Be 'StartTls'
        }
    }

    It 'honors an explicit port for Ldaps' {
        $plan = InModuleScope -ModuleName IdEntity { Resolve-IdEntityTlsPlan -TlsMode Ldaps -Port 1636 -AuthType Anonymous }
        $plan[0].Port | Should -Be 1636
        $plan[0].UseSsl | Should -BeTrue
    }

    It 'defaults StartTls to port 389 on Windows' -Skip:(-not $IsWindows) {
        $plan = InModuleScope -ModuleName IdEntity { Resolve-IdEntityTlsPlan -TlsMode StartTls -AuthType Negotiate }
        $plan[0].Port | Should -Be 389
        $plan[0].UseStartTls | Should -BeTrue
    }

    It 'refuses StartTls on macOS/Linux with actionable guidance' -Skip:$IsWindows {
        { InModuleScope -ModuleName IdEntity { Resolve-IdEntityTlsPlan -TlsMode StartTls -AuthType Negotiate } } | Should -Throw -ErrorId 'IdEntityStartTlsNotSupportedOnUnix'
    }

    It 'plans a plain connection for TlsMode None' {
        $plan = InModuleScope -ModuleName IdEntity { Resolve-IdEntityTlsPlan -TlsMode None -AuthType Anonymous }
        @($plan).Count | Should -Be 1
        $plan[0].Mode | Should -Be 'None'
        $plan[0].Port | Should -Be 389
        $plan[0].UseSsl | Should -BeFalse
    }

    Context 'plaintext bind guard' {
        It 'refuses Basic auth without TLS' {
            { InModuleScope -ModuleName IdEntity { Resolve-IdEntityTlsPlan -TlsMode None -AuthType Basic } } | Should -Throw -ErrorId 'IdEntityPlaintextBindRefused'
        }

        It 'allows Basic auth without TLS only with -AllowUnencrypted' {
            $plan = InModuleScope -ModuleName IdEntity { Resolve-IdEntityTlsPlan -TlsMode None -AuthType Basic -AllowUnencrypted }
            @($plan).Count | Should -Be 1
            $plan[0].Mode | Should -Be 'None'
        }

        It 'never refuses Negotiate or Anonymous (no password sent)' {
            $negotiate = InModuleScope -ModuleName IdEntity { Resolve-IdEntityTlsPlan -TlsMode None -AuthType Negotiate }
            $anonymous = InModuleScope -ModuleName IdEntity { Resolve-IdEntityTlsPlan -TlsMode None -AuthType Anonymous }
            @($negotiate).Count | Should -Be 1
            @($anonymous).Count | Should -Be 1
        }
    }
}

Describe 'Get-IdEntityLdapResultMessage' {
    It 'maps invalid credentials (49) to an actionable message' {
        $message = InModuleScope -ModuleName IdEntity { Get-IdEntityLdapResultMessage -ResultCode 49 }
        $message | Should -Match 'credentials'
    }

    It 'maps unavailable (52) to a connectivity hint' {
        $message = InModuleScope -ModuleName IdEntity { Get-IdEntityLdapResultMessage -ResultCode 52 }
        $message | Should -Match 'unavailable'
    }

    It 'maps unwillingToPerform (53) to guidance about policy and encryption' {
        $message = InModuleScope -ModuleName IdEntity { Get-IdEntityLdapResultMessage -ResultCode 53 }
        $message | Should -Match 'unwilling'
    }

    It 'falls back to a generic message for unmapped codes' {
        $message = InModuleScope -ModuleName IdEntity { Get-IdEntityLdapResultMessage -ResultCode 1 }
        $message | Should -Match 'operations'
    }
}

Describe 'Connect-AdDirectory (mocked transport)' {
    BeforeEach {
        InModuleScope -ModuleName IdEntity {
            $script:IdEntityAdSessions.Clear()
            $script:IdEntityDefaultAdSessionKey = $null
            Mock New-IdEntityLdapConnection { [pscustomobject]@{ SessionOptions = [pscustomobject]@{}; ClientCertificates = [System.Security.Cryptography.X509Certificates.X509CertificateCollection]::new() } }
            Mock Invoke-IdEntityLdapBind { }
        }
    }

    It 'connects anonymously and registers the default session' {
        $session = Connect-AdDirectory -Server 'dc01.corp.example.com' -AuthType Anonymous
        $session | Should -Not -BeNullOrEmpty
        $session.Server | Should -Be 'dc01.corp.example.com'
        $session.Port | Should -Be 636
        $session.TlsMode | Should -Be 'Ldaps'
        $session.AuthType | Should -Be 'Anonymous'
        $session.IsDefault | Should -BeTrue
        @(Get-AdDirectorySession).Count | Should -Be 1
    }

    It 'never exposes the credential on session objects (SEC-04 option B)' {
        $credential = [pscredential]::new('CORP\admin', (ConvertTo-SecureString 'pw' -AsPlainText -Force))
        $session = Connect-AdDirectory -Server 'dc01.corp.example.com' -AuthType Basic -TlsMode Ldaps -Credential $credential
        $session.PSObject.Properties['Credential'] | Should -BeNullOrEmpty
        (Get-AdDirectorySession).PSObject.Properties['Credential'] | Should -BeNullOrEmpty
        (Get-AdDirectorySession -Default).PSObject.Properties['Credential'] | Should -BeNullOrEmpty
        # the internal pool record still holds the credential for reconnect
        $pool = InModuleScope -ModuleName IdEntity { $script:IdEntityAdSessions }
        @($pool.Values).Count | Should -Be 1
        @($pool.Values)[0].Credential | Should -Be $credential
    }

    It 'resolves session views back to the internal pool record by Key' {
        $credential = [pscredential]::new('CORP\admin', (ConvertTo-SecureString 'pw' -AsPlainText -Force))
        $session = Connect-AdDirectory -Server 'dc01.corp.example.com' -AuthType Basic -TlsMode Ldaps -Credential $credential
        $resolved = InModuleScope -ModuleName IdEntity -Parameters @{ View = $session } {
            param($View)
            Get-IdEntityActiveSession -Session $View
        }
        $resolved.PSObject.Properties['Credential'] | Should -Not -BeNullOrEmpty
        $resolved.Credential | Should -Be $credential
    }

    It 'requires -Server or -Domain' {
        { Connect-AdDirectory -AuthType Anonymous } | Should -Throw -ErrorId 'IdEntityServerOrDomainRequired'
    }

    It 'requires a credential for Basic auth' {
        { Connect-AdDirectory -Server 'dc01' -AuthType Basic } | Should -Throw -ErrorId 'IdEntityCredentialRequired'
    }

    It 'refuses a cleartext Basic bind at the cmdlet level' {
        $credential = [pscredential]::new('CORP\admin', (ConvertTo-SecureString 'pw' -AsPlainText -Force))
        { Connect-AdDirectory -Server 'dc01' -AuthType Basic -TlsMode None -Credential $credential } | Should -Throw -ErrorId 'IdEntityPlaintextBindRefused'
        @(Get-AdDirectorySession).Count | Should -Be 0
    }

    It 'allows a cleartext Basic bind with -AllowUnencrypted acknowledgement' {
        $credential = [pscredential]::new('CORP\admin', (ConvertTo-SecureString 'pw' -AsPlainText -Force))
        $session = Connect-AdDirectory -Server 'dc01' -AuthType Basic -TlsMode None -Credential $credential -AllowUnencrypted
        $session.TlsMode | Should -Be 'None'
        $session.Port | Should -Be 389
    }

    It 'tracks multiple sessions keyed by server+auth' {
        $credential = [pscredential]::new('CORP\admin', (ConvertTo-SecureString 'pw' -AsPlainText -Force))
        $null = Connect-AdDirectory -Server 'dc01' -AuthType Anonymous
        $null = Connect-AdDirectory -Server 'dc01' -AuthType Basic -Credential $credential
        @(Get-AdDirectorySession).Count | Should -Be 2
        # Only the first session is the default.
        (Get-AdDirectorySession | Where-Object IsDefault).Count | Should -Be 1
    }

    It 'replaces a session registered with the same key' {
        $null = Connect-AdDirectory -Server 'dc01' -AuthType Anonymous
        $null = Connect-AdDirectory -Server 'dc01' -AuthType Anonymous
        @(Get-AdDirectorySession).Count | Should -Be 1
    }

    It 'disconnects piped sessions' {
        $null = Connect-AdDirectory -Server 'dc01' -AuthType Anonymous
        $null = Connect-AdDirectory -Server 'dc02' -AuthType Anonymous
        Get-AdDirectorySession | Where-Object Server -eq 'dc02' | Disconnect-AdDirectory
        @(Get-AdDirectorySession).Count | Should -Be 1
        (Get-AdDirectorySession).Server | Should -Be 'dc01'
    }

    It 'disconnects the default session and reassigns the default to the oldest remaining' {
        $null = Connect-AdDirectory -Server 'dc01' -AuthType Anonymous
        Start-Sleep -Milliseconds 20
        $null = Connect-AdDirectory -Server 'dc02' -AuthType Anonymous
        (Get-AdDirectorySession -Default).Server | Should -Be 'dc01'
        Disconnect-AdDirectory
        @(Get-AdDirectorySession).Count | Should -Be 1
        (Get-AdDirectorySession -Default).Server | Should -Be 'dc02'
    }

    It 'disconnects everything with -All' {
        $null = Connect-AdDirectory -Server 'dc01' -AuthType Anonymous
        $null = Connect-AdDirectory -Server 'dc02' -AuthType Anonymous
        Disconnect-AdDirectory -All
        @(Get-AdDirectorySession).Count | Should -Be 0
        Get-AdDirectorySession -Default | Should -BeNullOrEmpty
    }
}

Describe 'Connect-AdDirectory (real transport errors, no mocks)' {
    BeforeEach {
        InModuleScope -ModuleName IdEntity {
            $script:IdEntityAdSessions.Clear()
            $script:IdEntityDefaultAdSessionKey = $null
        }
    }

    It 'leaves no session behind when the connection fails (localhost:1 is refused instantly)' {
        { Connect-AdDirectory -Server '127.0.0.1' -Port 1 -TlsMode None -AuthType Anonymous } | Should -Throw
        @(Get-AdDirectorySession).Count | Should -Be 0
    }
}

Describe 'Repair-IdEntityAdSession (mocked transport)' {
    BeforeEach {
        InModuleScope -ModuleName IdEntity {
            $script:IdEntityAdSessions.Clear()
            $script:IdEntityDefaultAdSessionKey = $null
            Mock New-IdEntityLdapConnection { [pscustomobject]@{ SessionOptions = [pscustomobject]@{} } }
            Mock Invoke-IdEntityLdapBind { }
        }
    }

    It 'rebuilds the connection from the stored record parameters' {
        $session = Connect-AdDirectory -Server 'dc01' -AuthType Anonymous
        $brokenConnection = $session.Connection
        $repaired = InModuleScope -ModuleName IdEntity -Parameters @{ Record = $session } {
            param($Record)
            Repair-IdEntityAdSession -Record $Record
        }
        $repaired.Connection | Should -Not -Be $brokenConnection
        $repaired.Server | Should -Be 'dc01'
        $repaired.Port | Should -Be 636
    }
}
