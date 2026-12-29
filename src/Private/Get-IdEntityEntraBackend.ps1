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

    Availability is probed by module-name prefix: a submodule-only install
    (Microsoft.Graph.Users, Microsoft.Entra.Authentication, ...) counts as
    available even though no module named exactly 'Microsoft.Graph' or
    'Microsoft.Entra' exists.

    -Import loads the backend into the session on first use: the meta module
    when it exists, otherwise the backend's Authentication submodule (the
    remaining submodule cmdlets autoload through Get-Command).

    Returns a hashtable: @{ ModuleName; ModulePrefix; Type; Connected; ConnectedAtUtc }.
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
            $graphModules = @(Get-Module -ListAvailable -Name 'Microsoft.Graph' -ErrorAction SilentlyContinue | Where-Object { $null -ne $_ })
            if ($graphModules.Count -eq 0) {
                $graphModules = @(Get-Module -ListAvailable -Name 'Microsoft.Graph.*' -ErrorAction SilentlyContinue | Where-Object { $null -ne $_ })
            }
            $graphAvailable = $graphModules.Count -gt 0
            $entraModules = @(Get-Module -ListAvailable -Name 'Microsoft.Entra' -ErrorAction SilentlyContinue | Where-Object { $null -ne $_ })
            if ($entraModules.Count -eq 0) {
                $entraModules = @(Get-Module -ListAvailable -Name 'Microsoft.Entra.*' -ErrorAction SilentlyContinue | Where-Object { $null -ne $_ })
            }
            $entraAvailable = $entraModules.Count -gt 0
            if ($UseEntraModule) {
                if (-not $entraAvailable) {
                    throw (ConvertTo-IdEntityErrorRecord -Message @'
The Microsoft.Entra module is not installed but -UseEntraModule was
requested. Install it with:

    Install-Module Microsoft.Entra -Scope CurrentUser

(or omit -UseEntraModule to use Microsoft.Graph instead).
'@ -ErrorId 'IdEntityEntraBackendMissing' -Category NotInstalled)
                }
                $backend = @{ ModuleName = 'Microsoft.Entra'; ModulePrefix = 'Microsoft.Entra'; Type = 'Entra'; Connected = $false }
            }
            elseif ($graphAvailable) {
                $backend = @{ ModuleName = 'Microsoft.Graph'; ModulePrefix = 'Microsoft.Graph'; Type = 'Graph'; Connected = $false }
            }
            elseif ($entraAvailable) {
                $backend = @{ ModuleName = 'Microsoft.Entra'; ModulePrefix = 'Microsoft.Entra'; Type = 'Entra'; Connected = $false }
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
            # Any already-loaded module of the backend family counts as loaded.
            # With a submodule-only install (or a session where Microsoft.Graph.Users
            # autoloaded) the meta module name is not in the session at all, and
            # trying to import it would fail even though the backend is usable.
            $loaded = @(Get-Module -ErrorAction SilentlyContinue | Where-Object {
                    $null -ne $_ -and ([string]$_.Name -eq [string]$backend.ModuleName -or [string]$_.Name -like ("{0}.*" -f $backend.ModuleName))
                })
            if ($loaded.Count -eq 0) {
                $importName = $backend.ModuleName
                $metaModules = @(Get-Module -ListAvailable -Name $backend.ModuleName -ErrorAction SilentlyContinue | Where-Object { $null -ne $_ })
                if ($metaModules.Count -eq 0) {
                    $subModules = @(Get-Module -ListAvailable -Name ("{0}.*" -f $backend.ModuleName) -ErrorAction SilentlyContinue | Where-Object { $null -ne $_ })
                    if ($subModules.Count -gt 0) {
                        $importName = "{0}.Authentication" -f $backend.ModuleName
                    }
                }
                Write-Verbose ("Importing '{0}' (first Entra cmdlet use this session)." -f $importName)
                Import-Module -Name $importName -ErrorAction Stop
            }
        }
        return $backend
    }
}
