#Requires -Version 7.4
<#
.SYNOPSIS
    Removes an Entra ID group (Remove-MgGroup via the active backend).

.EXAMPLE
    Remove-EntraGroup -Identity 'Lab Users' -Confirm:$false
#>
function Remove-EntraGroup {
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Identity
    )
    process {
        if (-not $PSCmdlet.ShouldProcess($Identity, 'remove Entra ID group')) { return }
        Invoke-IdEntityEntraCommand -Command 'Remove-MgGroup' -Parameters @{ GroupId = $Identity }
    }
}
