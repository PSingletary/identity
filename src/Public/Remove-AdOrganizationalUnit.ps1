#Requires -Version 7.4
<#
.SYNOPSIS
    Removes an Active Directory organizational unit.

.DESCRIPTION
    Mirrors RSAT Remove-ADOrganizationalUnit: -Recursive deletes the OU and
    everything under it in one operation using the AD tree-delete control
    (OID 1.2.840.113556.1.4.805). Without -Recursive the server rejects the
    delete when the OU still contains children.
.EXAMPLE
    Remove-AdOrganizationalUnit -Identity 'OU=Lab,DC=corp,DC=example,DC=com' -Recursive -Confirm:$false
#>
function Remove-AdOrganizationalUnit {
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Identity,
        [switch]$Recursive,
        [object]$Session
    )
    process {
        $activeSession = Get-IdEntityActiveSession -Session $Session
        $entry = Get-IdEntityAdObjectDn -Session $activeSession -Identity $Identity -ClassFilter 'organizationalUnit' -NameAttribute 'name'
        $dn = [string]$entry.DistinguishedName
        if (-not $PSCmdlet.ShouldProcess($dn, "remove AD organizational unit$(if ($Recursive) { ' (recursive tree delete)' })")) { return }
        Invoke-IdEntityLdapDelete -Session $activeSession -DistinguishedName $dn -TreeDelete:$Recursive.IsPresent
    }
}
