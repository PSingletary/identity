#Requires -Version 7.4
<#
.SYNOPSIS
    Escapes a value for use inside a distinguished name component (RDN) per
    RFC 4514: leading/trailing spaces, and the DN special characters
    " + , ; < > \ and NUL.
#>
function ConvertTo-IdEntityDnValue {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Value
    )
    process {
        $escaped = $Value -replace '\\', '\\'
        $escaped = $escaped -replace '"', '\"'
        $escaped = $escaped -replace '\+', '\+'
        $escaped = $escaped -replace ',', '\,'
        $escaped = $escaped -replace ';', '\;'
        $escaped = $escaped -replace '<', '\<'
        $escaped = $escaped -replace '>', '\>'
        if ($escaped.Length -gt 0) {
            $escaped = $escaped -replace '^ ', '\ '
            $escaped = $escaped -replace ' $', '\ '
        }
        return $escaped
    }
}
