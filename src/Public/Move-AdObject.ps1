#Requires -Version 7.4

function Move-AdObject {
<#
.SYNOPSIS
    Moves an Active Directory object to a different parent container/OU.

.DESCRIPTION
    Mirrors RSAT Move-ADObject: a ModifyDNRequest that keeps the current RDN
    and reparents the object under -TargetPath.

.PARAMETER Identity
    The AD object this command acts on: a group for the group cmdlets, the
    account for the user/computer cmdlets. Accepts a Distinguished Name,
    object GUID, SID, or sAMAccountName, resolved the same way as the RSAT
    ActiveDirectory module.
.PARAMETER TargetPath
    The Distinguished Name of the destination OU or container the object is
    moved into.
.PARAMETER Session
    The IdEntity AD session to run against. Omit to use the current default
    session (see Connect-AdDirectory).
.EXAMPLE
    Move-AdObject -Identity 'CN=PC1,OU=Old,DC=corp,DC=example,DC=com' -TargetPath 'OU=New,DC=corp,DC=example,DC=com'
#>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Identity,
        [Parameter(Mandatory)]
        [string]$TargetPath,
        [object]$Session
    )
    process {
        $activeSession = Get-IdEntityActiveSession -Session $Session
        $entry = Get-IdEntityAdObjectDn -Session $activeSession -Identity $Identity
        $dn = [string]$entry.DistinguishedName
        # Current RDN (first DN component), e.g. 'CN=PC1'.
        $rdn = [regex]::Match($dn, '^((?:\\.|[^,])*)').Value
        if (-not $rdn) {
            throw (ConvertTo-IdEntityErrorRecord -Message ("Could not extract the RDN from '{0}'." -f $dn) -ErrorId 'IdEntityInvalidDn' -Category InvalidData -TargetObject $dn)
        }
        if (-not $PSCmdlet.ShouldProcess($dn, "move AD object to '$TargetPath'")) { return }
        $request = [System.DirectoryServices.Protocols.ModifyDNRequest]::new($dn, $TargetPath, $rdn)
        # DeleteOldRdn = $true even though the RDN is unchanged: Samba AD refuses
        # a ModifyDN with DeleteOldRdn = $false ("Old RDN must be deleted");
        # AD tolerates $true for a same-RDN move (the old value is the new value).
        $request.DeleteOldRdn = $true
        $null = Invoke-IdEntityLdapRequest -Session $activeSession -Request $request
        Write-Verbose "Moved '$dn' under '$TargetPath'."
    }
}
