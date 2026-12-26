#Requires -Version 7.4

function Remove-EntraGroup {
<#
.SYNOPSIS
    Removes an Entra ID group (Remove-MgGroup via the active backend).

.PARAMETER Identity
    The Entra object this command acts on: a user, group, or service
    principal identified by UPN, displayName, or objectId (GUID).
.EXAMPLE
    Remove-EntraGroup -Identity 'Lab Users' -Confirm:$false
#>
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
