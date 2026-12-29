#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
<#
    Unit tests for the AD write cmdlets: New-*, Set-* (attribute operations),
    Set-AdAccountPassword (the unicodePwd BER-quote rule), account state
    (read-modify-write userAccountControl), group membership, move/rename,
    and the Remove-* family with the tree-delete control. All domain-free:
    LDAP transport is mocked and every outgoing request is captured.
#>
BeforeAll {
    $moduleManifest = Join-Path -Path (Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent) -ChildPath 'src/IdEntity.psd1'
    Import-Module $moduleManifest -Force -ErrorAction Stop

    function New-TestCaptureMock {
        # Sets up, inside the module scope, a mock Invoke-IdEntityLdapRequest
        # that records every request and answers searches with configurable
        # entries. Mock bodies cannot see InModuleScope parameters, so the
        # state is stashed in $script: variables first.
        param(
            [string]$ObjectDn = 'CN=John Doe,OU=Users,DC=corp,DC=example,DC=com',
            [string[]]$ObjectAttributes = @(),
            [string]$UserAccountControl = '514'
        )
        InModuleScope -ModuleName IdEntity -Parameters @{
            Dn         = $ObjectDn
            Attributes = $ObjectAttributes
            Uac        = $UserAccountControl
        } {
            param($Dn, $Attributes, $Uac)
            $script:mockObjectDn = $Dn
            $script:mockObjectAttributes = $Attributes
            $script:mockUac = $Uac
            $script:capturedRequests = [System.Collections.Generic.List[object]]::new()
            Mock Invoke-IdEntityLdapRequest {
                $script:capturedRequests.Add($Request)
                if ($Request -is [System.DirectoryServices.Protocols.SearchRequest]) {
                    if ($Request.DistinguishedName -eq '') {
                        $attribute = [pscustomobject]@{ Name = 'defaultNamingContext'; TestValues = @('DC=corp,DC=example,DC=com') }
                        Add-Member -InputObject $attribute -MemberType ScriptMethod -Name GetValues -Value { param($type) $this.TestValues }
                        [pscustomobject]@{ Entries = @([pscustomobject]@{ DistinguishedName = ''; Attributes = @($attribute) }); Controls = @() }
                    }
                    else {
                        # Identity searches: a DN-identity (base-scope) search
                        # echoes the searched DN; NC-based searches return the
                        # configured object DN.
                        $dnToReturn = $script:mockObjectDn
                        if ($Request.DistinguishedName -match '^(?i)CN=|^OU=') {
                            $dnToReturn = $Request.DistinguishedName
                        }
                        # AD-2: a real AD entry always carries objectClass and
                        # objectCategory; a DN identity is now type-checked
                        # against them. Derive a realistic class from the DN
                        # (tests may still pass explicit attributes).
                        $inferredClass = 'user'
                        if ($dnToReturn -match '^(?i)OU=') { $inferredClass = 'organizationalUnit' }
                        elseif ($dnToReturn -match '^(?i)CN=PC') { $inferredClass = 'computer' }
                        elseif ($dnToReturn -match '^(?i)CN=Lab Users') { $inferredClass = 'group' }
                        $classValues = switch ($inferredClass) {
                            'organizationalUnit' { @('top', 'organizationalUnit') }
                            'computer' { @('top', 'person', 'user', 'computer') }
                            'group' { @('top', 'group') }
                            default { @('top', 'person', 'user') }
                        }
                        $categoryValue = switch ($inferredClass) {
                            'organizationalUnit' { 'CN=organizationalUnit,CN=Schema,CN=Configuration,DC=corp,DC=example,DC=com' }
                            'computer' { 'CN=Computer,CN=Schema,CN=Configuration,DC=corp,DC=example,DC=com' }
                            'group' { 'CN=Group,CN=Schema,CN=Configuration,DC=corp,DC=example,DC=com' }
                            default { 'CN=Person,CN=Schema,CN=Configuration,DC=corp,DC=example,DC=com' }
                        }
                        $entryAttributes = [System.Collections.Generic.List[object]]::new()
                        $attributeNames = @($script:mockObjectAttributes) + @('objectClass', 'objectCategory')
                        foreach ($name in $attributeNames) {
                            $value = switch ($name) {
                                'userAccountControl' { $script:mockUac }
                                'groupType' { '-2147483646' }
                                'lockoutTime' { '132537252820000000' }
                                'objectClass' { $classValues }
                                'objectCategory' { $categoryValue }
                                default { 'value' }
                            }
                            $attribute = [pscustomobject]@{ Name = $name; TestValues = @($value) }
                            Add-Member -InputObject $attribute -MemberType ScriptMethod -Name GetValues -Value { param($type) $this.TestValues }
                            $entryAttributes.Add($attribute)
                        }
                        [pscustomobject]@{ Entries = @([pscustomobject]@{ DistinguishedName = $dnToReturn; Attributes = $entryAttributes }); Controls = @() }
                    }
                }
                else {
                    [pscustomobject]@{ Entries = @(); Controls = @() }
                }
            }
            Mock New-IdEntityLdapConnection { [pscustomobject]@{ SessionOptions = [pscustomobject]@{} } }
            Mock Invoke-IdEntityLdapBind { }
        }
    }

    function Get-TestCapturedRequests {
        InModuleScope -ModuleName IdEntity { $script:capturedRequests }
    }

    function Clear-TestCapturedRequests {
        InModuleScope -ModuleName IdEntity { $script:capturedRequests.Clear() }
    }

    function New-TestSecureString {
        param([string]$Text)
        [pscredential]::new('u', (ConvertTo-SecureString $Text -AsPlainText -Force)).Password
    }
}
AfterAll {
    Remove-Module -Name IdEntity -Force -ErrorAction SilentlyContinue
}

