<#
.SYNOPSIS
    Audit: list every user with its on-prem and Entra ID representations.

.DESCRIPTION
    Requires an AD session and an Entra session:
        Connect-AdDirectory -Domain corp.example.com
        Connect-IdEntityEntra -Scopes User.Read.All
#>
$users = Get-AdUser -Filter "Enabled -eq `$true" -Properties userPrincipalName,whenCreated

$report = foreach ($user in $users) {
    $hybrid = Get-AdHybridUser -Identity $user.SamAccountName
    [pscustomobject]@{
        SamAccountName = $user.SamAccountName
        OnPremisesDn   = $user.DistinguishedName
        EntraId        = if ($hybrid.Entra) { $hybrid.Entra.UserPrincipalName } else { $null }
        MatchedOn      = $hybrid.MatchedOn
        Enabled        = $user.Enabled
    }
}

$report | Sort-Object MatchedOn, SamAccountName
$report | Where-Object { $_.MatchedOn -eq 'None' } |
    Format-Table -AutoSize   # users with no Entra counterpart - sync gaps
