#Requires -Version 7.4

function Unlock-AdAccount {
<#
.SYNOPSIS
    Unlocks a locked-out Active Directory account (lockoutTime = 0).
.PARAMETER Identity
    The AD object this command acts on: a group for the group cmdlets, the
    account for the user/computer cmdlets. Accepts a Distinguished Name,
    object GUID, SID, or sAMAccountName, resolved the same way as the RSAT
    ActiveDirectory module.
.PARAMETER Session
    The IdEntity AD session to run against. Omit to use the current default
    session (see Connect-AdDirectory).
.EXAMPLE
    Unlock-AdAccount -Identity jdoe   # clears lockoutTime after an AD lockout
#>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Identity,
        [object]$Session
    )
    process {
        $activeSession = Get-IdEntityActiveSession -Session $Session
        $entry = Get-IdEntityAdObjectDn -Session $activeSession -Identity $Identity -ExtraAttributes @('lockoutTime')
        $dn = [string]$entry.DistinguishedName
        if (-not $PSCmdlet.ShouldProcess($dn, 'unlock AD account (lockoutTime = 0)')) { return }
        # List.Add() stores the modification by reference - @(( ... )) would
        # enumerate the collection-like modification and leak its values.
        $modificationList = [System.Collections.Generic.List[object]]::new()
        $modificationList.Add((ConvertTo-IdEntityLdapModification -Name 'lockoutTime' -Operation 'Replace' -Values @('0')))
        Invoke-IdEntityLdapModify -Session $activeSession -DistinguishedName $dn -Modifications $modificationList.ToArray()
    }
}
