#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
<#
    Integration tests against the Samba AD DC harness
    (docker-compose.integration.yml). Tagged 'Integration' and gated behind
    IDENTITY_TEST_* environment variables - they never run in the default
    unit pass (run-tests.ps1 only scans tests/Unit). See
    tests/Integration/README.md.

    Missing harness configuration or a Linux run without the trusted harness
    CA is a hard failure, never a silent skip: CI must not go green with the
    integration file skipped.
#>
BeforeAll {
    foreach ($variableName in @('IDENTITY_TEST_DC', 'IDENTITY_TEST_USER', 'IDENTITY_TEST_PASSWORD')) {
        if ([string]::IsNullOrWhiteSpace([Environment]::GetEnvironmentVariable($variableName))) {
            throw ("Integration tests require {0}; refusing to skip silently." -f $variableName)
        }
    }
    # The Samba container presents a self-signed LDAPS certificate. On Linux the
    # .NET LDAP stack validates against the system trust store (the Unix
    # LdapsSessionOptions cannot take a verification callback pre-connect), so
    # the harness CA must be trusted system-wide and IDENTITY_TEST_LDAPS_TRUSTED=1
    # exported. Without it the tests fail loudly instead of skipping.
    if ($IsLinux -and $env:IDENTITY_TEST_LDAPS_TRUSTED -ne '1') {
        throw 'Linux integration tests require IDENTITY_TEST_LDAPS_TRUSTED=1 after trusting the harness CA; refusing to skip silently.'
    }

    $repoRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
    $moduleManifest = Join-Path -Path $repoRoot -ChildPath 'src/IdEntity.psd1'
    Import-Module $moduleManifest -Force -ErrorAction Stop

    $script:dc = $env:IDENTITY_TEST_DC
    $script:user = $env:IDENTITY_TEST_USER
    $script:password = $env:IDENTITY_TEST_PASSWORD
}

