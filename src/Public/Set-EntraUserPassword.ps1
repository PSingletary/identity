#Requires -Version 7.4

function Set-EntraUserPassword {
<#
.SYNOPSIS
    Resets an Entra ID user password (Update-MgUser -PasswordProfile via the
    active backend).

.DESCRIPTION
    The new password is written to the Graph passwordProfile over TLS; it
    is never logged or echoed. Requires application permissions
    (UserAuthenticationMethod.ReadWrite.All / Directory.AccessAsUser.All
    depending on the backend session type) - delegated user sessions
    typically cannot reset other users' passwords.

.PARAMETER Identity
    The Entra object this command acts on: a user, group, or service
    principal identified by UPN, displayName, or objectId (GUID).
.PARAMETER New
    The new password, supplied as a SecureString inside a PSCredential.
    Never logged.
.PARAMETER ForceChangePasswordNextSignIn
    Require the user to change the password at first sign-in.
.EXAMPLE
    Set-EntraUserPassword -Identity jdoe@corp.example.com -New $secure -ForceChangePasswordNextSignIn
#>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Identity,
        [Parameter(Mandatory)]
        [securestring]$New,
        [switch]$ForceChangePasswordNextSignIn
    )
    process {
        if (-not $PSCmdlet.ShouldProcess($Identity, 'reset Entra ID user password')) { return }
        $plain = [System.Net.NetworkCredential]::new([string]::Empty, $New).Password
        Invoke-IdEntityEntraCommand -Command 'Update-MgUser' -Parameters @{
            UserId          = $Identity
            PasswordProfile = @{
                password                      = $plain
                forceChangePasswordNextSignIn = [bool]$ForceChangePasswordNextSignIn.IsPresent
            }
        }
    }
}
