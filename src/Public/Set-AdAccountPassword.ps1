#Requires -Version 7.4

function Set-AdAccountPassword {
<#
.SYNOPSIS
    Resets an Active Directory account password (the critical write path).

.DESCRIPTION
    Implements the KB269190 unicodePwd rule: the value is the UTF-16LE bytes
    of the password SURROUNDED BY literal double quotes.

      - Without -Old: admin reset - a single Replace modification.
      - With -Old: user self-change - a Delete of the old value plus an Add
        of the new value (the two-step sequence AD requires).

    Channel security is enforced up front: AD only accepts unicodePwd over
    a confidential channel (LDAPS/StartTLS or Kerberos). A session doing a
    cleartext simple bind (Basic auth, TlsMode None) is refused with an
    actionable error before any bytes leave the machine.

.PARAMETER Identity
    The AD object this command acts on: a group for the group cmdlets, the
    account for the user/computer cmdlets. Accepts a Distinguished Name,
    object GUID, SID, or sAMAccountName, resolved the same way as the RSAT
    ActiveDirectory module.
.PARAMETER New
    PSCredential carrying the new password. Transmitted only over LDAPS or a
    Kerberos-sealed connection (unicodePwd writes are refused on plaintext
    channels).
.PARAMETER Old
    The account's current password, required when changing a password as a
    non-administrator.
.PARAMETER Session
    The IdEntity AD session to run against. Omit to use the current default
    session (see Connect-AdDirectory).
.EXAMPLE
    Set-AdAccountPassword -Identity jdoe -New (Read-Host -AsSecureString)
#>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Identity,
        [Parameter(Mandatory)]
        [securestring]$New,
        [securestring]$Old,
        [object]$Session
    )
    process {
        $activeSession = Get-IdEntityActiveSession -Session $Session
        if ($activeSession.TlsMode -eq 'None' -and $activeSession.AuthType -eq 'Basic') {
            throw (ConvertTo-IdEntityErrorRecord -Message @'
Password operations require a confidential channel. This session is a
cleartext simple bind (Basic auth, TlsMode None), which AD rejects for
unicodePwd. Reconnect with -TlsMode Ldaps (recommended) or use Negotiate
(Kerberos-sealed), then retry.
'@ -ErrorId 'IdEntityPasswordChannelNotSecure' -Category SecurityError -TargetObject $Identity)
        }
        $entry = Get-IdEntityAdObjectDn -Session $activeSession -Identity $Identity
        $dn = [string]$entry.DistinguishedName

        if (-not $PSCmdlet.ShouldProcess($dn, 'reset AD account password')) { return }
        $newBytes = ConvertTo-AdUnicodePwd -Password $New
        # List.Add() stores the modification by reference - unlike @(( ... )),
        # which enumerates the collection-like DirectoryAttributeModification
        # and leaks its VALUES as array elements.
        $modificationList = [System.Collections.Generic.List[object]]::new()
        if ($Old) {
            $oldBytes = ConvertTo-AdUnicodePwd -Password $Old
            $modificationList.Add((ConvertTo-IdEntityLdapModification -Name 'unicodePwd' -Operation 'Delete' -Values (, $oldBytes)))
            $modificationList.Add((ConvertTo-IdEntityLdapModification -Name 'unicodePwd' -Operation 'Add' -Values (, $newBytes)))
            Write-Verbose 'Password self-change: unicodePwd Delete + Add.'
        }
        else {
            $modificationList.Add((ConvertTo-IdEntityLdapModification -Name 'unicodePwd' -Operation 'Replace' -Values (, $newBytes)))
            Write-Verbose 'Admin password reset: unicodePwd Replace.'
        }
        Invoke-IdEntityLdapModify -Session $activeSession -DistinguishedName $dn -Modifications $modificationList.ToArray()
    }
}
