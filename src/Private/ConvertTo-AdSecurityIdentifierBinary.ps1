#Requires -Version 7.4

function ConvertTo-AdSecurityIdentifierBinary {
<#
.SYNOPSIS
    Converts an SDDL-form SID string ('S-1-5-21-...') to raw binary bytes.
#>
    [CmdletBinding()]
    [OutputType([byte[]])]
    param(
        [Parameter(Mandatory, ValueFromPipeline)]
        [ValidatePattern('(?i)^S-\d{1,3}-\d{1,15}(?:-\d{1,10})+$')]
        [string]$Sid
    )
    process {
        $parts = $Sid -split '-'
        $revision = [int]$parts[1]
        if ($revision -ne 1) {
            throw (ConvertTo-IdEntityErrorRecord -Message ("Invalid SID '$Sid': only revision 1 is supported.") -ErrorId 'IdEntityInvalidSidRevision' -Category InvalidData -TargetObject $Sid)
        }
        $authority = [uint64]$parts[2]
        if ($authority -gt [uint64]281474976710655) {
            throw (ConvertTo-IdEntityErrorRecord -Message ("Invalid SID '$Sid': identifier authority exceeds the 48-bit maximum.") -ErrorId 'IdEntityInvalidSidAuthority' -Category InvalidData -TargetObject $Sid)
        }
        $subAuthorities = [System.Collections.Generic.List[uint64]]::new()
        for ($index = 3; $index -lt $parts.Count; $index++) {
            $subAuthorities.Add([uint64]$parts[$index])
        }
        if ($subAuthorities.Count -gt 15) {
            throw (ConvertTo-IdEntityErrorRecord -Message ("Invalid SID '$Sid': at most 15 subauthorities are supported (got {0})." -f $subAuthorities.Count) -ErrorId 'IdEntityInvalidSidTooManySubAuthorities' -Category InvalidData -TargetObject $Sid)
        }

        $bytes = [System.Collections.Generic.List[byte]]::new()
        $bytes.Add([byte]$revision)
        $bytes.Add([byte]$subAuthorities.Count)
        for ($shift = 40; $shift -ge 0; $shift -= 8) {
            $bytes.Add([byte](($authority -shr $shift) -band 0xFF))
        }
        foreach ($subAuthority in $subAuthorities) {
            if ($subAuthority -gt [uint64]4294967295) {
                throw (ConvertTo-IdEntityErrorRecord -Message ("Invalid SID '$Sid': a subauthority exceeds the uint32 maximum.") -ErrorId 'IdEntityInvalidSidSubAuthority' -Category InvalidData -TargetObject $Sid)
            }
            $bytes.Add([byte]($subAuthority -band 0xFF))
            $bytes.Add([byte](($subAuthority -shr 8) -band 0xFF))
            $bytes.Add([byte](($subAuthority -shr 16) -band 0xFF))
            $bytes.Add([byte](($subAuthority -shr 24) -band 0xFF))
        }
        $bytes.ToArray()
    }
}
