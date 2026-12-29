#Requires -Version 7.4

function ConvertTo-IdEntityODataEscapedString {
<#
.SYNOPSIS
    Escapes a value for safe interpolation into an OData single-quoted string
    literal.

.DESCRIPTION
    OData string literals are single-quoted; a single quote inside the value
    is written as two single quotes (''). Everything else is returned
    unchanged. Used wherever IdEntity builds a filter literal by
    interpolation (caller-supplied -Filter values are raw OData and are never
    rewritten).
#>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Value
    )
    process {
        return $Value.Replace("'", "''")
    }
}
