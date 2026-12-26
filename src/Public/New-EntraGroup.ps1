#Requires -Version 7.4

function New-EntraGroup {
<#
.SYNOPSIS
    Creates an Entra ID group (New-MgGroup via the active backend).

.DESCRIPTION
    Defaults: a security-enabled, non-mail-enabled group; -Unified creates
    a Microsoft 365 group. -OtherProperties merges additional group
    attributes.

.PARAMETER DisplayName
    The display name of the new object.
.PARAMETER MailNickname
    The mail nickname (alias) of the new object.
.PARAMETER Description
    The group description (Graph description property).
.PARAMETER Unified
    Create a Microsoft 365 group instead of a plain security/distribution
    group.
.PARAMETER MailEnabled
    Create the group mail-enabled (requires an Exchange Online backend).
.PARAMETER SecurityEnabled
    Create the group security-enabled.
.PARAMETER OtherProperties
    Hashtable of additional Graph properties set on the object, for example
    @{ jobTitle = 'Analyst' }.
.EXAMPLE
    New-EntraGroup -DisplayName 'Lab Users' -MailNickname 'labusers'
#>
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
