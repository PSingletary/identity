#Requires -Version 7.4

function Get-AdOrganizationalUnit {
<#
.SYNOPSIS
    Gets one or more Active Directory organizational units.

.DESCRIPTION
    Semantics mirror the RSAT Get-ADOrganizationalUnit cmdlet; -Identity is
    the OU name, distinguished name, or GUID. Defaults: DistinguishedName,
    Name, ObjectClass, ObjectGUID, Description, ManagedBy.

    -Filter and -LdapFilter searches are always restricted to organizational
    unit objects: (objectCategory=organizationalUnit) is ANDed into the
    filter. -Identity lookups keep the plain name/DN/GUID filter shape.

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
    Get-AdOrganizationalUnit -Filter "Name -like 'Lab*'"
#>
    [CmdletBinding()]
    [OutputType('IdEntity.AdOrganizationalUnit')]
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
        Get-IdEntityAdObject -ObjectType 'IdEntity.AdOrganizationalUnit' -ObjectClassFilter 'organizationalUnit' -ObjectCategoryFilter 'organizationalUnit' -NameAttribute 'name' `
            -DefaultProperties @('DistinguishedName', 'Name', 'ObjectClass', 'ObjectGUID', 'Description', 'ManagedBy') `
            -MandatoryAttributes @() `
            -Identity $Identity -Filter $Filter -LdapFilter $LdapFilter -Properties $Properties `
            -SearchBase $SearchBase -SearchScope $SearchScope -ResultSetSize $ResultSetSize -Session $Session
    }
}
