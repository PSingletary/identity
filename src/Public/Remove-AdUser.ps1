#Requires -Version 7.4
<#
.SYNOPSIS
    Removes an Active Directory user.
.EXAMPLE
    Remove-AdUser -Identity jdoe -Confirm:$false
#>
function Remove-AdUser {
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Identity,
        [object]$Session
    )
    process {
        $activeSession = Get-IdEntityActiveSession -Session $Session
        $entry = Get-IdEntityAdObjectDn -Session $activeSession -Identity $Identity -ClassFilter 'user'
        $dn = [string]$entry.DistinguishedName
        if (-not $PSCmdlet.ShouldProcess($dn, 'remove AD user')) { return }
        Invoke-IdEntityLdapDelete -Session $activeSession -DistinguishedName $dn
    }
}
