#Requires -Version 7.4
<#
.SYNOPSIS
    Removes an Active Directory group.
.EXAMPLE
    Remove-AdGroup -Identity 'Lab Users' -Confirm:$false
#>
function Remove-AdGroup {
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Identity,
        [object]$Session
    )
    process {
        $activeSession = Get-IdEntityActiveSession -Session $Session
        $entry = Get-IdEntityAdObjectDn -Session $activeSession -Identity $Identity -ClassFilter 'group'
        $dn = [string]$entry.DistinguishedName
        if (-not $PSCmdlet.ShouldProcess($dn, 'remove AD group')) { return }
        Invoke-IdEntityLdapDelete -Session $activeSession -DistinguishedName $dn
    }
}