Describe 'ConvertTo-AdUnicodePwd' {
    It 'encodes the password as UTF-16LE wrapped in literal double quotes (KB269190)' {
        $bytes = InModuleScope -ModuleName IdEntity -Parameters @{ Password = (New-TestSecureString 'x') } {
            param($Password)
            ConvertTo-AdUnicodePwd -Password $Password
        }
        ($bytes -join ',') | Should -Be '34,0,120,0,34,0'   # " x " in UTF-16LE
    }

    It 'starts and ends with the quote code point for a real password' {
        $bytes = InModuleScope -ModuleName IdEntity -Parameters @{ Password = (New-TestSecureString 'P@ssw0rd!') } {
            param($Password)
            ConvertTo-AdUnicodePwd -Password $Password
        }
        $bytes[0] | Should -Be 34   # "
        $bytes[1] | Should -Be 0     # UTF-16LE low byte
        $bytes[-2] | Should -Be 34
        $bytes[-1] | Should -Be 0
        [System.Text.Encoding]::Unicode.GetString($bytes) | Should -Be '"P@ssw0rd!"'
    }
}

Describe 'New-AdUser' {
    BeforeEach {
        InModuleScope -ModuleName IdEntity {
            $script:IdEntityAdSessions.Clear()
            $script:IdEntityDefaultAdSessionKey = $null
        }
        New-TestCaptureMock
        $null = Connect-AdDirectory -Server 'dc01.corp.example.com' -AuthType Anonymous
        Clear-TestCapturedRequests
    }

    It 'creates a disabled user without a password (userAccountControl 514)' {
        New-AdUser -Name 'John Doe' -SamAccountName jdoe -Path 'OU=Users,DC=corp,DC=example,DC=com' -Confirm:$false
        $requests = @(Get-TestCapturedRequests)
        $requests.Count | Should -Be 1
        $add = $requests[0]
        $add | Should -BeOfType [System.DirectoryServices.Protocols.AddRequest]
        $add.DistinguishedName | Should -Be 'CN=John Doe,OU=Users,DC=corp,DC=example,DC=com'
        $values = @{}
        foreach ($attribute in $add.Attributes) {
            $values[$attribute.Name] = @($attribute.GetValues([string]))
        }
        $values['objectClass'] | Should -Be @('user')
        $values['sAMAccountName'] | Should -Be @('jdoe')
        $values['userAccountControl'] | Should -Be @('514')
        $values.ContainsKey('unicodePwd') | Should -BeFalse
    }

    It 'creates an enabled user with a quoted UTF-16LE unicodePwd' {
        New-AdUser -Name 'Jane' -SamAccountName jj -AccountPassword (New-TestSecureString 'P@ssw0rd!') -Path 'OU=Users,DC=corp,DC=example,DC=com' -Confirm:$false
        $add = @(Get-TestCapturedRequests)[0]
        $values = @{}
        foreach ($attribute in $add.Attributes) {
            $values[$attribute.Name] = @($attribute.GetValues([string]))
        }
        $values['userAccountControl'] | Should -Be @('512')
        $values.ContainsKey('unicodePwd') | Should -BeTrue
        # Direct method call + indexing (no ForEach-Object stage: it would
        # enumerate the byte[] and yield loose bytes).
        $attribute = @($add.Attributes | Where-Object Name -eq 'unicodePwd')[0]
        $pwdBytes = @($attribute.GetValues([byte[]]))[0]
        [System.Text.Encoding]::Unicode.GetString($pwdBytes) | Should -Be '"P@ssw0rd!"'
    }

    It 'sends nothing under -WhatIf' {
        New-AdUser -Name 'Ghost' -Path 'OU=Users,DC=corp,DC=example,DC=com' -WhatIf
        @(Get-TestCapturedRequests).Count | Should -Be 0
    }

    It 'escapes special characters in the CN' {
        New-AdUser -Name 'Doe, John' -Path 'OU=Users,DC=corp,DC=example,DC=com' -Confirm:$false
        $add = @(Get-TestCapturedRequests)[0]
        $add.DistinguishedName | Should -Be 'CN=Doe\, John,OU=Users,DC=corp,DC=example,DC=com'
    }
}

