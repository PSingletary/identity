#Requires -Version 7.4

function Invoke-IdEntityLdapDelete {
<#
.SYNOPSIS
    Sends a DeleteRequest, optionally with the AD tree-delete control
    (OID 1.2.840.113556.1.4.805) that removes a subtree (e.g. a non-empty OU)
    in a single operation.
#>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Session,
        [Parameter(Mandatory)]
        [string]$DistinguishedName,
        [switch]$TreeDelete
    )
    process {
        $request = [System.DirectoryServices.Protocols.DeleteRequest]::new($DistinguishedName)
        if ($TreeDelete) {
            [void]$request.Controls.Add([System.DirectoryServices.Protocols.DirectoryControl]::new('1.2.840.113556.1.4.805', $null, $true, $true))
            Write-Verbose ("Deleting '{0}' with the tree-delete control." -f $DistinguishedName)
        }
        else {
            Write-Verbose ("Deleting '{0}'." -f $DistinguishedName)
        }
        $null = Invoke-IdEntityLdapRequest -Session $Session -Request $request
    }
}
