#Requires -Version 7.4
<#
.SYNOPSIS
    Moves an Active Directory object to a different parent container/OU.

.DESCRIPTION
    Mirrors RSAT Move-ADObject: a ModifyDNRequest that keeps the current RDN
    and reparents the object under -TargetPath.

.EXAMPLE
    Move-AdObject -Identity 'CN=PC1,OU=Old,DC=corp,DC=example,DC=com' -TargetPath 'OU=New,DC=corp,DC=example,DC=com'
#>
function Move-AdObject {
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
        $request.DeleteOldRdn = $false
        $null = Invoke-IdEntityLdapRequest -Session $activeSession -Request $request
        Write-Verbose "Moved '$dn' under '$TargetPath'."
    }
}
