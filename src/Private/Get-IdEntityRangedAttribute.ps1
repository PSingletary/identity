#Requires -Version 7.4

function Get-IdEntityRangedAttribute {
<#
.SYNOPSIS
    Retrieves ALL values of a potentially multi-valued attribute, following
    AD's ranged retrieval ('member;range=0-1499') when the attribute exceeds
    the server's range limit (typically 1500 values).

.DESCRIPTION
    1. Request the plain attribute name; the server either returns it whole
       (small set) or as 'attr;range=0-1499'.
    2. Keep requesting 'attr;range=<nextStart>-*' until the returned name
       ends with '-*'.
    Returns the combined value list (strings).
#>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Session,
        [Parameter(Mandatory)]
        [string]$DistinguishedName,
        [Parameter(Mandatory)]
        [string]$Attribute
    )
    process {
        $allValues = [System.Collections.Generic.List[string]]::new()
        $requestAttribute = $Attribute
        $iterations = 0
        while ($true) {
            $iterations++
            if ($iterations -gt 10000) {
                throw (ConvertTo-IdEntityErrorRecord -Message ("Ranged retrieval of '{0}' on '{1}' exceeded 10000 pages; aborting." -f $Attribute, $DistinguishedName) -ErrorId 'IdEntityRangeLoop' -Category LimitsExceeded -TargetObject $DistinguishedName)
            }
            $entries = @(Invoke-IdEntityLdapSearch -Session $Session -Base $DistinguishedName -Filter '(objectClass=*)' -Scope 'Base' -Attributes @($requestAttribute) -PageSize 1000 -SizeLimit 0)
            $rangedName = $null
            $rangeEnd = $null
            $isFinal = $false
            foreach ($entry in $entries) {
                foreach ($attribute_ in @(Get-IdEntityEntryAttributeList -Entry $entry)) {
                    $name = [string]$attribute_.Name
                    if ($name -ieq $Attribute) {
                        $rangedName = $null
                        $rangeEnd = $null
                        $values = @()
                        try { $values = @($attribute_.GetValues([string])) } catch { $values = @($attribute_.GetValues([byte[]])) | ForEach-Object { [System.Text.Encoding]::UTF8.GetString($_) } }
                        foreach ($value in $values) { $allValues.Add([string]$value) }
                    }
                    elseif ($name -imatch ('^' + [regex]::Escape($Attribute) + ';range=(\d+)-(\d+|\*)$')) {
                        $rangedName = $name
                        $rangeEnd = $Matches[2]
                        $values = @()
                        try { $values = @($attribute_.GetValues([string])) } catch { $values = @($attribute_.GetValues([byte[]])) | ForEach-Object { [System.Text.Encoding]::UTF8.GetString($_) } }
                        foreach ($value in $values) { $allValues.Add([string]$value) }
                    }
                }
                break
            }
            if (-not $rangedName) {
                return $allValues.ToArray()
            }
            if ($rangeEnd -eq '*') {
                return $allValues.ToArray()
            }
            $nextStart = [int]$rangeEnd + 1
            $requestAttribute = '{0};range={1}-*' -f $Attribute, $nextStart
            Write-Verbose ("Ranged retrieval: fetched up to {0}, continuing at {1}." -f $rangeEnd, $nextStart)
        }
    }
}
