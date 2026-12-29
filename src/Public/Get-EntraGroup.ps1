#Requires -Version 7.4

function Get-EntraGroup {
<#
.SYNOPSIS
    Gets Entra ID groups (Get-MgGroup via the active backend).

.PARAMETER Identity
    The Entra object this command acts on: a user, group, or service
    principal identified by UPN, displayName, or objectId (GUID).
.PARAMETER Filter
    Microsoft Graph OData filter expression, for example
    "startswith(displayName,'Lab')".
.PARAMETER SearchString
    Substring search. Sent as Search with ConsistencyLevel=eventual on the
    Microsoft.Graph backend (Get-MgGroup has no SearchString) and as
    SearchString on the Microsoft.Entra backend.
.PARAMETER All
    Return every page of results instead of the first page.
.EXAMPLE
    Get-EntraGroup -Identity 'Lab Users'
    Get-EntraGroup -Filter "startsWith(displayName, 'Lab')" -All
#>
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)]
        [string]$Identity,
        [string]$Filter,
        [string]$SearchString,
        [switch]$All
    )
    process {
        if ($Identity) {
            return Invoke-IdEntityEntraCommand -Command 'Get-MgGroup' -Parameters @{ GroupId = $Identity }
        }
        $parameters = @{}
        if ($Filter) { $parameters['Filter'] = $Filter }
        if ($SearchString) {
            $parameters['Search'] = $SearchString
            $parameters['ConsistencyLevel'] = 'eventual'
        }
        if ($All) { $parameters['All'] = $true }
        if ($parameters.Count -eq 0) {
            throw (ConvertTo-IdEntityErrorRecord -Message 'Provide -Identity (display name or object id), -Filter, or -SearchString.' -ErrorId 'IdEntityEntraGroupCriteriaRequired' -Category InvalidArgument)
        }
        Invoke-IdEntityEntraCommand -Command 'Get-MgGroup' -Parameters $parameters
    }
}
