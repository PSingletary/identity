#Requires -Version 7.4

function Get-IdEntityAdObjectDn {
<#
.SYNOPSIS
    Resolves an -Identity (name, DN, GUID, or SID) to its SearchResultEntry
    and throws an actionable ObjectNotFound error when nothing matches.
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
        $filter = $plan.Filter
        if ($ClassFilter -and $plan.Filter -ne '(objectClass=*)') {
            $filter = '(&(objectClass=' + $ClassFilter + ')' + $plan.Filter + ')'
        }
        $attributes = @('distinguishedName') + @($ExtraAttributes)
        $entries = @(Invoke-IdEntityLdapSearch -Session $Session -Base $plan.Base -Filter $filter -Scope $plan.Scope -Attributes $attributes -PageSize $Session.Options.PageSize -SizeLimit 0)
        if ($entries.Count -eq 0) {
            throw (ConvertTo-IdEntityErrorRecord -Message ("No {0}object matched identity '{1}'." -f $(if ($ClassFilter) { "$ClassFilter " } else { '' }), $Identity) -ErrorId 'IdEntityObjectNotFound' -Category ObjectNotFound -TargetObject $Identity)
        }
        return $entries[0]
    }
}
