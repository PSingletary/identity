#Requires -Version 7.4
<#
.SYNOPSIS
    Gets one or more Active Directory computer accounts.

.DESCRIPTION
    Semantics mirror the RSAT Get-ADComputer cmdlet; defaults:
    DistinguishedName, DNSHostName, Enabled, Name, ObjectClass, ObjectGUID,
    SamAccountName, ObjectSID.

.EXAMPLE
    Get-AdComputer -Filter "OperatingSystem -like 'Windows Server*'"
#>
function Get-AdComputer {
    [CmdletBinding()]
    [OutputType('IdEntity.AdComputer')]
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
        Get-IdEntityAdObject -ObjectType 'IdEntity.AdComputer' -ObjectClassFilter 'computer' -NameAttribute 'sAMAccountName' `
            -DefaultProperties @('DistinguishedName', 'DNSHostName', 'Enabled', 'Name', 'ObjectClass', 'ObjectGUID', 'SamAccountName', 'ObjectSID') `
            -MandatoryAttributes @('userAccountControl') `
            -Identity $Identity -Filter $Filter -LdapFilter $LdapFilter -Properties $Properties `
            -SearchBase $SearchBase -SearchScope $SearchScope -ResultSetSize $ResultSetSize -Session $Session
    }
}
