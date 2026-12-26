#Requires -Version 7.4
<#
.SYNOPSIS
    Gets Entra ID users (Get-MgUser / Get-EntraUser via the active backend).

.DESCRIPTION
    -Identity: a UPN or object id (exact lookup).
    -Filter / -SearchString: Graph OData search across users.
    -All: page through every matching user.
    Requires Connect-IdEntityEntra first. Required Graph scope: User.Read.All.

.EXAMPLE
    Get-EntraUser -Identity jdoe@corp.example.com
#>
function Get-EntraUser {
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
            return Invoke-IdEntityEntraCommand -Command 'Get-MgUser' -Parameters @{ UserId = $Identity }
        }
        $parameters = @{}
        if ($Filter) { $parameters['Filter'] = $Filter }
        if ($SearchString) { $parameters['SearchString'] = $SearchString }
        if ($All) { $parameters['All'] = $true }
        if ($parameters.Count -eq 0) {
            throw (ConvertTo-IdEntityErrorRecord -Message 'Provide -Identity (UPN or object id), -Filter, or -SearchString.' -ErrorId 'IdEntityEntraUserCriteriaRequired' -Category InvalidArgument)
        }
        Invoke-IdEntityEntraCommand -Command 'Get-MgUser' -Parameters $parameters
    }
}
