#Requires -Version 7.4

function Get-IdEntityEntraBackend {
<#
.SYNOPSIS
    Resolves which Entra backend (Microsoft.Graph primary, Microsoft.Entra
    alternative) the Entra cmdlets should use.

.DESCRIPTION
    Resolution order:

      1. A previously recorded backend (Connect-IdEntityEntra ran already).
      2. -UseEntraModule -> Microsoft.Entra (errors with install guidance
         when it is not installed).
      3. Microsoft.Graph when installed.
      4. Microsoft.Entra when Graph is not installed but Entra is.
      5. Otherwise an actionable error: the AD (LDAP) half of IdEntity works
         fully without either module; installing one enables the Entra half.

    -Import loads the backend module into the session on first use.
    Returns a hashtable: @{ ModuleName; Type; Connected; ConnectedAtUtc }.
#>
    [CmdletBinding()]
    param(
        [switch]$UseEntraModule,
        [switch]$Import
    )
    process {
        if ($script:IdEntityEntraBackend) {
            $backend = $script:IdEntityEntraBackend
        }
        else {
            $graphAvailable = [bool](Get-Module -ListAvailable -Name Microsoft.Graph)
            $entraAvailable = [bool](Get-Module -ListAvailable -Name Microsoft.Entra)
            if ($UseEntraModule) {
                if (-not $entraAvailable) {
                    throw (ConvertTo-IdEntityErrorRecord -Message @'
The Microsoft.Entra module is not installed but -UseEntraModule was
requested. Install it with:

    Install-Module Microsoft.Entra -Scope CurrentUser

(or omit -UseEntraModule to use Microsoft.Graph instead).
'@ -ErrorId 'IdEntityEntraBackendMissing' -Category NotInstalled)
                }
                $backend = @{ ModuleName = 'Microsoft.Entra'; Type = 'Entra'; Connected = $false }
            }
            elseif ($graphAvailable) {
                $backend = @{ ModuleName = 'Microsoft.Graph'; Type = 'Graph'; Connected = $false }
            }
            elseif ($entraAvailable) {
                $backend = @{ ModuleName = 'Microsoft.Entra'; Type = 'Entra'; Connected = $false }
            }
            else {
                throw (ConvertTo-IdEntityErrorRecord -Message @'
Neither Microsoft.Graph nor Microsoft.Entra is installed, so the Entra ID
half of IdEntity is unavailable. The on-prem AD (LDAP) half works fully
without them. To enable the Entra half, install a backend:

    Install-Module Microsoft.Graph -Scope CurrentUser   (primary, recommended)
    Install-Module Microsoft.Entra  -Scope CurrentUser   (alternative)

then run Connect-IdEntityEntra.
'@ -ErrorId 'IdEntityEntraBackendMissing' -Category NotInstalled)
            }
        }
        if ($Import) {
            $loaded = Get-Module -Name $backend.ModuleName -ErrorAction SilentlyContinue
            if (-not $loaded) {
                Write-Verbose ("Importing '{0}' (first Entra cmdlet use this session)." -f $backend.ModuleName)
                Import-Module -Name $backend.ModuleName -ErrorAction Stop
            }
        }
        return $backend
    }
}
