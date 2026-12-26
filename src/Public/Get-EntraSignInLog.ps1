#Requires -Version 7.4
<#
.SYNOPSIS
    Gets Entra ID sign-in audit log entries (Get-MgAuditLogSignIn via the
    active backend).

.DESCRIPTION
    -Filter takes Graph OData filter syntax (e.g.
    "userDisplayName eq 'John Doe'"); -Top limits the count; -All pages
    through everything matching. Requires AuditLog.Read.All / the
    'Audit Reader' role.

.EXAMPLE
    Get-EntraSignInLog -Filter "status/errorCode eq 50053" -Top 100
#>
function Get-EntraSignInLog {
    [CmdletBinding()]
    param(
        [string]$Filter,
        [int]$Top = 100,
        [switch]$All
    )
    process {
        $parameters = @{}
        if ($Filter) { $parameters['Filter'] = $Filter }
        if ($All) { $parameters['All'] = $true }
        elseif ($Top -ge 0) { $parameters['Top'] = $Top }
        Invoke-IdEntityEntraCommand -Command 'Get-MgAuditLogSignIn' -Parameters $parameters
    }
}
