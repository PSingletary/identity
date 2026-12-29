#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
<#
    Real-SDK contract tests.

    These run ONLY when the real Microsoft.Graph.* / Microsoft.Entra.* modules
    are installed (the sdk-contract CI job installs them). When a module set is
    absent every test that needs it skips itself with an explicit reason
    (Set-ItResult -Skipped) - it never silently passes.

    Asserted against the installed modules:
      - every canonical Graph cmdlet name used by a `-Command '...'` call site
        in src/ resolves to a Microsoft.Graph* module command
      - every Get-IdEntityEntraCommandMap entry's Entra name resolves to a
        Microsoft.Entra* module command, and every renamed parameter exists on
        that real cmdlet (by name or alias)
      - Connect-MgGraph + Connect-Entra accept UseDeviceCode (Connect-Entra via
        definition/help text: .Parameters is empty on that SDK cmdlet)
      - the verified parameter facts for Get-MgUser / Get-EntraUser /
        Remove-MgGroupMemberDirectoryObjectByRef / Remove-EntraGroupMember
#>
BeforeAll {
    $script:repoRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
    $moduleManifest = Join-Path -Path $script:repoRoot -ChildPath 'src/IdEntity.psd1'
    Import-Module $moduleManifest -Force -ErrorAction Stop

    $script:graphSubmodules = @(
        'Microsoft.Graph.Authentication',
        'Microsoft.Graph.Users',
        'Microsoft.Graph.Groups',
        'Microsoft.Graph.Reports',
        'Microsoft.Graph.Identity.DirectoryManagement',
        'Microsoft.Graph.Applications'
    )
    $script:entraSubmodules = @(
        'Microsoft.Entra.Authentication',
        'Microsoft.Entra.Users',
        'Microsoft.Entra.Groups',
        'Microsoft.Entra.Reports',
        'Microsoft.Entra.DirectoryManagement',
        'Microsoft.Entra.Applications'
    )
    $script:importedRealModules = [System.Collections.Generic.List[string]]::new()

    foreach ($moduleName in @($script:graphSubmodules + $script:entraSubmodules)) {
        if (Get-Module -ListAvailable -Name $moduleName) {
            $null = Import-Module -Name $moduleName -Force -ErrorAction Stop
            $script:importedRealModules.Add($moduleName)
        }
    }

    # Get-Command -Module <prefix>.* lists commands of the LOADED submodules
    # without being shadowed by IdEntity's own same-named exports.
    $script:graphCatalog = @{}
    foreach ($command in @(Get-Command -Module 'Microsoft.Graph.*' -ErrorAction SilentlyContinue)) {
        $script:graphCatalog[[string]$command.Name] = $command
    }
    $script:entraCatalog = @{}
    foreach ($command in @(Get-Command -Module 'Microsoft.Entra.*' -ErrorAction SilentlyContinue)) {
        $script:entraCatalog[[string]$command.Name] = $command
    }

    function Test-CommandParameter {
        param(
            $Command,
            [string]$Name
        )
        if ($null -eq $Command) { return $false }
        $keys = @($Command.Parameters.Keys)
        if ($keys.Count -eq 0) {
            # Connect-Entra exposes no parameter metadata in a fresh process;
            # fall back to the definition text (it contains the param block).
            $definition = [string]$Command.Definition
            return [bool]($definition -match ('\$' + [regex]::Escape($Name) + '\b'))
        }
        foreach ($key in $keys) {
            if ([string]$key -ieq $Name) { return $true }
        }
        foreach ($metadata in @($Command.Parameters.Values)) {
            foreach ($alias in @($metadata.Aliases)) {
                if ([string]$alias -ieq $Name) { return $true }
            }
        }
        return $false
    }
}
AfterAll {
    foreach ($moduleName in $script:importedRealModules) {
        Remove-Module -Name $moduleName -Force -ErrorAction SilentlyContinue
    }
    Remove-Module -Name IdEntity -Force -ErrorAction SilentlyContinue
}

