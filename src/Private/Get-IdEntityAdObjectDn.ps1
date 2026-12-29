#Requires -Version 7.4

function Get-IdEntityAdObjectDn {
<#
.SYNOPSIS
    Resolves an -Identity (name, DN, GUID, or SID) to its SearchResultEntry
    and throws an actionable ObjectNotFound error when nothing matches.

.DESCRIPTION
    Requires exactly one match: several matches raise IdEntityAmbiguousIdentity
    listing the candidate DNs rather than silently acting on the first one.
    When -ClassFilter is set, the target object's class is enforced for every
    identity form, including a bare distinguished name (IdEntityObjectTypeMismatch
    when the DN names an object of another class).
#>
    [CmdletBinding()]
    [OutputType([object])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Session,
        [Parameter(Mandatory)]
        [string]$Identity,
        # Optional objectClass restriction ('user', 'group', 'computer', ...).
        [string]$ClassFilter = '',
        # Attribute matched for plain-name identities (sAMAccountName or name).
        [string]$NameAttribute = 'sAMAccountName',
        # Extra attributes to fetch alongside distinguishedName.
        [string[]]$ExtraAttributes = @()
    )
    process {
        $base = Get-IdEntityDefaultNamingContext -Session $Session
        $plan = Get-IdEntityObjectLdapFilter -Identity $Identity -NameAttribute $NameAttribute -Base $base
        $isDnIdentity = ($plan.Scope -eq 'Base' -and $plan.Filter -eq '(objectClass=*)')
        $filter = $plan.Filter
        if (-not $isDnIdentity -and $ClassFilter) {
            $filter = '(&' + (Get-IdEntityObjectClassFilter -ClassName $ClassFilter) + $plan.Filter + ')'
        }
        $attributes = [System.Collections.Generic.List[string]]::new()
        $attributes.Add('distinguishedName')
        if ($isDnIdentity) {
            # Needed to validate the class of a DN target after the base search.
            $attributes.Add('objectClass')
            $attributes.Add('objectCategory')
        }
        foreach ($extra in @($ExtraAttributes)) {
            if ($extra -and -not $attributes.Contains($extra)) { $attributes.Add($extra) }
        }
        $entries = @(Invoke-IdEntityLdapSearch -Session $Session -Base $plan.Base -Filter $filter -Scope $plan.Scope -Attributes $attributes.ToArray() -PageSize $Session.Options.PageSize -SizeLimit 0)
        if ($entries.Count -eq 0) {
            throw (ConvertTo-IdEntityErrorRecord -Message ("No {0}object matched identity '{1}'." -f $(if ($ClassFilter) { "$ClassFilter " } else { '' }), $Identity) -ErrorId 'IdEntityObjectNotFound' -Category ObjectNotFound -TargetObject $Identity)
        }
        if ($isDnIdentity) {
            $entry = $entries[0]
            if ($ClassFilter) {
                $hasClassMetadata = $false
                $foundClasses = [System.Collections.Generic.List[string]]::new()
                $entryAttributes = @()
                if ($null -ne $entry.PSObject.Properties['Attributes']) { $entryAttributes = @($entry.Attributes) }
                foreach ($attribute in $entryAttributes) {
                    if ($null -eq $attribute -or $null -eq $attribute.PSObject.Properties['Name']) { continue }
                    $attributeName = [string]$attribute.Name
                    if ($attributeName -ine 'objectClass' -and $attributeName -ine 'objectCategory') { continue }
                    $hasClassMetadata = $true
                    if ($attributeName -ieq 'objectClass' -and $null -ne $attribute.PSObject.Methods['GetValues']) {
                        try {
                            foreach ($value in @($attribute.GetValues([string]))) {
                                if ($null -ne $value) { $foundClasses.Add([string]$value) }
                            }
                        }
                        catch {
                            $foundClasses = [System.Collections.Generic.List[string]]::new()
                        }
                    }
                }
                if ($hasClassMetadata -and -not (Test-IdEntityObjectClass -Entry $entry -ClassName $ClassFilter)) {
                    $classesText = if ($foundClasses.Count -gt 0) { $foundClasses -join ', ' } else { '(unknown)' }
                    throw (ConvertTo-IdEntityErrorRecord -Message ("Identity '{0}' is not of class '{1}'; the matched object has objectClass: {2}." -f $Identity, $ClassFilter, $classesText) -ErrorId 'IdEntityObjectTypeMismatch' -Category InvalidType -TargetObject $Identity)
                }
            }
            return $entry
        }
        if ($entries.Count -gt 1) {
            $dns = @($entries | ForEach-Object { [string]$_.DistinguishedName })
            $listed = if ($dns.Count -le 5) { $dns } else { @($dns[0..4]) + ("(and {0} more)" -f ($dns.Count - 5)) }
            throw (ConvertTo-IdEntityErrorRecord -Message ("Identity '{0}' matched {1} objects; exactly one match is required. Matching distinguished names: {2}. Pass a distinguished name, objectGUID, or objectSID to disambiguate." -f $Identity, $entries.Count, ($listed -join '; ')) -ErrorId 'IdEntityAmbiguousIdentity' -Category InvalidArgument -TargetObject $Identity)
        }
        return $entries[0]
    }
}
