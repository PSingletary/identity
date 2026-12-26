#Requires -Version 7.4
<#
.SYNOPSIS
    Adds members to an Entra ID group (New-MgGroupMember via the backend).

.DESCRIPTION
    -Members accepts user UPNs or object ids (Graph accepts both for
    directory object references).

.EXAMPLE
    Add-EntraGroupMember -Identity 'Lab Users' -Members jdoe@corp.example.com
#>
function Add-EntraGroupMember {
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Identity,
        [Parameter(Mandatory, Position = 1)]
        [string[]]$Members
    )
    process {
        foreach ($member in $Members) {
            if (-not $PSCmdlet.ShouldProcess("group '$Identity'", "add member '$member'")) { continue }
            Invoke-IdEntityEntraCommand -Command 'New-MgGroupMember' -Parameters @{
                GroupId          = $Identity
                DirectoryObjectId = $member
            }
        }
    }
}
