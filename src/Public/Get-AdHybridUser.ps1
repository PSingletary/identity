#Requires -Version 7.4
<#
.SYNOPSIS
    Hybrid bridge: returns an on-prem AD user and its Entra ID counterpart
    side by side, for migration and audit workflows.

.DESCRIPTION
    Resolves the user over LDAP (via the active Connect-AdDirectory
    session), then matches it against Entra ID (via Connect-IdEntityEntra):
    first by onPremisesSecurityIdentifier (the synced objectSid), falling
    back to userPrincipalName. The output object (IdEntity.AdHybridUser)
    carries OnPremises (the decoded AD object), Entra (the Graph user), and
    MatchedOn ('onPremisesSecurityIdentifier', 'userPrincipalName', or
    'None').

    When the Entra side is unavailable (not connected), the AD half is
    still returned with a warning and Entra = $null.

.EXAMPLE
    Connect-AdDirectory -Domain corp.example.com
    Connect-IdEntityEntra -Scopes User.Read.All
    Get-AdHybridUser -Identity jdoe
#>
function Get-AdHybridUser {
    [CmdletBinding()]
    [OutputType('IdEntity.AdHybridUser')]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Identity,
        [object]$Session
    )
    process {
        $activeSession = Get-IdEntityActiveSession -Session $Session
        $entry = Get-IdEntityAdObjectDn -Session $activeSession -Identity $Identity -ClassFilter 'user' -NameAttribute 'sAMAccountName' -ExtraAttributes @(
            'objectSid', 'userPrincipalName', 'sAMAccountName', 'displayName', 'givenName', 'sn', 'mail', 'userAccountControl', 'whenCreated'
        )
        $onPremises = ConvertFrom-AdSearchResultEntry -Entry $entry -PSTypeName 'IdEntity.AdUser'

        $entraUser = $null
        $matchedOn = 'None'
        $sid = if ($onPremises.PSObject.Properties['objectSid']) { [string]$onPremises.objectSid } else { $null }
        $upn = if ($onPremises.PSObject.Properties['userPrincipalName']) { [string]$onPremises.userPrincipalName } else { $null }

        try {
            if ($sid) {
                $entraUser = @(Invoke-IdEntityEntraCommand -Command 'Get-MgUser' -Parameters @{
                    Filter = "onPremisesSecurityIdentifier eq '$sid'"
                    All    = $true
                })
                if (@($entraUser).Count -gt 0) {
                    $matchedOn = 'onPremisesSecurityIdentifier'
                    $entraUser = @($entraUser)[0]
                }
                else { $entraUser = $null }
            }
            if (-not $entraUser -and $upn) {
                $entraUser = @(Invoke-IdEntityEntraCommand -Command 'Get-MgUser' -Parameters @{
                    Filter = "userPrincipalName eq '$upn'"
                    All    = $true
                })
                if (@($entraUser).Count -gt 0) {
                    $matchedOn = 'userPrincipalName'
                    $entraUser = @($entraUser)[0]
                }
                else { $entraUser = $null }
            }
        }
        catch {
            Write-Warning ("The Entra ID side is unavailable ({0}); returning the on-premises object only. Run Connect-IdEntityEntra to enable the hybrid view." -f $_.Exception.Message)
        }

        [pscustomobject]@{
            PSTypeName  = 'IdEntity.AdHybridUser'
            Identity    = $Identity
            OnPremises  = $onPremises
            Entra       = $entraUser
            MatchedOn   = $matchedOn
        }
    }
}
