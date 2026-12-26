#Requires -Version 7.4

function New-EntraUser {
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

.PARAMETER DisplayName
    The display name of the new object.
.PARAMETER UserPrincipalName
    The user principal name (sign-in name) of the new user, e.g.
    jdoe@corp.example.com.
.PARAMETER MailNickname
    The mail nickname (alias) of the new object.
.PARAMETER Password
    The initial password for the new user. Held in memory only; never
    written to logs.
.PARAMETER ForceChangePasswordNextSignIn
    Require the user to change the password at first sign-in.
.PARAMETER OtherProperties
    Hashtable of additional Graph properties set on the object, for example
    @{ jobTitle = 'Analyst' }.
.EXAMPLE
    New-EntraUser -DisplayName 'John Doe' -UserPrincipalName jdoe@corp.example.com -Password $sec -MailNickname jdoe
#>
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
