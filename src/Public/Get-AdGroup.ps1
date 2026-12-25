#Requires -Version 7.4
<#
.SYNOPSIS
    Gets one or more Active Directory groups.

.DESCRIPTION
    Semantics mirror the RSAT Get-ADGroup cmdlet; defaults: DistinguishedName,
    Name, GroupCategory, GroupScope, ObjectClass, ObjectGUID, SamAccountName,
    ObjectSID (GroupCategory/GroupScope are computed from groupType).

.EXAMPLE
    Get-AdGroup -Identity 'Domain Admins'

.EXAMPLE
    Get-AdGroup -Filter "Name -like 'svc-*'" -Properties member
#>
function Get-AdGroup {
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
        Get-IdEntityAdObject -ObjectType 'IdEntity.AdGroup' -ObjectClassFilter 'group' -NameAttribute 'sAMAccountName' `
            -DefaultProperties @('DistinguishedName', 'GroupCategory', 'GroupScope', 'Name', 'ObjectClass', 'ObjectGUID', 'SamAccountName', 'ObjectSID') `
            -MandatoryAttributes @('groupType') `
            -Identity $Identity -Filter $Filter -LdapFilter $LdapFilter -Properties $Properties `
            -SearchBase $SearchBase -SearchScope $SearchScope -ResultSetSize $ResultSetSize -Session $Session
    }
}
