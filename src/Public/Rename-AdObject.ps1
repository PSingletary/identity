#Requires -Version 7.4

function Rename-AdObject {
<#
.SYNOPSIS
    Renames an Active Directory object (changes its RDN).

.DESCRIPTION
    Mirrors RSAT Rename-ADObject: -NewName is the new RDN VALUE; the RDN
    attribute prefix (CN/OU/DC) is preserved. The old RDN value is removed
    (DeleteOldRdn).

.PARAMETER Identity
    The AD object this command acts on: a group for the group cmdlets, the
    account for the user/computer cmdlets. Accepts a Distinguished Name,
    object GUID, SID, or sAMAccountName, resolved the same way as the RSAT
    ActiveDirectory module.
.PARAMETER NewName
    The new common name (CN) for the object.
.PARAMETER Session
    The IdEntity AD session to run against. Omit to use the current default
    session (see Connect-AdDirectory).
.EXAMPLE
    Rename-AdObject -Identity 'CN=Old Name,OU=Users,DC=corp,DC=example,DC=com' -NewName 'New Name'
#>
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
