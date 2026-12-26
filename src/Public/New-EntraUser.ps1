#Requires -Version 7.4
<#
.SYNOPSIS
    Creates an Entra ID user (New-MgUser via the active backend).

.DESCRIPTION
    -Password (SecureString) creates the account enabled with that initial
    password; -ForceChangePasswordNextSignIn is honored via passwordProfile.
    Without -Password the account is created disabled (AccountEnabled
    $false), matching Graph semantics.
    -OtherProperties merges additional user properties into the request
    (e.g. @{ jobTitle = 'Lab' }; strings/ints/bools pass through).

.EXAMPLE
    New-EntraUser -DisplayName 'John Doe' -UserPrincipalName jdoe@corp.example.com -Password $sec -MailNickname jdoe
#>
function New-EntraUser {
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    param(
        [Parameter(Mandatory)]
        [string]$DisplayName,
        [Parameter(Mandatory)]
        [string]$UserPrincipalName,
        [Parameter(Mandatory)]
        [string]$MailNickname,
        [securestring]$Password,
        [switch]$ForceChangePasswordNextSignIn,
        [hashtable]$OtherProperties
    )
    process {
        $parameters = @{
            DisplayName       = $DisplayName
            UserPrincipalName = $UserPrincipalName
            MailNickname      = $MailNickname
            AccountEnabled    = [bool]$Password
        }
        if ($Password) {
            # Graph passwordProfile takes the plaintext over TLS; it is never
            # logged or echoed.
            $plain = [System.Net.NetworkCredential]::new([string]::Empty, $Password).Password
            $parameters['PasswordProfile'] = @{
                password                      = $plain
                forceChangePasswordNextSignIn = [bool]$ForceChangePasswordNextSignIn.IsPresent
            }
        }
        if ($OtherProperties) {
            foreach ($entry in $OtherProperties.GetEnumerator()) {
                $parameters[[string]$entry.Key] = $entry.Value
            }
        }
        if (-not $PSCmdlet.ShouldProcess($UserPrincipalName, 'create Entra ID user')) { return }
        Invoke-IdEntityEntraCommand -Command 'New-MgUser' -Parameters $parameters
    }
}
