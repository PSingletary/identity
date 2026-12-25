#Requires -Version 7.4
<#
.SYNOPSIS
    Gets one or more Active Directory organizational units.

.DESCRIPTION
    Semantics mirror the RSAT Get-ADOrganizationalUnit cmdlet; -Identity is
    the OU name, distinguished name, or GUID. Defaults: DistinguishedName,
    Name, ObjectClass, ObjectGUID, Description, ManagedBy.

.EXAMPLE
    Get-AdOrganizationalUnit -Filter "Name -like 'Lab*'"
#>
function Get-AdOrganizationalUnit {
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
        Get-IdEntityAdObject -ObjectType 'IdEntity.AdOrganizationalUnit' -ObjectClassFilter 'organizationalUnit' -NameAttribute 'name' `
            -DefaultProperties @('DistinguishedName', 'Name', 'ObjectClass', 'ObjectGUID', 'Description', 'ManagedBy') `
            -MandatoryAttributes @() `
            -Identity $Identity -Filter $Filter -LdapFilter $LdapFilter -Properties $Properties `
            -SearchBase $SearchBase -SearchScope $SearchScope -ResultSetSize $ResultSetSize -Session $Session
    }
}
