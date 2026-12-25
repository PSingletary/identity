#Requires -Version 7.4
<#
.SYNOPSIS
    Gets one or more Active Directory users.

.DESCRIPTION
    Semantics mirror the RSAT Get-ADUser cmdlet:

      -Identity  sAMAccountName, distinguished name, GUID, or SID.
      -Filter    RSAT-style filter ('Name -like "j*" -and Enabled -eq $true').
      -LdapFilter  raw RFC 4515 filter.
      -Properties  extra attributes to fetch ('*' or comma-separated lists
                   work); defaults: DistinguishedName, Enabled, GivenName,
                   Name, ObjectClass, ObjectGUID, SamAccountName, SID,
                   Surname, UserPrincipalName.

    Requires an active Connect-AdDirectory session (-Session to pick one).

.EXAMPLE
    Get-AdUser -Identity jdoe -Properties memberOf,lastLogonTimestamp

.EXAMPLE
    Get-AdUser -Filter "Enabled -eq `$true -and PasswordNeverExpires -eq `$false"
#>
function Get-AdUser {
    [CmdletBinding()]
    [OutputType('IdEntity.AdUser')]
    param(
        [Parameter(Position = 0)]
        [string]$Identity,
        [string]$Filter,
        [string]$LdapFilter,
        [string[]]$Properties,
        [string]$SearchBase,
        [ValidateSet('Base', 'OneLevel', 'Subtree')]
        [string]$SearchScope = 'Subtree',
        [int]$ResultSetSize = 0,
        [object]$Session
    )
    process {
        Get-IdEntityAdObject -ObjectType 'IdEntity.AdUser' -ObjectClassFilter 'user' -NameAttribute 'sAMAccountName' `
            -DefaultProperties @('DistinguishedName', 'Enabled', 'GivenName', 'Name', 'ObjectClass', 'ObjectGUID', 'SamAccountName', 'ObjectSID', 'Surname', 'UserPrincipalName') `
            -MandatoryAttributes @('userAccountControl') `
            -Identity $Identity -Filter $Filter -LdapFilter $LdapFilter -Properties $Properties `
            -SearchBase $SearchBase -SearchScope $SearchScope -ResultSetSize $ResultSetSize -Session $Session
    }
}
