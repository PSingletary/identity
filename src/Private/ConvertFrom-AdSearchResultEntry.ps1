#Requires -Version 7.4

function ConvertFrom-AdSearchResultEntry {
<#
.SYNOPSIS
    Projects a SearchResultEntry into a PowerShell object whose properties
    are the decoded LDAP attributes, matching classic AD cmdlet output.

.DESCRIPTION
    - Every returned attribute is decoded (ConvertFrom-AdLdapAttributeValue).
    - Computed properties: Enabled (userAccountControl bit 2), GroupCategory /
      GroupScope (groupType), LockedOut (lockoutTime).
    - -EnsureProperties lists properties that must exist on the object even
      when the server did not return them (set to $null, RSAT-style).
    - -InferTypeFromObjectClass stamps the PSTypeName from objectClass
      (user -> IdEntity.AdUser, group -> IdEntity.AdGroup, computer ->
      IdEntity.AdComputer, else IdEntity.AdObject); used by Get-AdGroupMember
      and Search-AdDirectory. Without it, -PSTypeName is used as given.
    - Properties are collected into an OrderedDictionary and converted once
      with [pscustomobject] - per Microsoft's scripting-performance
      guidance this is far cheaper than per-property Add-Member on the
      hot path (it runs for every attribute of every search result).
#>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object]$Entry,
        [Parameter()]
        [string]$PSTypeName = 'IdEntity.AdObject',
        [switch]$InferTypeFromObjectClass,
        [string[]]$EnsureProperties = @()
    )
    process {
        $typeName = $PSTypeName
        $objectClass = $null
        $userAccountControl = $null
        $groupType = $null
        $lockoutTime = $null

        $properties = [ordered]@{
            DistinguishedName = [string]$Entry.DistinguishedName
        }
        $classValues = [System.Collections.Generic.List[string]]::new()
        foreach ($attribute in @(Get-IdEntityEntryAttributeList -Entry $Entry)) {
            $rawValues = $null
            try {
                $rawValues = @($attribute.GetValues([byte[]]))
            }
            catch {
                $rawValues = @($attribute.GetValues([string]))
            }
            if ($attribute.Name -ieq 'objectClass') {
                # RSAT semantics: ObjectClass is the LEAF class (e.g. 'user'),
                # not the full top-down class list.
                foreach ($classValue in $rawValues) {
                    $text = if ($classValue -is [byte[]]) { [System.Text.Encoding]::UTF8.GetString($classValue) } else { "$classValue" }
                    $classValues.Add($text)
                }
                $objectClass = $classValues[$classValues.Count - 1]
                $properties['objectClass'] = $objectClass
                continue
            }
            $decoded = ConvertFrom-AdLdapAttributeValue -Name $attribute.Name -Values $rawValues
            $properties[$attribute.Name] = $decoded
            switch ($attribute.Name.ToLowerInvariant()) {
                'useraccountcontrol' { $userAccountControl = $decoded }
                'grouptype' { $groupType = $decoded }
                'lockouttime' { $lockoutTime = $decoded }
            }
        }

        # Computed properties (RSAT ActiveDirectory semantics).
        if ($null -ne $userAccountControl) {
            $properties['Enabled'] = (($userAccountControl -band 2) -eq 0)
        }
        if ($null -ne $lockoutTime) {
            $properties['LockedOut'] = (($lockoutTime -as [long]) -gt 0)
        }
        if ($null -ne $groupType) {
            $isSecurity = ($groupType -band 0x80000000) -ne 0
            $properties['GroupCategory'] = if ($isSecurity) { 'Security' } else { 'Distribution' }
            $properties['GroupScope'] = if (($groupType -band 2) -ne 0) { 'Global' }
            elseif (($groupType -band 4) -ne 0) { 'DomainLocal' }
            elseif (($groupType -band 8) -ne 0) { 'Universal' }
            else { 'Unknown' }
        }

        # RSAT-style: requested properties exist (as $null) even when the
        # server did not return them.
        foreach ($propertyName in $EnsureProperties) {
            if (-not $properties.Contains($propertyName)) {
                $properties[$propertyName] = $null
            }
        }

        if ($InferTypeFromObjectClass -and $objectClass) {
            switch ("$objectClass".ToLowerInvariant()) {
                'user' { $typeName = 'IdEntity.AdUser' }
                'group' { $typeName = 'IdEntity.AdGroup' }
                'computer' { $typeName = 'IdEntity.AdComputer' }
                'organizationalunit' { $typeName = 'IdEntity.AdOrganizationalUnit' }
                default { $typeName = 'IdEntity.AdObject' }
            }
        }
        $object = [pscustomobject]$properties
        $object.PSObject.TypeNames.Insert(0, $typeName)
        return $object
    }
}
