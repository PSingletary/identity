#Requires -Version 7.4

function Get-EntraSignInLog {
<#
.SYNOPSIS
    Gets Entra ID sign-in audit log entries (Get-MgAuditLogSignIn via the
    active backend).

.DESCRIPTION
    -Filter takes Graph OData filter syntax (e.g.
    "userDisplayName eq 'John Doe'"); -Top limits the count; -All pages
    through everything matching. Requires AuditLog.Read.All and a directory
    role that can read sign-in logs: Global Reader, Reports Reader, Security
    Administrator, Security Operator, or Security Reader.

.PARAMETER Filter
    OData filter over sign-in log entries, for example "userPrincipalName eq
    'jdoe@corp.example.com'".
.PARAMETER Top
    Maximum number of sign-in entries to return.
.PARAMETER All
    Return every page of results instead of the first page.
.EXAMPLE
    Get-EntraSignInLog -Filter "status/errorCode eq 50053" -Top 100
#>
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
