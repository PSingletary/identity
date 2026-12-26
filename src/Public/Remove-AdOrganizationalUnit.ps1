#Requires -Version 7.4

function Remove-AdOrganizationalUnit {
<#
.SYNOPSIS
    Removes an Active Directory organizational unit.

.DESCRIPTION
    Mirrors RSAT Remove-ADOrganizationalUnit: -Recursive deletes the OU and
    everything under it in one operation using the AD tree-delete control
    (OID 1.2.840.113556.1.4.805). Without -Recursive the server rejects the
    delete when the OU still contains children.
.PARAMETER Identity
    The AD object this command acts on: a group for the group cmdlets, the
    account for the user/computer cmdlets. Accepts a Distinguished Name,
    object GUID, SID, or sAMAccountName, resolved the same way as the RSAT
    ActiveDirectory module.
.PARAMETER Recursive
    Delete the OU even when it still contains objects (children are removed
    first).
.PARAMETER Session
    The IdEntity AD session to run against. Omit to use the current default
    session (see Connect-AdDirectory).
.EXAMPLE
    Remove-AdOrganizationalUnit -Identity 'OU=Lab,DC=corp,DC=example,DC=com' -Recursive -Confirm:$false
#>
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
