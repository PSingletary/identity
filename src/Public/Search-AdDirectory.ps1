#Requires -Version 7.4

function Search-AdDirectory {
<#
.SYNOPSIS
    Generic paged LDAP search against the connected domain controller.

.DESCRIPTION
    The raw escape hatch behind the Get-Ad* cmdlets: any RFC 4515 filter, any
    base, any scope. Entries are decoded into IdEntity.AdObject output with
    the object's class inferred for the PSTypeName. The filter is sent as
    given - no objectClass/objectCategory restriction is ANDed in (unlike the
    typed Get-Ad* cmdlets), so class selection is the caller's job.

.PARAMETER LdapFilter
    Native LDAP filter used as-is against the directory, for example
    '(objectCategory=person)'.
.PARAMETER SearchBase
    The Distinguished Name of the OU or container to search under.
.PARAMETER SearchScope
    How deep to search from SearchBase: Base, OneLevel, or Subtree.
.PARAMETER Properties
    Additional LDAP attribute names to fetch and expose on the returned
    objects.
.PARAMETER ResultSetSize
    Maximum number of objects to return (0 = unlimited). When more objects
    match than this limit, the search stops at the limit and a warning is
    written.
.PARAMETER Session
    The IdEntity AD session to run against. Omit to use the current default
    session (see Connect-AdDirectory).
.EXAMPLE
    Search-AdDirectory -LdapFilter '(&(objectClass=user)(!(userAccountControl:1.2.840.113556.1.4.803:=2)))' -Properties mail
#>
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
