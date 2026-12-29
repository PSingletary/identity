#Requires -Version 7.4

function Test-IdEntityObjectClass {
<#
.SYNOPSIS
    Tests whether a SearchResultEntry is of the requested AD object class,
    using the same rules as Get-IdEntityObjectClassFilter.
.DESCRIPTION
    - user: objectClass contains 'user' AND the objectCategory CN is 'person'
      (this is what rejects a computer account, whose objectClass chain
      includes 'user').
    - group / computer / organizationalUnit: the objectCategory CN matches;
      when objectCategory is absent, falls back to objectClass.
    - anything else: objectClass contains the exact class name.
#>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        $Entry,
        [Parameter(Mandatory)]
        [string]$ClassName
    )
    process {
        $objectClassValues = [System.Collections.Generic.List[string]]::new()
        $objectCategoryValues = [System.Collections.Generic.List[string]]::new()
        $attributes = @()
        if ($null -ne $Entry -and $null -ne $Entry.PSObject.Properties['Attributes']) {
            $attributes = @(Get-IdEntityEntryAttributeList -Entry $Entry)
        }
        foreach ($attribute in $attributes) {
            if ($null -eq $attribute -or $null -eq $attribute.PSObject.Properties['Name']) { continue }
            $attributeName = [string]$attribute.Name
            if ($attributeName -ine 'objectClass' -and $attributeName -ine 'objectCategory') { continue }
            $values = @()
            try {
                if ($null -ne $attribute.PSObject.Methods['GetValues']) {
                    $values = @($attribute.GetValues([string]))
                }
                elseif ($null -ne $attribute.PSObject.Properties['Values']) {
                    $values = @($attribute.Values)
                }
            }
            catch {
                $values = @()
            }
            foreach ($value in $values) {
                if ($null -eq $value) { continue }
                $text = if ($value -is [byte[]]) { [System.Text.Encoding]::UTF8.GetString($value) } else { [string]$value }
                if ($attributeName -ieq 'objectClass') { $objectClassValues.Add($text) }
                else { $objectCategoryValues.Add($text) }
            }
        }
        # Also accept entries that expose objectClass/objectCategory directly
        # as properties (e.g. projected objects or simple test fixtures).
        if ($objectClassValues.Count -eq 0 -and $null -ne $Entry -and $null -ne $Entry.PSObject.Properties['objectClass']) {
            foreach ($value in @($Entry.objectClass)) {
                if ($null -ne $value) { $objectClassValues.Add([string]$value) }
            }
        }
        if ($objectCategoryValues.Count -eq 0 -and $null -ne $Entry -and $null -ne $Entry.PSObject.Properties['objectCategory']) {
            foreach ($value in @($Entry.objectCategory)) {
                if ($null -ne $value) { $objectCategoryValues.Add([string]$value) }
            }
        }

        $categoryNames = [System.Collections.Generic.List[string]]::new()
        foreach ($category in $objectCategoryValues) {
            $text = $category.Trim()
            $rdn = $text
            $match = [regex]::Match($text, '^(?i)CN=(?<cn>(?:[^,\\]|\\.)+)')
            if ($match.Success) { $rdn = $match.Groups['cn'].Value }
            $categoryNames.Add(($rdn -replace '\\', '' -replace '-', '').ToLowerInvariant())
        }

        $className = $ClassName.ToLowerInvariant()
        $hasClass = { param($wanted) foreach ($value in $objectClassValues) { if ($value.Trim() -ieq $wanted) { return $true } }; return $false }

        switch ($className) {
            'user' {
                $hasUser = & $hasClass 'user'
                return ($hasUser -and ($categoryNames -contains 'person'))
            }
            'group' {
                if ($categoryNames.Count -gt 0) { return ($categoryNames -contains 'group') }
                return (& $hasClass 'group')
            }
            'computer' {
                if ($categoryNames.Count -gt 0) { return ($categoryNames -contains 'computer') }
                return (& $hasClass 'computer')
            }
            'organizationalunit' {
                if ($categoryNames.Count -gt 0) { return ($categoryNames -contains 'organizationalunit') }
                return (& $hasClass 'organizationalUnit')
            }
            default {
                return (& $hasClass $ClassName)
            }
        }
    }
}