Describe 'New-AdGroup / New-AdComputer / New-AdOrganizationalUnit' {
    BeforeEach {
        InModuleScope -ModuleName IdEntity {
            $script:IdEntityAdSessions.Clear()
            $script:IdEntityDefaultAdSessionKey = $null
        }
        New-TestCaptureMock
        $null = Connect-AdDirectory -Server 'dc01.corp.example.com' -AuthType Anonymous
        Clear-TestCapturedRequests
    }

    It 'computes groupType for a Security/Global group' {
        New-AdGroup -Name 'Lab Users' -GroupScope Global -GroupCategory Security -Confirm:$false
        $add = @(Get-TestCapturedRequests) | Where-Object { $_ -is [System.DirectoryServices.Protocols.AddRequest] } | Select-Object -Last 1
        $values = @{}
        foreach ($attribute in $add.Attributes) { $values[$attribute.Name] = @($attribute.GetValues([string])) }
        $add.DistinguishedName | Should -Be 'CN=Lab Users,DC=corp,DC=example,DC=com'
        $values['groupType'] | Should -Be @('-2147483646')   # 0x80000002
    }

    It 'computes groupType for a Distribution/Universal group' {
        New-AdGroup -Name 'Readers' -GroupScope Universal -GroupCategory Distribution -Confirm:$false
        $add = @(Get-TestCapturedRequests) | Where-Object { $_ -is [System.DirectoryServices.Protocols.AddRequest] } | Select-Object -Last 1
        $values = @{}
        foreach ($attribute in $add.Attributes) { $values[$attribute.Name] = @($attribute.GetValues([string])) }
        $values['groupType'] | Should -Be @('8')
    }

    It 'creates a computer with the $ suffix, 4096 flags, and a derived DNS host name' {
        New-AdComputer -Name 'PC1' -Confirm:$false
        $add = @(Get-TestCapturedRequests) | Where-Object { $_ -is [System.DirectoryServices.Protocols.AddRequest] } | Select-Object -Last 1
        $values = @{}
        foreach ($attribute in $add.Attributes) { $values[$attribute.Name] = @($attribute.GetValues([string])) }
        $add.DistinguishedName | Should -Be 'CN=PC1,DC=corp,DC=example,DC=com'
        $values['sAMAccountName'] | Should -Be @('PC1$')
        $values['userAccountControl'] | Should -Be @('4096')
        $values['dNSHostName'] | Should -Be @('PC1.corp.example.com')
    }

    It 'creates an organizational unit with the OU RDN prefix' {
        New-AdOrganizationalUnit -Name 'Lab' -Confirm:$false
        $add = @(Get-TestCapturedRequests) | Where-Object { $_ -is [System.DirectoryServices.Protocols.AddRequest] } | Select-Object -Last 1
        $add.DistinguishedName | Should -Be 'OU=Lab,DC=corp,DC=example,DC=com'
        (@($add.Attributes | Where-Object Name -eq 'objectClass')[0].GetValues([string])) | Should -Be @('organizationalUnit')
    }
}

