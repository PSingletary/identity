#Requires -Version 7.4
<#
.SYNOPSIS
    Gets one or more Active Directory objects (any class).

.DESCRIPTION
    Semantics mirror the RSAT Get-ADObject cmdlet; -Identity is a name,
    distinguished name, GUID, or SID; without an object-class restriction the
    output type is IdEntity.AdObject with all fetched attributes decoded.

.EXAMPLE
    Get-AdObject -LdapFilter '(description=printer*)' -Properties description,location
#>
function Get-AdObject {
    [CmdletBinding()]
    [OutputType('IdEntity.AdObject')]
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
        Get-IdEntityAdObject -ObjectType 'IdEntity.AdObject' -ObjectClassFilter '' -NameAttribute 'name' `
            -DefaultProperties @('DistinguishedName', 'Name', 'ObjectClass', 'ObjectGUID') `
            -MandatoryAttributes @() `
            -Identity $Identity -Filter $Filter -LdapFilter $LdapFilter -Properties $Properties `
            -SearchBase $SearchBase -SearchScope $SearchScope -ResultSetSize $ResultSetSize -Session $Session
    }
}