Describe 'AdDirectory integration against Samba AD DC' -Tag 'Integration' {
    BeforeAll {
        $script:credential = [pscredential]::new($script:user, (ConvertTo-SecureString $script:password -AsPlainText -Force))
        # A unique suffix keeps objects from colliding between runs.
        $script:suffix = (Get-Date -Format 'HHmmss')
        $script:ouName = "IdEntityTest$($script:suffix)"
        $script:userName = "identuser$($script:suffix)"
        $script:groupName = "identgroup$($script:suffix)"
    }

    It 'connects with LDAPS + simple bind' {
        $session = Connect-AdDirectory -Server $script:dc -TlsMode Ldaps -AuthType Basic -Credential $script:credential
        $session.TlsMode | Should -Be 'Ldaps'
        $session.AuthType | Should -Be 'Basic'
    }

    It 'reads rootDSE with a naming context' {
        $null = Connect-AdDirectory -Server $script:dc -TlsMode Ldaps -AuthType Basic -Credential $script:credential
        $rootDse = Get-AdRootDSE
        $rootDse.defaultNamingContext | Should -Not -BeNullOrEmpty
        $rootDse.ldapServiceName | Should -Not -BeNullOrEmpty
    }

    It 'creates, modifies, and removes a full test tree' {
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

    It 'enforces the GEN-1/2/3 filter limits and AD-1/2 targeting rules on the real DC' {
        $null = Connect-AdDirectory -Server $script:dc -TlsMode Ldaps -AuthType Basic -Credential $script:credential
        $base = Get-AdRootDSE | Select-Object -ExpandProperty defaultNamingContext
        $tag = [guid]::NewGuid().ToString('N').Substring(0, 8)
        $mainOuName = "Gen$tag"
        $mainOuDn = "OU=$mainOuName,$base"
        $parentOneDn = "OU=ParentOne$tag,$base"
        $parentTwoDn = "OU=ParentTwo$tag,$base"
        $dupOuName = "Dup$tag"
        $dupOneDn = "OU=$dupOuName,$parentOneDn"
        $dupTwoDn = "OU=$dupOuName,$parentTwoDn"
        $userAName = "genusera$tag"
        $userBName = "genuserb$tag"
        $userCName = "genuserc$tag"
        $userCDn = "CN=GenUserC$tag,$mainOuDn"
        $computerName = "GenPC$tag"
        $computerDn = "CN=$computerName,$mainOuDn"
        $computerSam = "$computerName$"
        $groupName = "gengroup$tag"
        $groupDn = "CN=GenGroup$tag,$mainOuDn"

        try {
            New-AdOrganizationalUnit -Name $mainOuName -Path $base -Confirm:$false
            New-AdOrganizationalUnit -Name "ParentOne$tag" -Path $base -Confirm:$false
            New-AdOrganizationalUnit -Name "ParentTwo$tag" -Path $base -Confirm:$false
            New-AdOrganizationalUnit -Name $dupOuName -Path $parentOneDn -Confirm:$false
            New-AdOrganizationalUnit -Name $dupOuName -Path $parentTwoDn -Confirm:$false
            New-AdUser -Name "GenUserA$tag" -SamAccountName $userAName -Path $mainOuDn -Confirm:$false
            New-AdUser -Name "GenUserB$tag" -SamAccountName $userBName -Path $mainOuDn -Confirm:$false
            New-AdUser -Name "GenUserC$tag" -SamAccountName $userCName -Path $mainOuDn -Confirm:$false
            New-AdComputer -Name $computerName -Path $mainOuDn -Confirm:$false
            New-AdGroup -Name "GenGroup$tag" -SamAccountName $groupName -Path $mainOuDn -Confirm:$false

            # GEN-1: Get-AdUser -Filter and -LdapFilter never return a computer,
            # even though a computer's objectClass chain includes 'user'.
            @(Get-AdUser -Filter ("SamAccountName -eq '{0}'" -f $userAName) -SearchBase $mainOuDn).Count | Should -Be 1
            @(Get-AdUser -Filter ("SamAccountName -eq '{0}'" -f $computerSam) -SearchBase $mainOuDn).Count | Should -Be 0
            @(Get-AdUser -LdapFilter ("(sAMAccountName={0})" -f $computerSam) -SearchBase $mainOuDn).Count | Should -Be 0

            # GEN-2: -gt/-lt exclude the boundary value; -ge/-le include it.
            $gtNames = @(Get-AdUser -Filter ("SamAccountName -gt '{0}'" -f $userAName) -SearchBase $mainOuDn |
                    ForEach-Object { ([string]$_.SamAccountName).ToLowerInvariant() })
            $gtNames | Should -Not -Contain $userAName
            $gtNames | Should -Contain $userBName
            $geNames = @(Get-AdUser -Filter ("SamAccountName -ge '{0}'" -f $userAName) -SearchBase $mainOuDn |
                    ForEach-Object { ([string]$_.SamAccountName).ToLowerInvariant() })
            $geNames | Should -Contain $userAName
            $ltNames = @(Get-AdUser -Filter ("SamAccountName -lt '{0}'" -f $userBName) -SearchBase $mainOuDn |
                    ForEach-Object { ([string]$_.SamAccountName).ToLowerInvariant() })
            $ltNames | Should -Not -Contain $userBName
            $ltNames | Should -Contain $userAName
            $leNames = @(Get-AdUser -Filter ("SamAccountName -le '{0}'" -f $userBName) -SearchBase $mainOuDn |
                    ForEach-Object { ([string]$_.SamAccountName).ToLowerInvariant() })
            $leNames | Should -Contain $userBName

            # GEN-3: the client-side cap truncates with a warning and never lets
            # the server answer sizeLimitExceeded; no warning at exactly the limit.
            $warnings = $null
            $limited = @(Get-AdUser -Filter ("Name -like 'GenUser*{0}'" -f $tag) -SearchBase $mainOuDn -ResultSetSize 1 -WarningVariable warnings -WarningAction SilentlyContinue)
            $limited.Count | Should -Be 1
            @($warnings).Count | Should -Be 1
            ([string]@($warnings)[0]) | Should -Match '(?i)truncat'
            $warningsAtLimit = $null
            $atLimit = @(Get-AdUser -Filter ("Name -like 'GenUser*{0}'" -f $tag) -SearchBase $mainOuDn -ResultSetSize 3 -WarningVariable warningsAtLimit -WarningAction SilentlyContinue)
            $atLimit.Count | Should -Be 3
            @($warningsAtLimit).Count | Should -Be 0

            # AD-2: a DN or name naming a group/computer cannot be acted on by Remove-AdUser.
            { Remove-AdUser -Identity $groupDn -Confirm:$false } | Should -Throw -ErrorId 'IdEntityObjectTypeMismatch'
            { Remove-AdUser -Identity $computerDn -Confirm:$false } | Should -Throw -ErrorId 'IdEntityObjectTypeMismatch'
            { Remove-AdUser -Identity $computerSam -Confirm:$false } | Should -Throw -ErrorId 'IdEntityObjectNotFound'
            (Get-AdGroup -Identity $groupDn).DistinguishedName | Should -Be $groupDn
            (Get-AdComputer -Identity $computerDn).DistinguishedName | Should -Be $computerDn
            # Positive control: a user DN is accepted and actually removed.
            Remove-AdUser -Identity $userCDn -Confirm:$false
            { Get-AdUser -Identity $userCName } | Should -Throw -ErrorId 'IdEntityObjectNotFound'

            # AD-1: two OUs with the same name (allowed in different parents) make
            # a name-based resolution ambiguous instead of deleting the first match.
            $ambiguousError = $null
            try {
                Remove-AdOrganizationalUnit -Identity $dupOuName -Confirm:$false
            }
            catch {
                $ambiguousError = $_
            }
            $ambiguousError | Should -Not -BeNullOrEmpty
            $ambiguousError.FullyQualifiedErrorId | Should -Be 'IdEntityAmbiguousIdentity'
            ([string]$ambiguousError.Exception.Message) | Should -Match $dupOneDn
            ([string]$ambiguousError.Exception.Message) | Should -Match $dupTwoDn
            (Get-AdOrganizationalUnit -Identity $dupOneDn).DistinguishedName | Should -Be $dupOneDn
            (Get-AdOrganizationalUnit -Identity $dupTwoDn).DistinguishedName | Should -Be $dupTwoDn
        }
        finally {
            foreach ($dn in @($mainOuDn, $parentOneDn, $parentTwoDn)) {
                try {
                    Remove-AdOrganizationalUnit -Identity $dn -Recursive -Confirm:$false -ErrorAction SilentlyContinue
                }
                catch {
                    # best-effort cleanup; the container is disposable
                }
            }
        }
    }
}

AfterAll {
    Remove-Module -Name IdEntity -Force -ErrorAction SilentlyContinue
}
