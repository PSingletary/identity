#Requires -Version 7.4

function Remove-AdComputer {
<#
.SYNOPSIS
    Removes an Active Directory computer account.
.PARAMETER Identity
    The AD object this command acts on: a group for the group cmdlets, the
    account for the user/computer cmdlets. Accepts a Distinguished Name,
    object GUID, SID, or sAMAccountName, resolved the same way as the RSAT
    ActiveDirectory module.
.PARAMETER Session
    The IdEntity AD session to run against. Omit to use the current default
    session (see Connect-AdDirectory).
.EXAMPLE
    Remove-AdComputer -Identity WS-001 -Confirm:$false
#>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Identity,
        [object]$Session
    )
    process {
        $activeSession = Get-IdEntityActiveSession -Session $Session
        $entry = Get-IdEntityAdObjectDn -Session $activeSession -Identity $Identity -ClassFilter 'computer'
        $dn = [string]$entry.DistinguishedName
        if (-not $PSCmdlet.ShouldProcess($dn, 'remove AD computer')) { return }
        Invoke-IdEntityLdapDelete -Session $activeSession -DistinguishedName $dn
    }
}
