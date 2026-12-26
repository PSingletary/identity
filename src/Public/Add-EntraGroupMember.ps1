#Requires -Version 7.4

function Add-EntraGroupMember {
<#
.SYNOPSIS
    Adds members to an Entra ID group (New-MgGroupMember via the backend).

.DESCRIPTION
    -Members accepts user UPNs or object ids (Graph accepts both for
    directory object references).

.PARAMETER Identity
    The Entra object this command acts on: a user, group, or service
    principal identified by UPN, displayName, or objectId (GUID).
.PARAMETER Members
    The Entra users or groups to operate on, identified by UPN or objectId
    (GUID).
.EXAMPLE
    Add-EntraGroupMember -Identity 'Lab Users' -Members jdoe@corp.example.com
#>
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
