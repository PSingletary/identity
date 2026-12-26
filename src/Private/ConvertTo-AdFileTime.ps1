#Requires -Version 7.4

function ConvertTo-AdFileTime {
<#
.SYNOPSIS
    Converts a DateTimeOffset/DateTime to a Windows FILETIME integer.
#>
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
