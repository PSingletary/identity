#Requires -Version 7.4
<#
.SYNOPSIS
    Enables an Active Directory account (user or computer).

.DESCRIPTION
    Read-modify-write of the ACCOUNTDISABLE bit (0x2) in userAccountControl:
    the current value is fetched first, so unrelated flags are never lost
    (avoids the classic "replace with 0 clears everything" bug).
.EXAMPLE
    Enable-AdAccount -Identity jdoe
#>
function Enable-AdAccount {
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Identity,
        [object]$Session
    )
    process {
        $activeSession = Get-IdEntityActiveSession -Session $Session
        $entry = Get-IdEntityAdObjectDn -Session $activeSession -Identity $Identity -ExtraAttributes @('userAccountControl')
        $dn = [string]$entry.DistinguishedName
        $current = 0
        foreach ($attribute in $entry.Attributes) {
            if ($attribute.Name -ieq 'userAccountControl') {
                $current = [int](@($attribute.GetValues([string]))[0])
            }
        }
        $new = $current -band (-bnot 2)
        if ($new -eq $current) {
            Write-Verbose "Account '$Identity' is already enabled (userAccountControl $current)."
            return
        }
        if (-not $PSCmdlet.ShouldProcess($dn, "enable AD account (userAccountControl $current -> $new)")) { return }
        # List.Add() stores the modification by reference - @(( ... )) would
        # enumerate the collection-like modification and leak its values.
        $modificationList = [System.Collections.Generic.List[object]]::new()
        $modificationList.Add((ConvertTo-IdEntityLdapModification -Name 'userAccountControl' -Operation 'Replace' -Values @($new)))
        Invoke-IdEntityLdapModify -Session $activeSession -DistinguishedName $dn -Modifications $modificationList.ToArray()
    }
}
