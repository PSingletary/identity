#Requires -Version 7.4

function Remove-AdGroupMember {
<#
.SYNOPSIS
    Removes members from an Active Directory group.

.DESCRIPTION
    Mirrors RSAT Remove-ADGroupMember: -Members accepts identities
    (sAMAccountName, DN, GUID, or SID), each resolved to its DN, then removed
    with a single 'member' attribute Delete modification.

.PARAMETER Identity
    The AD group the members are removed from. Accepts a Distinguished Name,
    GUID, SID, or sAMAccountName.
.PARAMETER Members
    The accounts removed from the group: Distinguished Names,
    sAMAccountNames, SIDs, or GUIDs.
.PARAMETER Session
    The IdEntity AD session to run against. Omit to use the current default
    session (see Connect-AdDirectory).
.EXAMPLE
    Remove-AdGroupMember -Identity 'Lab Users' -Members jdoe -Confirm:$false
#>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Identity,
        [Parameter(Mandatory, Position = 1)]
        [string[]]$Members,
        [object]$Session
    )
    process {
        $activeSession = Get-IdEntityActiveSession -Session $Session
        $groupEntry = Get-IdEntityAdObjectDn -Session $activeSession -Identity $Identity -ClassFilter 'group'
        $groupDn = [string]$groupEntry.DistinguishedName

        $memberDns = foreach ($member in $Members) {
            $memberEntry = Get-IdEntityAdObjectDn -Session $activeSession -Identity $member
            [string]$memberEntry.DistinguishedName
        }
        if (-not $memberDns -or @($memberDns).Count -eq 0) {
            throw (ConvertTo-IdEntityErrorRecord -Message 'No members resolved.' -ErrorId 'IdEntityNoMembers' -Category InvalidArgument -TargetObject $Members)
        }
        if (-not $PSCmdlet.ShouldProcess($groupDn, "remove $(@($memberDns).Count) member(s) from AD group")) { return }
        # List.Add() stores the modification by reference - @(( ... )) would
        # enumerate the collection-like modification and leak its values.
        $modificationList = [System.Collections.Generic.List[object]]::new()
        $modificationList.Add((ConvertTo-IdEntityLdapModification -Name 'member' -Operation 'Delete' -Values @($memberDns)))
        Invoke-IdEntityLdapModify -Session $activeSession -DistinguishedName $groupDn -Modifications $modificationList.ToArray()
    }
}
