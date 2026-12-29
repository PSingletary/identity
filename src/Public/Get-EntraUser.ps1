#Requires -Version 7.4

function Get-EntraUser {
<#
.SYNOPSIS
    Gets Entra ID users (Get-MgUser / Get-EntraUser via the active backend).

.DESCRIPTION
    -Identity: a UPN or object id (exact lookup).
    -Filter: caller-supplied Graph OData filter, passed through unchanged.
    -SearchString: substring matched against displayName, userPrincipalName
    and mail. On the Microsoft.Graph backend it is sent as Search (a Graph
    $search expression over those three fields) together with
    ConsistencyLevel = 'eventual'; on the Microsoft.Entra backend it is sent
    as SearchString.
    -All: page through every matching user.
    Requires Connect-IdEntityEntra first. Required Graph scope: User.Read.All.

.PARAMETER Identity
    The Entra object this command acts on: a user, group, or service
    principal identified by UPN, displayName, or objectId (GUID).
.PARAMETER Filter
    Microsoft Graph OData filter expression, for example
    "startswith(displayName,'Lab')".
.PARAMETER SearchString
    Substring matched against displayName, userPrincipalName, and mail.
    Graph backend: sent as $search ("displayName:<s>" OR
    "userPrincipalName:<s>" OR "mail:<s>") with ConsistencyLevel=eventual.
    Microsoft.Entra backend: sent as SearchString.
.PARAMETER All
    Return every page of results instead of the first page.
.EXAMPLE
    Get-EntraUser -Identity jdoe@corp.example.com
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
            return Invoke-IdEntityEntraCommand -Command 'Get-MgUser' -Parameters @{ UserId = $Identity }
        }
        $parameters = @{}
        if ($Filter) { $parameters['Filter'] = $Filter }
        if ($SearchString) {
            $backend = Get-IdEntityEntraBackend -Import
            if ($backend.Type -eq 'Entra') {
                $parameters['SearchString'] = $SearchString
            }
            else {
                # Get-MgUser has no SearchString; it searches via $search
                # (Search), which requires ConsistencyLevel=eventual. Build the
                # quoted OData literal from the caller's substring.
                $literal = $SearchString.Replace('\', '\\').Replace('"', '\"')
                $literal = ConvertTo-IdEntityODataEscapedString -Value $literal
                $parameters['Search'] = '"displayName:{0}" OR "userPrincipalName:{0}" OR "mail:{0}"' -f $literal
                $parameters['ConsistencyLevel'] = 'eventual'
            }
        }
        if ($All) { $parameters['All'] = $true }
        if ($parameters.Count -eq 0) {
            throw (ConvertTo-IdEntityErrorRecord -Message 'Provide -Identity (UPN or object id), -Filter, or -SearchString.' -ErrorId 'IdEntityEntraUserCriteriaRequired' -Category InvalidArgument)
        }
        Invoke-IdEntityEntraCommand -Command 'Get-MgUser' -Parameters $parameters
    }
}