Describe 'Set-AdAccountPassword' {
    BeforeEach {
        InModuleScope -ModuleName IdEntity {
            $script:IdEntityAdSessions.Clear()
            $script:IdEntityDefaultAdSessionKey = $null
        }
        New-TestCaptureMock
        $null = Connect-AdDirectory -Server 'dc01.corp.example.com' -AuthType Anonymous
        Clear-TestCapturedRequests
    }

    It 'writes a single unicodePwd Replace for an admin reset' {
        Set-AdAccountPassword -Identity jdoe -New (New-TestSecureString 'P@ssw0rd!') -Confirm:$false
        $modify = @(Get-TestCapturedRequests)[-1]
        $modify | Should -BeOfType [System.DirectoryServices.Protocols.ModifyRequest]
        $modify.DistinguishedName | Should -Be 'CN=John Doe,OU=Users,DC=corp,DC=example,DC=com'
        $modify.Modifications.Count | Should -Be 1
        $modification = $modify.Modifications[0]
        $modification.Name | Should -Be 'unicodePwd'
        "$($modification.Operation)" | Should -Be 'Replace'
        [System.Text.Encoding]::Unicode.GetString(@($modification.GetValues([byte[]]))[0]) | Should -Be '"P@ssw0rd!"'
    }

    It 'writes a Delete+Add pair for a self-change with -Old' {
        Set-AdAccountPassword -Identity jdoe -New (New-TestSecureString 'NewP@ss') -Old (New-TestSecureString 'OldP@ss') -Confirm:$false
        $modify = @(Get-TestCapturedRequests)[-1]
        $modify.Modifications.Count | Should -Be 2
        $modify.Modifications[0].Name | Should -Be 'unicodePwd'
        "$($modify.Modifications[0].Operation)" | Should -Be 'Delete'
        "$($modify.Modifications[1].Operation)" | Should -Be 'Add'
        [System.Text.Encoding]::Unicode.GetString(@($modify.Modifications[0].GetValues([byte[]]))[0]) | Should -Be '"OldP@ss"'
        [System.Text.Encoding]::Unicode.GetString(@($modify.Modifications[1].GetValues([byte[]]))[0]) | Should -Be '"NewP@ss"'
    }

    It 'refuses password operations over a cleartext simple-bind session' {
        # Recreate the session as Basic/None with the unencrypted acknowledgement.
        Disconnect-AdDirectory -All
        $credential = [pscredential]::new('CORP\admin', (New-TestSecureString 'pw'))
        $null = Connect-AdDirectory -Server 'dc01' -AuthType Basic -TlsMode None -Credential $credential -AllowUnencrypted
        Clear-TestCapturedRequests
        { Set-AdAccountPassword -Identity jdoe -New (New-TestSecureString 'x') -Confirm:$false } | Should -Throw -ErrorId 'IdEntityPasswordChannelNotSecure'
        @(Get-TestCapturedRequests) | Where-Object { $_ -is [System.DirectoryServices.Protocols.ModifyRequest] } | Should -BeNullOrEmpty
    }

    It 'sends nothing under -WhatIf' {
        Set-AdAccountPassword -Identity jdoe -New (New-TestSecureString 'x') -WhatIf
        @(Get-TestCapturedRequests) | Where-Object { $_ -is [System.DirectoryServices.Protocols.ModifyRequest] } | Should -BeNullOrEmpty
    }
}

