#Requires -Version 7.4
<#
.SYNOPSIS
    Gets Entra ID enterprise applications / service principals
    (Get-MgServicePrincipal via the active backend).

.EXAMPLE
    Get-EntraServicePrincipal -Identity 'SharePoint Online'
    Get-EntraServicePrincipal -Filter "startsWith(displayName, 'Microsoft')" -All
#>
function Get-EntraServicePrincipal {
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
        if ($SearchString) { $parameters['SearchString'] = $SearchString }
        if ($All) { $parameters['All'] = $true }
        if ($parameters.Count -eq 0) {
            throw (ConvertTo-IdEntityErrorRecord -Message 'Provide -Identity (display name or object id), -Filter, or -SearchString.' -ErrorId 'IdEntityEntraSpCriteriaRequired' -Category InvalidArgument)
        }
        Invoke-IdEntityEntraCommand -Command 'Get-MgServicePrincipal' -Parameters $parameters
    }
}
