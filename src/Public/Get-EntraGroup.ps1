#Requires -Version 7.4
<#
.SYNOPSIS
    Gets Entra ID groups (Get-MgGroup via the active backend).

.EXAMPLE
    Get-EntraGroup -Identity 'Lab Users'
    Get-EntraGroup -Filter "startsWith(displayName, 'Lab')" -All
#>
function Get-EntraGroup {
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
        if ($SearchString) { $parameters['SearchString'] = $SearchString }
        if ($All) { $parameters['All'] = $true }
        if ($parameters.Count -eq 0) {
            throw (ConvertTo-IdEntityErrorRecord -Message 'Provide -Identity (display name or object id), -Filter, or -SearchString.' -ErrorId 'IdEntityEntraGroupCriteriaRequired' -Category InvalidArgument)
        }
        Invoke-IdEntityEntraCommand -Command 'Get-MgGroup' -Parameters $parameters
    }
}
