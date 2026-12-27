# PSScriptAnalyzerSettings.proposed.psd1
#
# PROPOSED settings for IdEntity (do not copy into the repo without the parent gate).
# Every rule name below is enumerated from PSScriptAnalyzer docs/Rules/README.md
# (commit 0151b9dafd1a7ba4279e0deeb03f04661223e629, MIT) — see research/02-source-style/analyzer-rules.md §2.
# Profile keys used here are enumerated on:
#   https://learn.microsoft.com/en-us/powershell/module/psscriptanalyzer/invoke-scriptanalyzer  (Notes: CustomRulePath, ExcludeRules, IncludeDefaultRules, IncludeRules, RecurseCustomRulePath, Rules, Severity)
#   https://learn.microsoft.com/en-us/powershell/utility-modules/psscriptanalyzer/using-scriptanalyzer (Settings support, example with Severity + ExcludeRules)
# Per-rule "Enable" is documented on:
#   https://raw.githubusercontent.com/PowerShell/PSScriptAnalyzer/0151b9dafd1a7ba4279e0deeb03f04661223e629/docs/Rules/README.md
@{
    # Gate at every diagnostic level, including parser errors, so a
    # `-Severity Information` style filter cannot hide Error/Warning findings.
    # Valid values cited from Invoke-ScriptAnalyzer -Severity: Error, Warning, Information, ParseError.
    Severity = @('Error', 'Warning', 'Information', 'ParseError')

    # Per-rule configuration. Only rules whose docs/Rules row says Configurable = Yes are listed.
    Rules = @{
        # https://learn.microsoft.com/en-us/powershell/utility-modules/psscriptanalyzer/rules/providecommenthelp
        # docs/Rules row: Information | Enabled | Yes  -- enable explicitly so the help standard is gated.
        PSProvideCommentHelp = @{ Enable = $true }

        # https://learn.microsoft.com/en-us/powershell/utility-modules/psscriptanalyzer/rules/avoidusingpositionalparameters
        # docs/Rules row: Information | Enabled | Yes  -- PoshCode style requires full parameter names.
        PSAvoidUsingPositionalParameters = @{ Enable = $true }

        # https://learn.microsoft.com/en-us/powershell/utility-modules/psscriptanalyzer/rules/usesingularnouns
        # docs/Rules row: Warning | Enabled | Yes  -- Get-Verb noun guidance used by the PoshCode guide.
        PSUseSingularNouns = @{ Enable = $true }
    }
}
