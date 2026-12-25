#Requires -Version 7.4
<#
.SYNOPSIS
    Converts a DateTimeOffset/DateTime to a Windows FILETIME integer.
#>
function ConvertTo-AdFileTime {
    [CmdletBinding()]
    [OutputType([long])]
    param(
        [Parameter(Mandatory, ValueFromPipeline)]
        [System.DateTimeOffset]$DateTime
    )
    process {
        return $DateTime.UtcDateTime.ToFileTime()
    }
}
