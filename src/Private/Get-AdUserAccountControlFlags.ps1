#Requires -Version 7.4

function Get-AdUserAccountControlFlags {
<#
.SYNOPSIS
    Decodes a raw userAccountControl integer into the IdEntityUserAccountControl
    [Flags] enum (NormalAccount, AccountDisable, DontExpirePassword, ...).
#>
    [CmdletBinding()]
    [OutputType([IdEntityUserAccountControl])]
    param(
        [Parameter(Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [ValidateRange(0, 2147483647)]
        [int]$UserAccountControl
    )
    process {
        # [Enum]::ToObject tolerates undefined bits instead of throwing on
        # future flag values, unlike a PowerShell cast.
        [System.Enum]::ToObject([IdEntityUserAccountControl], $UserAccountControl)
    }
}
