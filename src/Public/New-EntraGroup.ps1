#Requires -Version 7.4
<#
.SYNOPSIS
    Creates an Entra ID group (New-MgGroup via the active backend).

.DESCRIPTION
    Defaults: a security-enabled, non-mail-enabled group; -Unified creates
    a Microsoft 365 group. -OtherProperties merges additional group
    attributes.

.EXAMPLE
    New-EntraGroup -DisplayName 'Lab Users' -MailNickname 'labusers'
#>
function New-EntraGroup {
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    param(
        [Parameter(Mandatory)]
        [string]$DisplayName,
        [Parameter(Mandatory)]
        [string]$MailNickname,
        [string]$Description,
        [switch]$Unified,
        [bool]$MailEnabled = $false,
        [bool]$SecurityEnabled = $true,
        [hashtable]$OtherProperties
    )
    process {
        $parameters = @{
            DisplayName    = $DisplayName
            MailNickname   = $MailNickname
            MailEnabled    = $MailEnabled
            SecurityEnabled = $SecurityEnabled
        }
        if ($Unified) { $parameters['GroupTypes'] = @('Unified') }
        if ($Description) { $parameters['Description'] = $Description }
        if ($OtherProperties) {
            foreach ($entry in $OtherProperties.GetEnumerator()) {
                $parameters[[string]$entry.Key] = $entry.Value
            }
        }
        if (-not $PSCmdlet.ShouldProcess($DisplayName, 'create Entra ID group')) { return }
        Invoke-IdEntityEntraCommand -Command 'New-MgGroup' -Parameters $parameters
    }
}