Describe 'Enable / Disable / Unlock-AdAccount' {
    BeforeEach {
        InModuleScope -ModuleName IdEntity {
            $script:IdEntityAdSessions.Clear()
            $script:IdEntityDefaultAdSessionKey = $null
        }
        New-TestCaptureMock -ObjectAttributes @('userAccountControl', 'lockoutTime')
        $null = Connect-AdDirectory -Server 'dc01.corp.example.com' -AuthType Anonymous
        Clear-TestCapturedRequests
    }

    It 'enables by clearing the ACCOUNTDISABLE bit without clobbering other flags' {
        Enable-AdAccount -Identity jdoe -Confirm:$false
        $modify = @(Get-TestCapturedRequests) | Where-Object { $_ -is [System.DirectoryServices.Protocols.ModifyRequest] } | Select-Object -Last 1
        $modify.Modifications.Count | Should -Be 1
        $modification = $modify.Modifications[0]
        $modification.Name | Should -Be 'userAccountControl'
        "$($modification.Operation)" | Should -Be 'Replace'
        @($modification.GetValues([string]))[0] | Should -Be '512'   # 514 with bit 2 cleared
    }

    It 'disables by setting the ACCOUNTDISABLE bit' {
        # Fixture: an ENABLED account (512) so the disable path fires.
        New-TestCaptureMock -ObjectAttributes @('userAccountControl', 'lockoutTime') -UserAccountControl '512'
        Clear-TestCapturedRequests
        Disable-AdAccount -Identity jdoe -Confirm:$false
        $modify = @(Get-TestCapturedRequests) | Where-Object { $_ -is [System.DirectoryServices.Protocols.ModifyRequest] } | Select-Object -Last 1
        @($modify.Modifications[0].GetValues([string]))[0] | Should -Be '514'
    }

    It 'unlocks with lockoutTime = 0' {
        Unlock-AdAccount -Identity jdoe -Confirm:$false
        $modify = @(Get-TestCapturedRequests) | Where-Object { $_ -is [System.DirectoryServices.Protocols.ModifyRequest] } | Select-Object -Last 1
        $modify.Modifications[0].Name | Should -Be 'lockoutTime'
        @($modify.Modifications[0].GetValues([string]))[0] | Should -Be '0'
    }

    It 'sends nothing under -WhatIf' {
        Enable-AdAccount -Identity jdoe -WhatIf
        @(Get-TestCapturedRequests) | Where-Object { $_ -is [System.DirectoryServices.Protocols.ModifyRequest] } | Should -BeNullOrEmpty
    }
}

Describe 'Set-AdUser / Set-AdObject attribute operations' {
    BeforeEach {
        InModuleScope -ModuleName IdEntity {
            $script:IdEntityAdSessions.Clear()
            $script:IdEntityDefaultAdSessionKey = $null
        }
        New-TestCaptureMock
        $null = Connect-AdDirectory -Server 'dc01.corp.example.com' -AuthType Anonymous
        Clear-TestCapturedRequests
    }

    It 'merges -Replace, -Add, -Remove, and -Clear into one ModifyRequest' {
        Set-AdUser -Identity jdoe -Replace @{ mail = 'jdoe@corp.example.com' } -Add @{ description = 'x' } -Remove @{ memberOf = 'CN=g,DC=x' } -Clear @('title') -Confirm:$false
        $modify = @(Get-TestCapturedRequests) | Where-Object { $_ -is [System.DirectoryServices.Protocols.ModifyRequest] } | Select-Object -Last 1
        $ops = @{}
        foreach ($modification in $modify.Modifications) {
            $ops["{0}:{1}" -f $modification.Name, $modification.Operation] = $true
        }
        $ops.ContainsKey('mail:Replace') | Should -BeTrue
        $ops.ContainsKey('description:Add') | Should -BeTrue
        $ops.ContainsKey('memberOf:Delete') | Should -BeTrue
        $ops.ContainsKey('title:Delete') | Should -BeTrue
    }

    It 'applies convenience parameters as Replace operations' {
        Set-AdUser -Identity jdoe -EmailAddress 'jdoe@corp.example.com' -Department 'IT' -Confirm:$false
        $modify = @(Get-TestCapturedRequests) | Where-Object { $_ -is [System.DirectoryServices.Protocols.ModifyRequest] } | Select-Object -Last 1
        $names = @($modify.Modifications | ForEach-Object { $_.Name })
        $names | Should -Contain 'mail'
        $names | Should -Contain 'department'
    }

    It 'does nothing when no operations are requested' {
        Set-AdUser -Identity jdoe -Confirm:$false
        @(Get-TestCapturedRequests) | Where-Object { $_ -is [System.DirectoryServices.Protocols.ModifyRequest] } | Should -BeNullOrEmpty
    }

    It 'supports Set-AdObject with raw attribute operations' {
        Set-AdObject -Identity 'CN=printer1,DC=corp,DC=example,DC=com' -Replace @{ location = '2nd floor' } -Confirm:$false
        $modify = @(Get-TestCapturedRequests) | Where-Object { $_ -is [System.DirectoryServices.Protocols.ModifyRequest] } | Select-Object -Last 1
        $modify.DistinguishedName | Should -Be 'CN=printer1,DC=corp,DC=example,DC=com'
        @($modify.Modifications | Where-Object Name -eq 'location' | ForEach-Object { @($_.GetValues([string]))[0] }) | Should -Be @('2nd floor')
    }
}

