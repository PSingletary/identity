#Requires -Version 7.4

function Resolve-IdEntityEntraCommand {
<#
.SYNOPSIS
    Resolves a canonical Microsoft Graph cmdlet name to the real command
    object and name for the active Entra backend.

.DESCRIPTION
    - Graph backend: the backend cmdlet name is the requested name unchanged;
      the command is resolved in a module named 'Microsoft.Graph' or
      'Microsoft.Graph.*'.
    - Entra backend: the name and parameter map come from
      Get-IdEntityEntraCommandMap; the command is resolved in a module named
      'Microsoft.Entra' or 'Microsoft.Entra.*'. An unknown Graph command name
      returns $null (callers throw IdEntityEntraCommandNotFound).

    Commands are looked up by name (never with Get-Command -Module, which
    misses submodule-only installs) and matched against module names by
    prefix. A candidate whose ModuleName equals the backend's ModuleName
    exactly always qualifies (how unit tests inject fake backends).

    IdEntity exports cmdlets whose names collide with the Entra SDK
    (Get-EntraUser, Get-EntraGroup, ...), and a module-scope Get-Command sees
    IdEntity's own function instead of the SDK one. After the direct
    Get-Command lookup fails, resolution therefore looks in loaded modules'
    ExportedCommands and finally in the available Microsoft.* submodules'
    ExportedCommands, importing the owning submodule into a child scope
    (-Scope Local) so the SDK cmdlet is obtained without clobbering IdEntity's
    own exported cmdlet in the caller's session.

    Returns @{ Command = <CommandInfo>; Name = <backend cmdlet name>; ParameterMap = @{ graphName = entraName } }
    or $null when no matching command is found.
#>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)]
        [string]$Command,
        [Parameter(Mandatory)]
        [hashtable]$Backend
    )
    process {
        $backendType = [string]$Backend.Type
        $backendCommandName = $Command
        $parameterMap = @{}
        if ($backendType -eq 'Entra') {
            $commandMap = Get-IdEntityEntraCommandMap
            if (-not $commandMap.ContainsKey($Command)) {
                return $null
            }
            $entry = $commandMap[$Command]
            $backendCommandName = [string]$entry.Entra
            if ($entry.ContainsKey('Parameters') -and $entry.Parameters) {
                foreach ($key in @($entry.Parameters.Keys)) {
                    $parameterMap[[string]$key] = [string]$entry.Parameters[$key]
                }
            }
        }

        $modulePrefix = if ($backendType -eq 'Entra') { 'Microsoft.Entra' } else { 'Microsoft.Graph' }
        $backendModuleName = [string]$Backend.ModuleName

        $matchesModule = {
            param([string]$ModuleName)
            if ([string]::IsNullOrEmpty($ModuleName)) { return $false }
            return ($ModuleName -eq $backendModuleName -or $ModuleName -eq $modulePrefix -or $ModuleName -like ("{0}.*" -f $modulePrefix))
        }

        # 1. Direct lookup (also triggers command discovery / autoloading for
        #    names that do not collide with an IdEntity cmdlet).
        $resolved = $null
        $candidates = @(Get-Command -Name $backendCommandName -ErrorAction SilentlyContinue)
        foreach ($candidate in $candidates) {
            if ([string]$candidate.ModuleName -eq $backendModuleName) { $resolved = $candidate; break }
        }
        if (-not $resolved) {
            foreach ($candidate in $candidates) {
                if (& $matchesModule ([string]$candidate.ModuleName)) { $resolved = $candidate; break }
            }
        }

        # 2. Loaded modules' exported commands: a colliding IdEntity cmdlet
        #    shadows the backend cmdlet in module scope, so Get-Command above
        #    cannot see it even though its module is loaded.
        if (-not $resolved) {
            $loadedModules = @(Get-Module -ErrorAction SilentlyContinue | Where-Object { $null -ne $_ -and (& $matchesModule ([string]$_.Name)) })
            $orderedModules = @($loadedModules | Where-Object { [string]$_.Name -eq $backendModuleName }) + @($loadedModules | Where-Object { [string]$_.Name -ne $backendModuleName })
            foreach ($module in $orderedModules) {
                if ($null -ne $module.ExportedCommands -and $module.ExportedCommands.ContainsKey($backendCommandName)) {
                    $resolved = $module.ExportedCommands[$backendCommandName]
                    break
                }
            }
        }

        # 3. Available submodules that export the cmdlet: import the owning
        #    submodule into a child scope so the CommandInfo can be obtained
        #    without clobbering IdEntity's own cmdlet of the same name in the
        #    session.
        if (-not $resolved) {
            $availableModules = @(
                Get-Module -ListAvailable -Name ("{0}.*" -f $modulePrefix) -ErrorAction SilentlyContinue |
                    Where-Object { $null -ne $_ -and $null -ne $_.ExportedCommands -and $_.ExportedCommands.ContainsKey($backendCommandName) }
            )
            foreach ($module in $availableModules) {
                try {
                    $resolved = & {
                        Import-Module -Name $module.Name -Scope Local -ErrorAction Stop -WarningAction SilentlyContinue
                        $localCandidates = @(Get-Command -Name $backendCommandName -ErrorAction SilentlyContinue)
                        foreach ($localCandidate in $localCandidates) {
                            if (& $matchesModule ([string]$localCandidate.ModuleName)) { return $localCandidate }
                        }
                        return $null
                    }
                    if ($resolved) { break }
                }
                catch {
                    Write-Verbose ("Could not import '{0}' while resolving '{1}'." -f $module.Name, $backendCommandName)
                }
            }
        }

        # 4. Last resort for the Authentication cmdlet itself (Connect-MgGraph /
        #    Connect-Entra): import the Authentication submodule and retry once.
        if (-not $resolved) {
            $authenticationModule = "{0}.Authentication" -f $modulePrefix
            try {
                Import-Module -Name $authenticationModule -Scope Local -ErrorAction Stop -WarningAction SilentlyContinue
                $localCandidates = @(Get-Command -Name $backendCommandName -ErrorAction SilentlyContinue)
                foreach ($localCandidate in $localCandidates) {
                    if (& $matchesModule ([string]$localCandidate.ModuleName)) { $resolved = $localCandidate; break }
                }
            }
            catch {
                Write-Verbose ("Could not import '{0}' while resolving '{1}'." -f $authenticationModule, $backendCommandName)
            }
        }

        if (-not $resolved) {
            return $null
        }

        return @{
            Command      = $resolved
            Name         = $backendCommandName
            ParameterMap = $parameterMap
        }
    }
}
