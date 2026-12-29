#Requires -Version 7.4

function Get-EntraServicePrincipal {
<#
.SYNOPSIS
    Gets Entra ID enterprise applications / service principals
    (Get-MgServicePrincipal via the active backend).

.PARAMETER Identity
    The Entra object this command acts on: a user, group, or service
    principal identified by UPN, displayName, or objectId (GUID).
.PARAMETER Filter
    Microsoft Graph OData filter expression, for example
    "startswith(displayName,'Lab')".
.PARAMETER SearchString
    Substring search. Sent as Search with ConsistencyLevel=eventual on the
    Microsoft.Graph backend (Get-MgServicePrincipal has no SearchString) and
    as SearchString on the Microsoft.Entra backend.
.PARAMETER All
    Return every page of results instead of the first page.
.EXAMPLE
    Get-EntraServicePrincipal -Identity 'SharePoint Online'
    Get-EntraServicePrincipal -Filter "startsWith(displayName, 'Microsoft')" -All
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
            return Invoke-IdEntityEntraCommand -Command 'Get-MgServicePrincipal' -Parameters @{ ServicePrincipalId = $Identity }
        }
        $parameters = @{}
        if ($Filter) { $parameters['Filter'] = $Filter }
        if ($SearchString) {
            $parameters['Search'] = $SearchString
            $parameters['ConsistencyLevel'] = 'eventual'
        }
        if ($All) { $parameters['All'] = $true }
        if ($parameters.Count -eq 0) {
            throw (ConvertTo-IdEntityErrorRecord -Message 'Provide -Identity (display name or object id), -Filter, or -SearchString.' -ErrorId 'IdEntityEntraSpCriteriaRequired' -Category InvalidArgument)
        }
        Invoke-IdEntityEntraCommand -Command 'Get-MgServicePrincipal' -Parameters $parameters
    }
}