Describe 'Add / Remove-AdGroupMember' {
    BeforeEach {
        InModuleScope -ModuleName IdEntity {
            $script:IdEntityAdSessions.Clear()
            $script:IdEntityDefaultAdSessionKey = $null
        }
        New-TestCaptureMock -ObjectDn 'CN=Lab Users,DC=corp,DC=example,DC=com'
        $null = Connect-AdDirectory -Server 'dc01.corp.example.com' -AuthType Anonymous
        Clear-TestCapturedRequests
    }

    It 'resolves member identities and writes a single member Add' {
        Add-AdGroupMember -Identity 'Lab Users' -Members 'CN=John Doe,OU=Users,DC=corp,DC=example,DC=com' -Confirm:$false
        $modify = @(Get-TestCapturedRequests) | Where-Object { $_ -is [System.DirectoryServices.Protocols.ModifyRequest] } | Select-Object -Last 1
        $modify.DistinguishedName | Should -Be 'CN=Lab Users,DC=corp,DC=example,DC=com'
        $modification = $modify.Modifications[0]
        $modification.Name | Should -Be 'member'
        "$($modification.Operation)" | Should -Be 'Add'
        @($modification.GetValues([string])) | Should -Be @('CN=John Doe,OU=Users,DC=corp,DC=example,DC=com')
    }

    It 'writes a member Delete for Remove-AdGroupMember' {
        Remove-AdGroupMember -Identity 'Lab Users' -Members 'CN=John Doe,OU=Users,DC=corp,DC=example,DC=com' -Confirm:$false
        $modify = @(Get-TestCapturedRequests) | Where-Object { $_ -is [System.DirectoryServices.Protocols.ModifyRequest] } | Select-Object -Last 1
        "$($modify.Modifications[0].Operation)" | Should -Be 'Delete'
        @($modify.Modifications[0].GetValues([string])) | Should -Be @('CN=John Doe,OU=Users,DC=corp,DC=example,DC=com')
    }
}

