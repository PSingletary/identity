#Requires -Version 7.4
<#
.SYNOPSIS
    Modifies an Active Directory user.

.DESCRIPTION
    Mirrors the RSAT Set-ADUser attribute-operation parameters:

      -Add @{attr = value(s)}      add values (fails if they already exist)
      -Replace @{attr = value(s)}  overwrite values
      -Remove @{attr = value(s)}   delete the listed values
      -Clear @(attr, ...)           delete entire attributes

    plus common convenience parameters (each only applied when given).

.EXAMPLE
    Set-AdUser -Identity jdoe -EmailAddress 'jdoe@corp.example.com' -Replace @{ description = 'Lab user' }
#>
function Set-AdUser {
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Identity,
        [hashtable]$Add,
        [hashtable]$Replace,
        [hashtable]$Remove,
        [string[]]$Clear,
        [string]$GivenName,
        [string]$Surname,
        [string]$DisplayName,
        [string]$Description,
        [string]$EmailAddress,
        [string]$UserPrincipalName,
        [string]$Department,
        [string]$Title,
        [string]$Manager,
        [string]$City,
        [string]$State,
        [string]$StreetAddress,
        [string]$PostalCode,
        [string]$OfficePhone,
        [string]$MobilePhone,
        [string]$HomePage,
        [object]$Session
    )
    process {
        $activeSession = Get-IdEntityActiveSession -Session $Session
        $entry = Get-IdEntityAdObjectDn -Session $activeSession -Identity $Identity -ClassFilter 'user'
        $dn = [string]$entry.DistinguishedName

        $modifications = [System.Collections.Generic.List[object]]::new()
        if ($Add) {
            foreach ($entry_ in $Add.GetEnumerator()) {
                $modifications.Add((ConvertTo-IdEntityLdapModification -Name ([string]$entry_.Key) -Operation 'Add' -Values @($entry_.Value)))
            }
        }
        if ($Replace) {
            foreach ($entry_ in $Replace.GetEnumerator()) {
                $modifications.Add((ConvertTo-IdEntityLdapModification -Name ([string]$entry_.Key) -Operation 'Replace' -Values @($entry_.Value)))
            }
        }
        if ($Remove) {
            foreach ($entry_ in $Remove.GetEnumerator()) {
                $modifications.Add((ConvertTo-IdEntityLdapModification -Name ([string]$entry_.Key) -Operation 'Delete' -Values @($entry_.Value)))
            }
        }
        foreach ($attributeName in $Clear) {
            $modifications.Add((ConvertTo-IdEntityLdapModification -Name $attributeName -Operation 'Delete' -Values @()))
        }
        foreach ($pair in @(
                @{ Param = 'GivenName'; Name = 'givenName'; Value = $GivenName },
                @{ Param = 'Surname'; Name = 'sn'; Value = $Surname },
                @{ Param = 'DisplayName'; Name = 'displayName'; Value = $DisplayName },
                @{ Param = 'Description'; Name = 'description'; Value = $Description },
                @{ Param = 'EmailAddress'; Name = 'mail'; Value = $EmailAddress },
                @{ Param = 'UserPrincipalName'; Name = 'userPrincipalName'; Value = $UserPrincipalName },
                @{ Param = 'Department'; Name = 'department'; Value = $Department },
                @{ Param = 'Title'; Name = 'title'; Value = $Title },
                @{ Param = 'Manager'; Name = 'manager'; Value = $Manager },
                @{ Param = 'City'; Name = 'l'; Value = $City },
                @{ Param = 'State'; Name = 'st'; Value = $State },
                @{ Param = 'StreetAddress'; Name = 'streetAddress'; Value = $StreetAddress },
                @{ Param = 'PostalCode'; Name = 'postalCode'; Value = $PostalCode },
                @{ Param = 'OfficePhone'; Name = 'telephoneNumber'; Value = $OfficePhone },
                @{ Param = 'MobilePhone'; Name = 'mobile'; Value = $MobilePhone },
                @{ Param = 'HomePage'; Name = 'wWWHomePage'; Value = $HomePage }
            )) {
            if ($PSBoundParameters.ContainsKey($pair.Param) -and $null -ne $pair.Value) {
                $modifications.Add((ConvertTo-IdEntityLdapModification -Name $pair.Name -Operation 'Replace' -Values @($pair.Value)))
            }
        }

        if ($modifications.Count -eq 0) {
            Write-Verbose 'Set-AdUser: no modifications requested.'
            return
        }
        if (-not $PSCmdlet.ShouldProcess($dn, "modify AD user ($($modifications.Count) attribute operation(s))")) { return }
        Invoke-IdEntityLdapModify -Session $activeSession -DistinguishedName $dn -Modifications $modifications.ToArray()
    }
}
