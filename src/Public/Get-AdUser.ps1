#Requires -Version 7.4

function Get-AdUser {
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

    -Filter and -LdapFilter searches are always restricted to user objects:
    (&(objectCategory=person)(objectClass=user)) is ANDed into the filter, so
    computer accounts (whose objectClass chain includes user) are never
    returned. -Identity lookups keep the plain name/DN/GUID/SID filter shape.

.PARAMETER Identity
    The AD object this command acts on: a group for the group cmdlets, the
    account for the user/computer cmdlets. Accepts a Distinguished Name,
    object GUID, SID, or sAMAccountName, resolved the same way as the RSAT
    ActiveDirectory module.
.PARAMETER Filter
    RSAT-style PowerShell filter string, for example {(Enabled -eq $true)
    -and (DisplayName -like 'Lab*')}. Translated to an LDAP filter before
    being sent to the server. Searches are restricted to user objects:
    (&(objectCategory=person)(objectClass=user)) is ANDed into the filter.
.PARAMETER LdapFilter
    Native LDAP filter used as-is against the directory, for example
    '(objectCategory=person)'.
.PARAMETER Properties
    Additional LDAP attribute names to fetch and expose on the returned
    objects.
.PARAMETER SearchBase
    The Distinguished Name of the OU or container to search under.
.PARAMETER SearchScope
    How deep to search from SearchBase: Base, OneLevel, or Subtree.
.PARAMETER ResultSetSize
    Maximum number of objects to return (0 = unlimited). When more objects
    match than this limit, the search stops at the limit and a warning is
    written.
.PARAMETER Session
    The IdEntity AD session to run against. Omit to use the current default
    session (see Connect-AdDirectory).
.EXAMPLE
    Get-AdUser -Identity jdoe -Properties memberOf,lastLogonTimestamp

.EXAMPLE
    Get-AdUser -Filter "Enabled -eq `$true -and PasswordNeverExpires -eq `$false"
#>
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
        Get-IdEntityAdObject -ObjectType 'IdEntity.AdUser' -ObjectClassFilter 'user' -ObjectCategoryFilter 'person' -NameAttribute 'sAMAccountName' `
            -DefaultProperties @('DistinguishedName', 'Enabled', 'GivenName', 'Name', 'ObjectClass', 'ObjectGUID', 'SamAccountName', 'ObjectSID', 'Surname', 'UserPrincipalName') `
            -MandatoryAttributes @('userAccountControl') `
            -Identity $Identity -Filter $Filter -LdapFilter $LdapFilter -Properties $Properties `
            -SearchBase $SearchBase -SearchScope $SearchScope -ResultSetSize $ResultSetSize -Session $Session
    }
}
