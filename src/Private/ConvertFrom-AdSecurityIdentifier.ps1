#Requires -Version 7.4

function ConvertFrom-AdSecurityIdentifier {
<#
.SYNOPSIS
    Converts a raw binary security identifier (SID) to its string (SDDL) form.
#>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('objectSid')]
        [AllowEmptyCollection()]
        [byte[]]$Sid
    )
    process {
        if ($Sid.Count -lt 8) {
            throw (ConvertTo-IdEntityErrorRecord -Message ('Invalid SID: expected at least 8 bytes, got {0}.' -f $Sid.Count) -ErrorId 'IdEntityInvalidSidLength' -Category InvalidData -TargetObject $Sid)
        }
        $revision = [int]$Sid[0]
        $subAuthorityCount = [int]$Sid[1]
        $requiredLength = 8 + (4 * $subAuthorityCount)
        if ($Sid.Count -lt $requiredLength) {
            throw (ConvertTo-IdEntityErrorRecord -Message ('Invalid SID: header declares {0} subauthorities ({1} bytes required) but only {2} bytes were present.' -f $subAuthorityCount, $requiredLength, $Sid.Count) -ErrorId 'IdEntityInvalidSidTruncated' -Category InvalidData -TargetObject $Sid)
        }

        # Identifier authority: 6 bytes, big-endian.
        $authority = [uint64]0
        for ($index = 2; $index -le 7; $index++) {
            $authority = ($authority -shl 8) -bor [uint64]$Sid[$index]
        }

        $result = [System.Text.StringBuilder]::new()
        [void]$result.Append('S-').Append($revision).Append('-').Append($authority)

        # Subauthorities: 4 bytes each, little-endian (per [MS-DTYP]).
        for ($index = 0; $index -lt $subAuthorityCount; $index++) {
            $offset = 8 + (4 * $index)
            $subAuthority = [uint32]([uint32]$Sid[$offset] -bor ([uint32]$Sid[$offset + 1] -shl 8) -bor ([uint32]$Sid[$offset + 2] -shl 16) -bor ([uint32]$Sid[$offset + 3] -shl 24))
            [void]$result.Append('-').Append($subAuthority)
        }
        $result.ToString()
    }
}
