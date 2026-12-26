#Requires -Version 7.4

function ConvertFrom-AdFileTime {
<#
.SYNOPSIS
    Converts a Windows FILETIME (100ns intervals since 1601-01-01 UTC) to a
    DateTimeOffset.

.DESCRIPTION
    Accepts a [long], an 8-byte little-endian [byte[]], or a decimal [string].
    FILETIME 0 (never set) and Int64.MaxValue / 0x7FFFFFFFFFFFFFFF (never
    expires, e.g. accountExpires) return $null, mirroring how the RSAT
    ActiveDirectory cmdlets display these sentinels.
#>
    [CmdletBinding()]
    [OutputType([System.DateTimeOffset])]
    param(
        [Parameter(Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('pwdLastSet', 'accountExpires', 'lockoutTime', 'lastLogon', 'lastLogonTimestamp', 'badPwdTime')]
        [AllowEmptyCollection()]
        [object]$FileTime,
        [switch]$AsUtc
    )
    process {
        $value = [long]0
        if ($FileTime -is [byte[]]) {
            if ($FileTime.Count -ne 8) {
                throw (ConvertTo-IdEntityErrorRecord -Message ('Invalid FILETIME: expected 8 bytes, got {0}.' -f $FileTime.Count) -ErrorId 'IdEntityInvalidFileTimeBytes' -Category InvalidData -TargetObject $FileTime)
            }
            for ($index = 0; $index -lt 8; $index++) {
                $value = $value -bor ([long]$FileTime[$index] -shl (8 * $index))
            }
        }
        elseif ($FileTime -is [string]) {
            $parsed = [long]0
            $ok = [long]::TryParse($FileTime, [System.Globalization.NumberStyles]::Integer, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$parsed)
            if (-not $ok) {
                throw (ConvertTo-IdEntityErrorRecord -Message ("Invalid FILETIME string: '$FileTime' is not an integer.") -ErrorId 'IdEntityInvalidFileTimeString' -Category InvalidData -TargetObject $FileTime)
            }
            $value = $parsed
        }
        elseif ($FileTime -is [long] -or $FileTime -is [int] -or $FileTime -is [uint32]) {
            $value = [long]$FileTime
        }
        else {
            throw (ConvertTo-IdEntityErrorRecord -Message ('Unsupported FILETIME input type: {0}. Expected [long], [byte[]] (8 bytes), or decimal [string].' -f $FileTime.GetType().FullName) -ErrorId 'IdEntityInvalidFileTimeType' -Category InvalidData -TargetObject $FileTime)
        }

        # 0 = never set; Int64.MaxValue = never expires -> both display as $null.
        if ($value -le 0 -or $value -ge [long]::MaxValue) {
            return
        }
        $result = [System.DateTimeOffset]::FromFileTime($value)
        if ($AsUtc) {
            return $result.ToUniversalTime()
        }
        return $result
    }
}
