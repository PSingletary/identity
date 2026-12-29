#Requires -Version 7.4

function Remove-EntraGroupMember {
<#
.SYNOPSIS
    Removes members from an Entra ID group (Remove-MgGroupMemberDirectoryObjectByRef
    via the Graph backend; Remove-EntraGroupMember via the Microsoft.Entra
    backend, where DirectoryObjectId maps to MemberId).

.PARAMETER Identity
    The Entra object this command acts on: a user, group, or service
    principal identified by UPN, displayName, or objectId (GUID).
.PARAMETER Members
    The Entra users or groups to operate on, identified by UPN or objectId
    (GUID).
.EXAMPLE
    Remove-EntraGroupMember -Identity 'Lab Users' -Members jdoe@corp.example.com -Confirm:$false
#>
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
            Invoke-IdEntityEntraCommand -Command 'Remove-MgGroupMemberDirectoryObjectByRef' -Parameters @{
                GroupId          = $Identity
                DirectoryObjectId = $member
            }
        }
    }
}