Describe 'Move / Rename-AdObject' {
    BeforeEach {
        InModuleScope -ModuleName IdEntity {
            $script:IdEntityAdSessions.Clear()
            $script:IdEntityDefaultAdSessionKey = $null
        }
        New-TestCaptureMock -ObjectDn 'CN=PC1,OU=Old,DC=corp,DC=example,DC=com'
        $null = Connect-AdDirectory -Server 'dc01.corp.example.com' -AuthType Anonymous
        Clear-TestCapturedRequests
    }

    It 'reparents without changing the RDN' {
        Move-AdObject -Identity 'CN=PC1,OU=Old,DC=corp,DC=example,DC=com' -TargetPath 'OU=New,DC=corp,DC=example,DC=com' -Confirm:$false
        $move = @(Get-TestCapturedRequests) | Where-Object { $_ -is [System.DirectoryServices.Protocols.ModifyDNRequest] } | Select-Object -Last 1
        $move.DistinguishedName | Should -Be 'CN=PC1,OU=Old,DC=corp,DC=example,DC=com'
        $move.NewParentDistinguishedName | Should -Be 'OU=New,DC=corp,DC=example,DC=com'
        $move.NewName | Should -Be 'CN=PC1'
        # Samba AD refuses DeleteOldRdn = $false on a move ("Old RDN must be deleted")
        $move.DeleteOldRdn | Should -BeTrue
    }

    It 'renames keeping the RDN attribute prefix and removing the old value' {
        Rename-AdObject -Identity 'CN=PC1,OU=Old,DC=corp,DC=example,DC=com' -NewName 'LAPTOP-1' -Confirm:$false
        $move = @(Get-TestCapturedRequests) | Where-Object { $_ -is [System.DirectoryServices.Protocols.ModifyDNRequest] } | Select-Object -Last 1
        $move.NewName | Should -Be 'CN=LAPTOP-1'
        $move.NewParentDistinguishedName | Should -Be 'OU=Old,DC=corp,DC=example,DC=com'
        $move.DeleteOldRdn | Should -BeTrue
    }
}

Describe 'Remove-Ad* (tree-delete control)' {
    BeforeEach {
        InModuleScope -ModuleName IdEntity {
            $script:IdEntityAdSessions.Clear()
            $script:IdEntityDefaultAdSessionKey = $null
        }
        New-TestCaptureMock -ObjectDn 'OU=Lab,DC=corp,DC=example,DC=com'
        $null = Connect-AdDirectory -Server 'dc01.corp.example.com' -AuthType Anonymous
        Clear-TestCapturedRequests
    }

    It 'adds the tree-delete control for Remove-AdOrganizationalUnit -Recursive' {
        Remove-AdOrganizationalUnit -Identity 'OU=Lab,DC=corp,DC=example,DC=com' -Recursive -Confirm:$false
        $delete = @(Get-TestCapturedRequests) | Where-Object { $_ -is [System.DirectoryServices.Protocols.DeleteRequest] } | Select-Object -Last 1
        $delete.DistinguishedName | Should -Be 'OU=Lab,DC=corp,DC=example,DC=com'
        $controls = @($delete.Controls | Where-Object { $_.Type -eq '1.2.840.113556.1.4.805' })
        $controls.Count | Should -Be 1
        $controls[0].IsCritical | Should -BeTrue
    }

    It 'omits the control without -Recursive' {
        Remove-AdOrganizationalUnit -Identity 'OU=Lab,DC=corp,DC=example,DC=com' -Confirm:$false
        $delete = @(Get-TestCapturedRequests) | Where-Object { $_ -is [System.DirectoryServices.Protocols.DeleteRequest] } | Select-Object -Last 1
        @($delete.Controls | Where-Object { $_.Type -eq '1.2.840.113556.1.4.805' }).Count | Should -Be 0
    }

    It 'sends nothing under -WhatIf' {
        Remove-AdOrganizationalUnit -Identity 'OU=Lab,DC=corp,DC=example,DC=com' -Recursive -WhatIf
        @(Get-TestCapturedRequests) | Where-Object { $_ -is [System.DirectoryServices.Protocols.DeleteRequest] } | Should -BeNullOrEmpty
    }

    It 'removes a user via Remove-AdUser' {
        New-TestCaptureMock -ObjectDn 'CN=John Doe,OU=Users,DC=corp,DC=example,DC=com' -ObjectAttributes @()
        Clear-TestCapturedRequests
        Remove-AdUser -Identity jdoe -Confirm:$false
        $delete = @(Get-TestCapturedRequests) | Where-Object { $_ -is [System.DirectoryServices.Protocols.DeleteRequest] } | Select-Object -Last 1
        $delete.DistinguishedName | Should -Be 'CN=John Doe,OU=Users,DC=corp,DC=example,DC=com'
    }
}
