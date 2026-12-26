#Requires -Version 7.4
<#
.SYNOPSIS
    Renames an Active Directory object (changes its RDN).

.DESCRIPTION
    Mirrors RSAT Rename-ADObject: -NewName is the new RDN VALUE; the RDN
    attribute prefix (CN/OU/DC) is preserved. The old RDN value is removed
    (DeleteOldRdn).

.EXAMPLE
    Rename-AdObject -Identity 'CN=Old Name,OU=Users,DC=corp,DC=example,DC=com' -NewName 'New Name'
#>
function Rename-AdObject {
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Identity,
        [Parameter(Mandatory)]
        [string]$NewName,
        [object]$Session
    )
    process {
        $activeSession = Get-IdEntityActiveSession -Session $Session
        $entry = Get-IdEntityAdObjectDn -Session $activeSession -Identity $Identity
        $dn = [string]$entry.DistinguishedName
        $rdn = [regex]::Match($dn, '^((?:\\.|[^,])*)').Value
        if (-not $rdn -or $rdn -notmatch '^([^=]+)=(.*)$') {
            throw (ConvertTo-IdEntityErrorRecord -Message ("Could not extract the RDN from '{0}'." -f $dn) -ErrorId 'IdEntityInvalidDn' -Category InvalidData -TargetObject $dn)
        }
        $rdnAttribute = $Matches[1]
        $newRdn = $rdnAttribute + '=' + (ConvertTo-IdEntityDnValue -Value $NewName)
        # Pass the CURRENT parent explicitly (an empty NewParentDistinguishedName
        # may be interpreted as the tree root on some stacks).
        $parentDn = ''
        if ($dn.Length -gt $rdn.Length) {
            $parentDn = $dn.Substring($rdn.Length).TrimStart(',')
        }
        if (-not $PSCmdlet.ShouldProcess($dn, "rename AD object to '$newRdn'")) { return }
        $request = [System.DirectoryServices.Protocols.ModifyDNRequest]::new($dn, $parentDn, $newRdn)
        $request.DeleteOldRdn = $true
        $null = Invoke-IdEntityLdapRequest -Session $activeSession -Request $request
        Write-Verbose "Renamed '$dn' to '$newRdn'."
    }
}
