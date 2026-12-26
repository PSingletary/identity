#Requires -Version 7.4
<#
.SYNOPSIS
    Removes any Active Directory object.

.DESCRIPTION
    Mirrors RSAT Remove-ADObject. -TreeDelete adds the AD tree-delete control
    (OID 1.2.840.113556.1.4.805) so a container with children is removed in a
    single operation.
.EXAMPLE
    Remove-AdObject -Identity 'CN=Stale Contact,DC=corp,DC=example,DC=com' -Confirm:$false
#>
function Remove-AdObject {
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Identity,
        [switch]$TreeDelete,
        [object]$Session
    )
    process {
        $activeSession = Get-IdEntityActiveSession -Session $Session
        $entry = Get-IdEntityAdObjectDn -Session $activeSession -Identity $Identity
        $dn = [string]$entry.DistinguishedName
        if (-not $PSCmdlet.ShouldProcess($dn, "remove AD object$(if ($TreeDelete) { ' (recursive tree delete)' })")) { return }
        Invoke-IdEntityLdapDelete -Session $activeSession -DistinguishedName $dn -TreeDelete:$TreeDelete.IsPresent
    }
}
