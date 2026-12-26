#Requires -Version 7.4

function Remove-EntraUser {
<#
.SYNOPSIS
    Removes an Entra ID user (Remove-MgUser via the active backend).

.PARAMETER Identity
    The Entra object this command acts on: a user, group, or service
    principal identified by UPN, displayName, or objectId (GUID).
.EXAMPLE
    Remove-EntraUser -Identity jdoe@corp.example.com -Confirm:$false
#>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Identity
    )
    process {
        if (-not $PSCmdlet.ShouldProcess($Identity, 'remove Entra ID user')) { return }
        Invoke-IdEntityEntraCommand -Command 'Remove-MgUser' -Parameters @{ UserId = $Identity }
    }
}
