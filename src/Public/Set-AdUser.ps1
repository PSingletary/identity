#Requires -Version 7.4

function Set-AdUser {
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

.PARAMETER Identity
    The AD object this command acts on: a group for the group cmdlets, the
    account for the user/computer cmdlets. Accepts a Distinguished Name,
    object GUID, SID, or sAMAccountName, resolved the same way as the RSAT
    ActiveDirectory module.
.PARAMETER Add
    Hashtable of multi-valued attributes whose values are appended.
.PARAMETER Replace
    Hashtable of attributes whose values are overwritten (also used for
    single-valued attributes).
.PARAMETER Remove
    Hashtable of multi-valued attributes whose values are removed.
.PARAMETER Clear
    List of attribute names to clear (unset) on the object.
.PARAMETER GivenName
    The value written to the givenName attribute.
.PARAMETER Surname
    The value written to the sn attribute.
.PARAMETER DisplayName
    The value written to the displayName attribute.
.PARAMETER Description
    The value written to the description attribute.
.PARAMETER EmailAddress
    The value written to the mail attribute.
.PARAMETER UserPrincipalName
    The value written to the userPrincipalName attribute.
.PARAMETER Department
    The value written to the department attribute.
.PARAMETER Title
    The value written to the title attribute.
.PARAMETER Manager
    The user's manager, written to the manager attribute. Accepts the same
    identity forms as -Identity.
.PARAMETER City
    The value written to the l attribute.
.PARAMETER State
    The value written to the st attribute.
.PARAMETER StreetAddress
    The value written to the streetAddress attribute.
.PARAMETER PostalCode
    The value written to the postalCode attribute.
.PARAMETER OfficePhone
    The value written to the telephoneNumber attribute.
.PARAMETER MobilePhone
    The value written to the mobile attribute.
.PARAMETER HomePage
    The value written to the wWWHomePage attribute.
.PARAMETER Session
    The IdEntity AD session to run against. Omit to use the current default
    session (see Connect-AdDirectory).
.EXAMPLE
    Set-AdUser -Identity jdoe -EmailAddress 'jdoe@corp.example.com' -Replace @{ description = 'Lab user' }
#>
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