Describe 'Real SDK contract: Graph command names used in src' {
    It 'every canonical Graph -Command name in src resolves to a Microsoft.Graph* module command' {
        if ($script:graphCatalog.Count -eq 0) {
            Set-ItResult -Skipped -Because 'Microsoft.Graph* submodules are not installed.'
            return
        }
        $names = [System.Collections.Generic.SortedSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        $sourceFiles = @(
            Get-ChildItem -Path (Join-Path -Path $script:repoRoot -ChildPath 'src/Public') -Filter '*.ps1' -File -ErrorAction SilentlyContinue
            Get-ChildItem -Path (Join-Path -Path $script:repoRoot -ChildPath 'src/Private') -Filter '*.ps1' -File -ErrorAction SilentlyContinue
        )
        foreach ($file in $sourceFiles) {
            $text = Get-Content -LiteralPath $file.FullName -Raw
            foreach ($match in [regex]::Matches($text, "-Command\s+['""]([^'""]+)['""]")) {
                $name = $match.Groups[1].Value
                if ($name -match '^(Get|New|Set|Remove|Update|Add)-Mg[A-Za-z]+$') {
                    [void]$names.Add($name)
                }
            }
        }
        @($names).Count | Should -BeGreaterThan 0
        foreach ($name in $names) {
            $script:graphCatalog.ContainsKey($name) | Should -BeTrue -Because "'$name' is used by an Invoke-IdEntityEntraCommand -Command call site in src and must exist in a Microsoft.Graph* module"
            [string]$script:graphCatalog[$name].ModuleName | Should -Match '^Microsoft\.Graph'
        }
    }
}

Describe 'Real SDK contract: Entra command map' {
    It 'every map entry Entra name exists in a Microsoft.Entra* module and every renamed parameter exists on it' {
        if ($script:entraCatalog.Count -eq 0) {
            Set-ItResult -Skipped -Because 'Microsoft.Entra* submodules are not installed.'
            return
        }
        $map = InModuleScope -ModuleName IdEntity { Get-IdEntityEntraCommandMap }
        $map | Should -Not -BeNullOrEmpty
        foreach ($graphName in @($map.Keys)) {
            $entry = $map[$graphName]
            $entraName = [string]$entry['Entra']
            $entraName | Should -Not -BeNullOrEmpty -Because "$graphName must map to an Entra cmdlet"
            $script:entraCatalog.ContainsKey($entraName) | Should -BeTrue -Because "$entraName (mapped from $graphName) must exist in a Microsoft.Entra* module"
            $command = $script:entraCatalog[$entraName]
            [string]$command.ModuleName | Should -Match '^Microsoft\.Entra'
            $parameters = if ($entry.ContainsKey('Parameters')) { $entry['Parameters'] } else { $null }
            if ($parameters) {
                foreach ($graphParameter in @($parameters.Keys)) {
                    $entraParameter = [string]$parameters[$graphParameter]
                    if ([string]::IsNullOrEmpty($entraParameter)) { continue }   # explicit drop, e.g. ConsistencyLevel
                    (Test-CommandParameter -Command $command -Name $entraParameter) | Should -BeTrue -Because "$entraName must accept '$entraParameter' (renamed from '$graphParameter')"
                }
            }
        }
    }

    It 'the map carries an entry for Connect-MgGraph -> Connect-Entra' {
        if ($script:entraCatalog.Count -eq 0) {
            Set-ItResult -Skipped -Because 'Microsoft.Entra* submodules are not installed.'
            return
        }
        $entry = InModuleScope -ModuleName IdEntity {
            $map = Get-IdEntityEntraCommandMap
            if ($map.ContainsKey('Connect-MgGraph')) { $map['Connect-MgGraph'] } else { $null }
        }
        $entry | Should -Not -BeNullOrEmpty
        $entry['Entra'] | Should -Be 'Connect-Entra'
    }
}

Describe 'Real SDK contract: connect cmdlets accept UseDeviceCode' {
    It 'Connect-MgGraph accepts UseDeviceCode (by parameter name or alias)' {
        if ($script:graphCatalog.Count -eq 0) {
            Set-ItResult -Skipped -Because 'Microsoft.Graph* submodules are not installed.'
            return
        }
        $connect = $script:graphCatalog['Connect-MgGraph']
        if (-not $connect) {
            Set-ItResult -Skipped -Because 'Connect-MgGraph is not available (Microsoft.Graph.Authentication not installed).'
            return
        }
        $accepted = (Test-CommandParameter -Command $connect -Name 'UseDeviceCode') -or (Test-CommandParameter -Command $connect -Name 'UseDeviceAuthentication')
        $accepted | Should -BeTrue
    }

    It 'Connect-Entra declares UseDeviceCode in its definition/help text (not .Parameters)' {
        if ($script:entraCatalog.Count -eq 0) {
            Set-ItResult -Skipped -Because 'Microsoft.Entra* submodules are not installed.'
            return
        }
        $connect = $script:entraCatalog['Connect-Entra']
        if (-not $connect) {
            Set-ItResult -Skipped -Because 'Connect-Entra is not available (Microsoft.Entra.Authentication not installed).'
            return
        }
        $definition = [string]$connect.Definition
        $definition | Should -Match '\$UseDeviceCode\b'
        $parameterHelp = Get-Help Connect-Entra -Parameter UseDeviceCode -ErrorAction SilentlyContinue
        $parameterHelp | Should -Not -BeNullOrEmpty
    }
}

Describe 'Real SDK contract: verified parameter surfaces' {
    It 'Get-MgUser has Search + ConsistencyLevel and no SearchString; Get-EntraUser has SearchString' {
        if ($script:graphCatalog.Count -eq 0 -or $script:entraCatalog.Count -eq 0) {
            Set-ItResult -Skipped -Because 'Microsoft.Graph* / Microsoft.Entra* submodules are not installed.'
            return
        }
        $getMgUser = $script:graphCatalog['Get-MgUser']
        $getEntraUser = $script:entraCatalog['Get-EntraUser']
        if (-not $getMgUser) {
            Set-ItResult -Skipped -Because 'Get-MgUser is not available (Microsoft.Graph.Users not installed).'
            return
        }
        if (-not $getEntraUser) {
            Set-ItResult -Skipped -Because 'Get-EntraUser is not available (Microsoft.Entra.Users not installed).'
            return
        }
        (Test-CommandParameter -Command $getMgUser -Name 'Search') | Should -BeTrue
        (Test-CommandParameter -Command $getMgUser -Name 'ConsistencyLevel') | Should -BeTrue
        (Test-CommandParameter -Command $getMgUser -Name 'SearchString') | Should -BeFalse
        (Test-CommandParameter -Command $getEntraUser -Name 'SearchString') | Should -BeTrue
    }

    It 'Remove-MgGroupMemberDirectoryObjectByRef has GroupId + DirectoryObjectId; Remove-EntraGroupMember has GroupId + MemberId' {
        if ($script:graphCatalog.Count -eq 0 -or $script:entraCatalog.Count -eq 0) {
            Set-ItResult -Skipped -Because 'Microsoft.Graph* / Microsoft.Entra* submodules are not installed.'
            return
        }
        $removeMg = $script:graphCatalog['Remove-MgGroupMemberDirectoryObjectByRef']
        $removeEntra = $script:entraCatalog['Remove-EntraGroupMember']
        if (-not $removeMg) {
            Set-ItResult -Skipped -Because 'Remove-MgGroupMemberDirectoryObjectByRef is not available (Microsoft.Graph.Groups not installed).'
            return
        }
        if (-not $removeEntra) {
            Set-ItResult -Skipped -Because 'Remove-EntraGroupMember is not available (Microsoft.Entra.Groups not installed).'
            return
        }
        (Test-CommandParameter -Command $removeMg -Name 'GroupId') | Should -BeTrue
        (Test-CommandParameter -Command $removeMg -Name 'DirectoryObjectId') | Should -BeTrue
        (Test-CommandParameter -Command $removeEntra -Name 'GroupId') | Should -BeTrue
        (Test-CommandParameter -Command $removeEntra -Name 'MemberId') | Should -BeTrue
    }
}
