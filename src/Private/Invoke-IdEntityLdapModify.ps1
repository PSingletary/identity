#Requires -Version 7.4
<#
.SYNOPSIS
    Sends a ModifyRequest with the given DirectoryAttributeModification list.
#>
function Invoke-IdEntityLdapModify {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Session,
        [Parameter(Mandatory)]
        [string]$DistinguishedName,
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Modifications
    )
    process {
        $request = [System.DirectoryServices.Protocols.ModifyRequest]::new($DistinguishedName, [System.DirectoryServices.Protocols.DirectoryAttributeModification[]]$Modifications)
        Write-Verbose ("Modifying '{0}': {1}" -f $DistinguishedName, (($Modifications | ForEach-Object { '{0}={1}' -f $_.Operation, $_.Name }) -join ', '))
        $null = Invoke-IdEntityLdapRequest -Session $Session -Request $request
    }
}
