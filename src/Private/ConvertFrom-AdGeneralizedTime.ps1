#Requires -Version 7.4

function ConvertFrom-AdGeneralizedTime {
<#
.SYNOPSIS
    Converts an Active Directory generalized-time string (e.g.
    '20260125120530.0Z', '20260125120530+0200') to a DateTimeOffset.
#>
    [CmdletBinding()]
    [OutputType([System.DateTimeOffset])]
    param(
        [Parameter(Mandatory, ValueFromPipeline)]
        [ValidateNotNullOrEmpty()]
        [string]$Value
    )
    process {
        # NOTE: a literal 'Z' in a custom format does NOT mark the value UTC,
        # so parse with AssumeUniversal + AdjustToUniversal; otherwise 12:05:30Z
        # in a +05:00 timezone decodes as 17:05:30Z.
        $styles = [System.Globalization.DateTimeStyles]::AssumeUniversal -bor [System.Globalization.DateTimeStyles]::AdjustToUniversal
        $formats = @(
            "yyyyMMddHHmmss.f'Z'", "yyyyMMddHHmmss'Z'",
            "yyyyMMddHHmmss.fzzz", "yyyyMMddHHmmsszzz",
            "yyyyMMddHHmmss.ff'Z'", "yyyyMMddHHmmss.fff'Z'"
        )
        foreach ($format in $formats) {
            $parsed = [System.DateTimeOffset]::MinValue
            if ([System.DateTimeOffset]::TryParseExact($Value, $format, [System.Globalization.CultureInfo]::InvariantCulture, $styles, [ref]$parsed)) {
                return $parsed
            }
        }
        # Generalized time with a raw offset like 20260125120530.0+0200:
        # normalize '+HHMM' to '+HH:MM' and retry.
        $normalized = $Value -replace '([+-]\d{2})(\d{2})$', '$1:$2'
        if ($normalized -ne $Value) {
            foreach ($format in $formats) {
                $parsed = [System.DateTimeOffset]::MinValue
                if ([System.DateTimeOffset]::TryParseExact($normalized, $format, [System.Globalization.CultureInfo]::InvariantCulture, $styles, [ref]$parsed)) {
                    return $parsed
                }
            }
        }
        throw (ConvertTo-IdEntityErrorRecord -Message ("'{0}' is not a valid AD generalized time value (expected e.g. 20260125120530.0Z)." -f $Value) -ErrorId 'IdEntityInvalidGeneralizedTime' -Category InvalidData -TargetObject $Value)
    }
}
