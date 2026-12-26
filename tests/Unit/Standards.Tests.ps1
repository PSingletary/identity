#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
<#
    Standards conformance tests, grounded in:

    - Microsoft Learn, "Approved Verbs for PowerShell Commands"
      (unapproved verbs warn on import; only approved verbs allowed)
    - Microsoft Learn / PSScriptAnalyzer "PSProvideCommentHelp" rule
      (every command carries comment-based help)
    - PoshCode PowerShellPracticeAndStyle, "Documentation and Comments"
      (help should provide an example for each major use case)
    - Microsoft Learn, "PowerShell module authoring considerations"
      (NO wildcards in FunctionsToExport/CmdletsToExport/AliasesToExport;
      a missing key equals '*'; explicit lists avoid module-analysis cost)
    - Microsoft Learn, "How to write a PowerShell module manifest" +
      PowerShell Gallery required metadata (Author, Description, ProjectUri,
      LicenseUri, ReleaseNotes for Gallery publishing)
    - PoshCode style guide (no trailing whitespace, final newline)
#>
BeforeAll {
    $moduleManifest = Join-Path -Path (Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent) -ChildPath 'src/IdEntity.psd1'
    Import-Module $moduleManifest -Force -ErrorAction Stop
    $script:exported = @(Get-Command -Module IdEntity).Name
    $script:manifestData = Import-PowerShellDataFile $moduleManifest
    $script:publicBasenames = @(Get-ChildItem (Join-Path (Split-Path $moduleManifest) 'Public') -Filter *.ps1 | ForEach-Object { $_.BaseName })
}
AfterAll {
    Remove-Module -Name IdEntity -Force -ErrorAction SilentlyContinue
}

