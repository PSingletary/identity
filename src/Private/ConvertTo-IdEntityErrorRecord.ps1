#Requires -Version 7.4
<#
.SYNOPSIS
    Builds the standardized ErrorRecord every IdEntity cmdlet throws.
#>
function ConvertTo-IdEntityErrorRecord {
    [CmdletBinding()]
    [OutputType([System.Management.Automation.ErrorRecord])]
    param(
        [Parameter(Mandatory)]
        [string]$Message,
        [Parameter(Mandatory)]
        [string]$ErrorId,
        [Parameter(Mandatory)]
        [System.Management.Automation.ErrorCategory]$Category,
        [Parameter()]
        $TargetObject = $null
    )
    $exception = [System.Exception]::new($Message)
    [System.Management.Automation.ErrorRecord]::new($exception, $ErrorId, $Category, $TargetObject)
}
