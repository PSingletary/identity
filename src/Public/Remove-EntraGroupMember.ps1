#Requires -Version 7.4
<#
.SYNOPSIS
    Removes members from an Entra ID group (Remove-MgGroupMember via the
    backend).

.EXAMPLE
    Remove-EntraGroupMember -Identity 'Lab Users' -Members jdoe@corp.example.com -Confirm:$false
#>
function Remove-EntraGroupMember {
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Identity,
        [Parameter(Mandatory, Position = 1)]
        [string[]]$Members
    )
    process {
        foreach ($member in $Members) {
            if (-not $PSCmdlet.ShouldProcess("group '$Identity'", "remove member '$member'")) { continue }
            Invoke-IdEntityEntraCommand -Command 'Remove-MgGroupMember' -Parameters @{
                GroupId          = $Identity
                DirectoryObjectId = $member
            }
        }
    }
}
