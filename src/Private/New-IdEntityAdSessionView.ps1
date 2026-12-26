#Requires -Version 7.4

function New-IdEntityAdSessionView {
<#
.SYNOPSIS
    Builds the pipeline-visible view of an AD session record: every property
    except Credential.

.DESCRIPTION
    The internal pool record retains the caller's PSCredential so
    Repair-IdEntityAdSession can transparently rebind after server
    failures. That credential must NOT be reachable from the objects
    handed to user code (red-team finding SEC-04, option B), so
    Connect-AdDirectory and Get-AdDirectorySession return this view.
    Cmdlets receiving a view as -Session resolve it back to the live pool
    record by Key in Get-IdEntityActiveSession, so reconnects and
    connection updates keep working.
#>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Record
    )
    process {
        # OrderedDictionary + one [pscustomobject] conversion instead of
        # per-property Add-Member (Microsoft scripting-performance guidance).
        $properties = [ordered]@{}
        foreach ($property in $Record.PSObject.Properties) {
            if ($property.Name -eq 'Credential') { continue }
            $properties[$property.Name] = $property.Value
        }
        $view = [pscustomobject]$properties
        $view.PSObject.TypeNames.Insert(0, 'IdEntity.AdSession')
        return $view
    }
}
