#Requires -Version 7.4
<#
.SYNOPSIS
    Generic paged LDAP search against the connected domain controller.

.DESCRIPTION
    The raw escape hatch behind the Get-Ad* cmdlets: any RFC 4515 filter, any
    base, any scope. Entries are decoded into IdEntity.AdObject output with
    the object's class inferred for the PSTypeName.

.EXAMPLE
    Search-AdDirectory -LdapFilter '(&(objectClass=user)(!(userAccountControl:1.2.840.113556.1.4.803:=2)))' -Properties mail
#>
function Search-AdDirectory {
    [CmdletBinding()]
    [OutputType('IdEntity.AdObject', 'IdEntity.AdUser', 'IdEntity.AdGroup', 'IdEntity.AdComputer')]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$LdapFilter,
        [string]$SearchBase,
        [ValidateSet('Base', 'OneLevel', 'Subtree')]
        [string]$SearchScope = 'Subtree',
        [string[]]$Properties,
        [int]$ResultSetSize = 0,
        [object]$Session
    )
    process {
        $activeSession = Get-IdEntityActiveSession -Session $Session
        $base = $SearchBase
        if (-not $base) {
            $base = Get-IdEntityDefaultNamingContext -Session $activeSession
        }
        $attributes = $null
        if ($Properties) {
            $requested = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
            $fetchAll = $false
            foreach ($propertyGroup in $Properties) {
                foreach ($piece in ($propertyGroup -split ',')) {
                    $piece = $piece.Trim()
                    if ($piece -eq '*') { $fetchAll = $true }
                    if ($piece) { [void]$requested.Add($piece) }
                }
            }
            if (-not $fetchAll) {
                foreach ($name in @('name', 'sAMAccountName', 'objectClass', 'objectGuid', 'objectSid', 'userAccountControl', 'groupType')) {
                    [void]$requested.Add($name)
                }
                $attributes = @($requested)
            }
        }
        $entries = Invoke-IdEntityLdapSearch -Session $activeSession -Base $base -Filter $LdapFilter -Scope $SearchScope -Attributes $attributes -PageSize $activeSession.Options.PageSize -SizeLimit $ResultSetSize
        foreach ($entry in $entries) {
            Write-Output (ConvertFrom-AdSearchResultEntry -Entry $entry -PSTypeName 'IdEntity.AdObject' -InferTypeFromObjectClass)
        }
    }
}
