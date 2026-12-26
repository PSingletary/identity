#Requires -Version 7.4
<#
.SYNOPSIS
    Unlocks a locked-out Active Directory account (lockoutTime = 0).
.EXAMPLE
    Unlock-AdAccount -Identity jdoe   # clears lockoutTime after an AD lockout
#>
function Unlock-AdAccount {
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
