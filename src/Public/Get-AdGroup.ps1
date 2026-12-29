#Requires -Version 7.4

function Get-AdGroup {
<#
.SYNOPSIS
    Gets one or more Active Directory groups.

.DESCRIPTION
    Semantics mirror the RSAT Get-ADGroup cmdlet; defaults: DistinguishedName,
    Name, GroupCategory, GroupScope, ObjectClass, ObjectGUID, SamAccountName,
    ObjectSID (GroupCategory/GroupScope are computed from groupType).

    -Filter and -LdapFilter searches are always restricted to group objects:
    (objectCategory=group) is ANDed into the filter. -Identity lookups keep
    the plain name/DN/GUID/SID filter shape.

.PARAMETER Identity
    The AD object this command acts on: a group for the group cmdlets, the
    account for the user/computer cmdlets. Accepts a Distinguished Name,
    object GUID, SID, or sAMAccountName, resolved the same way as the RSAT
    ActiveDirectory module.
.PARAMETER Filter
    RSAT-style PowerShell filter string, for example {(Enabled -eq $true)
    -and (DisplayName -like 'Lab*')}. Translated to an LDAP filter before
    being sent to the server.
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
    Get-AdGroup -Identity 'Domain Admins'

.EXAMPLE
    Get-AdGroup -Filter "Name -like 'svc-*'" -Properties member
#>
    [CmdletBinding()]
    [OutputType('IdEntity.AdGroup')]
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
        Get-IdEntityAdObject -ObjectType 'IdEntity.AdGroup' -ObjectClassFilter 'group' -ObjectCategoryFilter 'group' -NameAttribute 'sAMAccountName' `
            -DefaultProperties @('DistinguishedName', 'GroupCategory', 'GroupScope', 'Name', 'ObjectClass', 'ObjectGUID', 'SamAccountName', 'ObjectSID') `
            -MandatoryAttributes @('groupType') `
            -Identity $Identity -Filter $Filter -LdapFilter $LdapFilter -Properties $Properties `
            -SearchBase $SearchBase -SearchScope $SearchScope -ResultSetSize $ResultSetSize -Session $Session
    }
}