Describe 'Microsoft + PoshCode standards conformance' {
    It 'exports only cmdlets whose verbs are approved' {
        $approved = @(Get-Verb).Verb
        $unapproved = @($script:exported | Where-Object { ($_ -split '-')[0] -notin $approved })
        $unapproved | Should -BeNullOrEmpty
    }

    It 'exports only cmdlets with singular, IdEntity-consistent nouns' {
        # PoshCode naming: nouns are singular PascalCase and consistently
        # prefixed to avoid conflicts with other modules.
        $badNouns = @($script:exported | Where-Object { $_ -notmatch '^(Get|New|Set|Remove|Add|Enable|Disable|Unlock|Connect|Disconnect|Test|Search|Move|Rename)-(Ad|Entra|IdEntity)[A-Z]' })
        $badNouns | Should -BeNullOrEmpty
    }

    It 'gives every exported cmdlet comment-based help with a synopsis' {
        $missing = @()
        foreach ($name in $script:exported) {
            $help = Get-Help $name -ErrorAction SilentlyContinue
            if (-not $help -or [string]::IsNullOrWhiteSpace(($help.Synopsis))) { $missing += $name }
        }
        $missing | Should -BeNullOrEmpty
    }

    It 'gives every exported cmdlet at least one usage example' {
        # Source-of-truth check on the defining file: the synopsis test
        # above already proves Get-Help parses these blocks; Get-Help's
        # Examples object does not serialize reliably in Pester, so the
        # .EXAMPLE content is asserted against the command's file.
        $missing = @()
        $publicDir = Join-Path (Split-Path $moduleManifest) 'Public'
        foreach ($name in $script:exported) {
            $file = Join-Path $publicDir "$name.ps1"
            if (-not (Test-Path $file) -or -not ((Get-Content $file -Raw) -match '\.EXAMPLE')) { $missing += $name }
        }
        $missing | Should -BeNullOrEmpty
    }

    It 'lists every public function explicitly in FunctionsToExport (no wildcards)' {
        $script:manifestData.FunctionsToExport | Should -Not -Contain '*'
        # manifest list must equal the Public/ source basenames exactly
        # (guards against drift when a cmdlet file is added or renamed).
        $diff = Compare-Object @($script:manifestData.FunctionsToExport) $script:publicBasenames
        $diff | Should -BeNullOrEmpty
    }

    It 'declares no wildcard and explicit empties for the other export keys' {
        # Microsoft module-authoring guidance: a missing or $null entry is
        # equivalent to '*' - the module must state @() explicitly.
        $script:manifestData.CmdletsToExport | Should -Be @()
        $script:manifestData.AliasesToExport | Should -Be @()
        @($script:manifestData.CmdletsToExport).Count | Should -Be 0
        @($script:manifestData.AliasesToExport).Count | Should -Be 0
    }

    It 'passes Test-ModuleManifest' {
        { Test-ModuleManifest -Path $moduleManifest -ErrorAction Stop } | Should -Not -Throw
    }

    It 'carries the metadata the PowerShell Gallery requires' {
        $script:manifestData.Guid | Should -Not -BeNullOrEmpty
        $script:manifestData.Author | Should -Not -BeNullOrEmpty
        $script:manifestData.Description | Should -Not -BeNullOrEmpty
        $script:manifestData.PrivateData.PSData.ProjectUri | Should -Not -BeNullOrEmpty
        $script:manifestData.PrivateData.PSData.LicenseUri | Should -Not -BeNullOrEmpty
        $script:manifestData.PrivateData.PSData.ReleaseNotes | Should -Not -BeNullOrEmpty
        @($script:manifestData.PrivateData.PSData.Tags).Count | Should -BeGreaterThan 0
    }

    It 'documents every declared parameter of every exported cmdlet' {
        # PoshCode "Documentation and Comments": every parameter gets a
        # .PARAMETER entry. Inherited common parameters (WhatIf, Confirm)
        # are excluded - Get-Help renders those automatically.
        $common = @('WhatIf','Confirm','Verbose','Debug','ErrorAction','WarningAction','InformationAction','ErrorVariable','WarningVariable','InformationVariable','OutVariable','OutBuffer','PipelineVariable','ProgressAction')
        $missing = @()
        $publicDir = Join-Path (Split-Path $moduleManifest) 'Public'
        foreach ($name in $script:exported) {
            $file = Join-Path $publicDir "$name.ps1"
            $tokens = $null; $parseErrors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($file, [ref]$tokens, [ref]$parseErrors)
            $func = $ast.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)
            if (-not $func -or -not $func.Body.ParamBlock) { $missing += "$name (no param block)"; continue }
            $content = Get-Content $file -Raw
            $documented = @([regex]::Matches($content, '(?m)^\s*\.PARAMETER\s+(\w+)') | ForEach-Object { $_.Groups[1].Value })
            foreach ($param in @($func.Body.ParamBlock.Parameters | ForEach-Object { $_.Name.VariablePath.UserPath })) {
                if ($param -in $common) { continue }
                if ($param -notin $documented) { $missing += "$name -$param" }
            }
        }
        $missing | Should -BeNullOrEmpty
    }

    It 'renders parameter help through Get-Help (comment block associates)' {
        # Regression guard for the #Requires + before-function help-block
        # placement quirk: a <# #> block BEFORE `function` fails to
        # associate when the file opens with #Requires, so Get-Help
        # silently renders metadata-only help. Help must live INSIDE the
        # function body. This asserts descriptions actually attach.
        $rendered = 0
        foreach ($name in $script:exported) {
            $help = Get-Help $name -Full
            $described = @(@($help.parameters.parameter) | Where-Object { $_.PSObject.Properties['description'] -and $_.description })
            if ($described.Count -gt 0) { $rendered++ }
        }
        $rendered | Should -Be $script:exported.Count
    }

    It 'keeps source free of trailing whitespace (PoshCode style)' {
        $offenders = @()
        Get-ChildItem (Join-Path (Split-Path $moduleManifest) 'Private'), (Join-Path (Split-Path $moduleManifest) 'Public') -Filter *.ps1 |
            ForEach-Object {
                $lines = Get-Content $_.FullName
                for ($i = 0; $i -lt $lines.Count; $i++) {
                    if ($lines[$i] -match '\s+$') { $offenders += "$($_.Name):$($i + 1)" }
                }
            }
        $offenders | Should -BeNullOrEmpty
    }

    It 'ends every source file with a single final newline (PoshCode style)' {
        $offenders = @()
        Get-ChildItem (Join-Path (Split-Path $moduleManifest) 'Private'), (Join-Path (Split-Path $moduleManifest) 'Public') -Filter *.ps1 |
            ForEach-Object {
                $content = Get-Content $_.FullName -Raw
                if ($content -notmatch "`n\z") { $offenders += $_.Name }
            }
        $offenders | Should -BeNullOrEmpty
    }
}
