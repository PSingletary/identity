#Requires -Version 7.4

function Get-IdEntityDefaultNamingContext {
<#
.SYNOPSIS
    Returns the default naming context (e.g. DC=corp,DC=example,DC=com) for a
    session, fetching it from the rootDSE once and caching it on the session
    record.
#>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Session
    )
    process {
        if ($Session.PSObject.Properties['DefaultNamingContext'] -and $Session.DefaultNamingContext) {
            return [string]$Session.DefaultNamingContext
        }
        $entries = @(Invoke-IdEntityLdapSearch -Session $Session -Base '' -Filter '(objectClass=*)' -Scope 'Base' -Attributes @('defaultNamingContext') -PageSize 1000 -SizeLimit 0)
        if ($entries.Count -eq 0) {
            throw (ConvertTo-IdEntityErrorRecord -Message ("The rootDSE of '{0}' did not return a defaultNamingContext." -f $Session.Server) -ErrorId 'IdEntityNoNamingContext' -Category ConnectionError -TargetObject $Session.Server)
        }
        $entry = $entries[0]
        $value = $null
        foreach ($attribute in @(Get-IdEntityEntryAttributeList -Entry $entry)) {
            if ($attribute.Name -eq 'defaultNamingContext') {
                $value = @($attribute.GetValues([string]))[0]
                break
            }
        }
        if (-not $value) {
            throw (ConvertTo-IdEntityErrorRecord -Message ("The rootDSE of '{0}' did not return a defaultNamingContext." -f $Session.Server) -ErrorId 'IdEntityNoNamingContext' -Category ConnectionError -TargetObject $Session.Server)
        }
        $Session | Add-Member -Force -NotePropertyName DefaultNamingContext -NotePropertyValue $value
        return [string]$value
    }
}
