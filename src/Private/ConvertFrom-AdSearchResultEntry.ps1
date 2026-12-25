#Requires -Version 7.4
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
#>
function ConvertFrom-AdSearchResultEntry {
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
        $object = [pscustomobject]@{}
        $typeName = $PSTypeName
        $objectClass = $null
        $userAccountControl = $null
        $groupType = $null
        $lockoutTime = $null

        $object | Add-Member -NotePropertyName DistinguishedName -NotePropertyValue ([string]$Entry.DistinguishedName)
        foreach ($attribute in $Entry.Attributes) {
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
                $classValues = @()
                foreach ($classValue in $rawValues) {
                    $text = if ($classValue -is [byte[]]) { [System.Text.Encoding]::UTF8.GetString($classValue) } else { "$classValue" }
                    $classValues += $text
                }
                $objectClass = $classValues[-1]
                $object | Add-Member -NotePropertyName objectClass -NotePropertyValue $objectClass
                continue
            }
            $decoded = ConvertFrom-AdLdapAttributeValue -Name $attribute.Name -Values $rawValues
            $object | Add-Member -NotePropertyName $attribute.Name -NotePropertyValue $decoded
            switch ($attribute.Name.ToLowerInvariant()) {
                'useraccountcontrol' { $userAccountControl = $decoded }
                'grouptype' { $groupType = $decoded }
                'lockouttime' { $lockoutTime = $decoded }
            }
        }

        # Computed properties (RSAT ActiveDirectory semantics).
        if ($null -ne $userAccountControl) {
            $object | Add-Member -NotePropertyName Enabled -NotePropertyValue (($userAccountControl -band 2) -eq 0)
        }
        if ($null -ne $lockoutTime) {
            $object | Add-Member -NotePropertyName LockedOut -NotePropertyValue (($lockoutTime -as [long]) -gt 0)
        }
        if ($null -ne $groupType) {
            $isSecurity = ($groupType -band 0x80000000) -ne 0
            $category = if ($isSecurity) { 'Security' } else { 'Distribution' }
            $scope = if (($groupType -band 2) -ne 0) { 'Global' }
            elseif (($groupType -band 4) -ne 0) { 'DomainLocal' }
            elseif (($groupType -band 8) -ne 0) { 'Universal' }
            else { 'Unknown' }
            $object | Add-Member -NotePropertyName GroupCategory -NotePropertyValue $category
            $object | Add-Member -NotePropertyName GroupScope -NotePropertyValue $scope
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
        $object.PSObject.TypeNames.Insert(0, $typeName)

        foreach ($propertyName in $EnsureProperties) {
            if (-not $object.PSObject.Properties[$propertyName]) {
                $object | Add-Member -NotePropertyName $propertyName -NotePropertyValue $null
            }
        }
        return $object
    }
}
