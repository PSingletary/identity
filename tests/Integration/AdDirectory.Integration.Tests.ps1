#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
<#
    Integration tests against the Samba AD DC harness
    (docker-compose.integration.yml). Tagged 'Integration' and gated behind
    IDENTITY_TEST_* environment variables - they never run in the default
    unit pass. See tests/Integration/README.md.

    NOTE: the skip condition is evaluated at FILE level because Pester
    binds -Skip: at discovery time, before BeforeAll runs.
#>
$skipIntegration = (-not $env:IDENTITY_TEST_DC) -or (-not $env:IDENTITY_TEST_USER) -or (-not $env:IDENTITY_TEST_PASSWORD)
if ($skipIntegration) {
    Write-Warning 'IDENTITY_TEST_DC / IDENTITY_TEST_USER / IDENTITY_TEST_PASSWORD not set - integration tests will be skipped.'
}

# The Samba container presents a self-signed LDAPS certificate. On Linux the
# .NET LDAP stack validates against the system trust store (the Unix
# LdapsSessionOptions cannot take a verification callback pre-connect), so
# these LDAPS/password tests skip cleanly on Linux unless the harness CA has
# been trusted system-wide and IDENTITY_TEST_LDAPS_TRUSTED=1 is exported.
$skipLdapsIntegration = $IsLinux -and ($env:IDENTITY_TEST_LDAPS_TRUSTED -ne '1')
$skipAllIntegration = $skipIntegration -or $skipLdapsIntegration
if (-not $skipIntegration -and $skipLdapsIntegration) {
    Write-Warning 'Linux: Samba LDAPS certificate is not in the system trust store - LDAPS/password integration tests will be skipped (set IDENTITY_TEST_LDAPS_TRUSTED=1 after trusting the CA to run them).'
}

BeforeAll {
    $repoRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
    $moduleManifest = Join-Path -Path $repoRoot -ChildPath 'src/IdEntity.psd1'
    Import-Module $moduleManifest -Force -ErrorAction Stop

    $script:dc = $env:IDENTITY_TEST_DC
    $script:user = $env:IDENTITY_TEST_USER
    $script:password = $env:IDENTITY_TEST_PASSWORD
}

Describe 'AdDirectory integration against Samba AD DC' -Tag 'Integration' {
    BeforeAll {
        # Recompute here: Pester runs container BeforeAll in its own scope, so the
        # file-level $skipAllIntegration (used only for -Skip: at discovery) is
        # not visible inside this block.
        $skipIntegrationHere = (-not $env:IDENTITY_TEST_DC) -or (-not $env:IDENTITY_TEST_USER) -or (-not $env:IDENTITY_TEST_PASSWORD)
        $skipLdapsIntegrationHere = $IsLinux -and ($env:IDENTITY_TEST_LDAPS_TRUSTED -ne '1')
        if (-not ($skipIntegrationHere -or $skipLdapsIntegrationHere)) {
            $script:credential = [pscredential]::new($script:user, (ConvertTo-SecureString $script:password -AsPlainText -Force))
            # A unique suffix keeps objects from colliding between runs.
            $script:suffix = (Get-Date -Format 'HHmmss')
            $script:ouName = "IdEntityTest$($script:suffix)"
            $script:userName = "identuser$($script:suffix)"
            $script:groupName = "identgroup$($script:suffix)"
        }
    }

    It 'connects with LDAPS + simple bind' -Skip:$skipAllIntegration {
        $session = Connect-AdDirectory -Server $script:dc -TlsMode Ldaps -AuthType Basic -Credential $script:credential
        $session.TlsMode | Should -Be 'Ldaps'
        $session.AuthType | Should -Be 'Basic'
    }

    It 'reads rootDSE with a naming context' -Skip:$skipAllIntegration {
        $null = Connect-AdDirectory -Server $script:dc -TlsMode Ldaps -AuthType Basic -Credential $script:credential
        $rootDse = Get-AdRootDSE
        $rootDse.defaultNamingContext | Should -Not -BeNullOrEmpty
        $rootDse.ldapServiceName | Should -Not -BeNullOrEmpty
    }

    It 'creates, modifies, and removes a full test tree' -Skip:$skipAllIntegration {
        $null = Connect-AdDirectory -Server $script:dc -TlsMode Ldaps -AuthType Basic -Credential $script:credential
        $base = Get-AdRootDSE | Select-Object -ExpandProperty defaultNamingContext

        # --- create OU, user, group, computer
        New-AdOrganizationalUnit -Name $script:ouName -Path $base -Description 'IdEntity integration test' -Confirm:$false
        $ou = Get-AdOrganizationalUnit -Identity $script:ouName
        $ou.DistinguishedName | Should -Be "OU=$($script:ouName),$base"

        New-AdUser -Name 'Test User' -SamAccountName $script:userName -Path $ou.DistinguishedName -Confirm:$false
        New-AdGroup -Name $script:groupName -SamAccountName $script:groupName -Path $ou.DistinguishedName -Confirm:$false
        New-AdComputer -Name "identpc$($script:suffix)" -Path $ou.DistinguishedName -Confirm:$false

        # --- user starts disabled (created without a password)
        $user = Get-AdUser -Identity $script:userName
        $user.Enabled | Should -BeFalse

        # --- password set over the secure channel enables the account
        $newPassword = ConvertTo-SecureString 'Lab-P@ssw0rd!' -AsPlainText -Force
        Set-AdAccountPassword -Identity $script:userName -New $newPassword -Confirm:$false
        Enable-AdAccount -Identity $script:userName -Confirm:$false
        (Get-AdUser -Identity $script:userName).Enabled | Should -BeTrue

        # --- attribute operations
        Set-AdUser -Identity $script:userName -EmailAddress "$($script:userName)@corp.example.com" -Department 'IT' -Confirm:$false
        (Get-AdUser -Identity $script:userName -Properties mail).mail | Should -Be "$($script:userName)@corp.example.com"

        # --- membership
        Add-AdGroupMember -Identity $script:groupName -Members $script:userName -Confirm:$false
        (Get-AdGroupMember -Identity $script:groupName).SamAccountName | Should -Contain $script:userName
        Remove-AdGroupMember -Identity $script:groupName -Members $script:userName -Confirm:$false
        @(Get-AdGroupMember -Identity $script:groupName).Count | Should -Be 0

        # --- disable/unlock round-trip
        Disable-AdAccount -Identity $script:userName -Confirm:$false
        (Get-AdUser -Identity $script:userName).Enabled | Should -BeFalse
        Enable-AdAccount -Identity $script:userName -Confirm:$false
        Unlock-AdAccount -Identity $script:userName -Confirm:$false   # no-op on a clean account

        # --- move + rename
        Move-AdObject -Identity "CN=Test User,OU=$($script:ouName),$base" -TargetPath $base -Confirm:$false
        Rename-AdObject -Identity "CN=Test User,$base" -NewName 'Test User Renamed' -Confirm:$false
        Get-AdUser -Identity $script:userName | Should -Not -BeNullOrEmpty

        # --- cleanup: the computer lives inside the OU the tree delete removes,
        # so delete it first (its sAMAccountName carries the '$' suffix).
        Remove-AdComputer -Identity "identpc$($script:suffix)`$" -Confirm:$false
        Remove-AdOrganizationalUnit -Identity "OU=$($script:ouName),$base" -Recursive -Confirm:$false
        { Get-AdOrganizationalUnit -Identity $script:ouName } | Should -Throw
        Remove-AdUser -Identity $script:userName -Confirm:$false
    }
}

AfterAll {
    Remove-Module -Name IdEntity -Force -ErrorAction SilentlyContinue
}
