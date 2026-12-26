#Requires -Version 7.4

function Remove-AdObject {
<#
.SYNOPSIS
    Removes any Active Directory object.

.DESCRIPTION
    Mirrors RSAT Remove-ADObject. -TreeDelete adds the AD tree-delete control
    (OID 1.2.840.113556.1.4.805) so a container with children is removed in a
    single operation.
.PARAMETER Identity
    The AD object this command acts on: a group for the group cmdlets, the
    account for the user/computer cmdlets. Accepts a Distinguished Name,
    object GUID, SID, or sAMAccountName, resolved the same way as the RSAT
    ActiveDirectory module.
.PARAMETER TreeDelete
    Remove the object and everything beneath it in one operation using the
    LDAP tree-delete control (requires supported-control
    1.2.840.113556.1.4.805 on the server).
.PARAMETER Session
    The IdEntity AD session to run against. Omit to use the current default
    session (see Connect-AdDirectory).
.EXAMPLE
    Remove-AdObject -Identity 'CN=Stale Contact,DC=corp,DC=example,DC=com' -Confirm:$false
#>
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
