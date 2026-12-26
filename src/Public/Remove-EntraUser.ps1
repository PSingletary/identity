#Requires -Version 7.4
<#
.SYNOPSIS
    Removes an Entra ID user (Remove-MgUser via the active backend).

.EXAMPLE
    Remove-EntraUser -Identity jdoe@corp.example.com -Confirm:$false
#>
function Remove-EntraUser {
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
