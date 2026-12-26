#Requires -Version 7.4

function ConvertFrom-AdObjectGuid {
<#
.SYNOPSIS
    Converts a raw 16-byte objectGuid to a System.Guid.
#>
    [CmdletBinding()]
    [OutputType([System.Guid])]
    param(
        [Parameter(Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        # NOTE: no Alias here - an alias differing only by case from the
        # parameter name (objectGuid vs ObjectGuid) is a binding conflict.
        [AllowEmptyCollection()]
        [byte[]]$ObjectGuid
    )
    process {
        if ($ObjectGuid.Count -ne 16) {
            throw (ConvertTo-IdEntityErrorRecord -Message ('Invalid objectGuid: expected 16 bytes, got {0}.' -f $ObjectGuid.Count) -ErrorId 'IdEntityInvalidGuidLength' -Category InvalidData -TargetObject $ObjectGuid)
        }
        [System.Guid]::new($ObjectGuid)
    }
}
