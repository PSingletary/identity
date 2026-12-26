#Requires -Version 7.4

function ConvertTo-IdEntityLdapModification {
<#
.SYNOPSIS
    Builds a DirectoryAttributeModification for a ModifyRequest.

.DESCRIPTION
    Value typing: byte[] passes through raw (binary attributes such as
    unicodePwd); ints/longs are converted to their decimal string form (how
    AD stores integer-syntax values); bools become TRUE/FALSE; everything
    else is stringified. Operation 'Delete' with no values deletes the whole
    attribute; with values it deletes those specific values (RSAT -Remove vs
    -Clear semantics).
#>
    [CmdletBinding()]
    # [object[]] listed because of the comma-wrap return (a bare
    # DirectoryAttributeModification return would be enumerated by the output
    # pipeline; see the note in process).
    [OutputType([System.DirectoryServices.Protocols.DirectoryAttributeModification], [object[]])]
    param(
        [Parameter(Mandatory)]
        [string]$Name,
        [Parameter(Mandatory)]
        [ValidateSet('Add', 'Delete', 'Replace')]
        [string]$Operation,
        [object[]]$Values = @()
    )
    process {
        $modification = [System.DirectoryServices.Protocols.DirectoryAttributeModification]::new()
        $modification.Name = $Name
        $modification.Operation = [System.DirectoryServices.Protocols.DirectoryAttributeOperation]::$Operation
        foreach ($value in $Values) {
            if ($null -eq $value) { continue }
            if ($value -is [byte[]]) {
                [void]$modification.Add([byte[]]$value)
            }
            elseif ($value -is [System.Uri]) {
                [void]$modification.Add($value)
            }
            elseif ($value -is [bool]) {
                [void]$modification.Add($(if ($value) { 'TRUE' } else { 'FALSE' }))
            }
            elseif ($value -is [int] -or $value -is [long] -or $value -is [uint32]) {
                [void]$modification.Add([string]$value)
            }
            else {
                [void]$modification.Add([string]$value)
            }
        }
        # Comma-wrap: DirectoryAttributeModification is itself a collection
        # (inherits DirectoryAttribute), so a bare return would get ENUMERATED
        # by the output pipeline - callers using @((ConvertTo-...)) would
        # receive the modification's VALUES instead of the modification.
        return , $modification
    }
}
