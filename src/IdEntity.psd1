@{
    RootModule                   = 'IdEntity.psm1'
    ModuleVersion                = '0.1.0'
    GUID                         = '84062c19-310d-4d2a-a089-ece680ece005'
    Author                       = 'Patrick Singletary'
    CompanyName                  = 'Patrick Singletary'
    Copyright                    = '(c) 2026 Patrick Singletary. MIT licensed - see LICENSE.'
    Description                  = 'Cross-platform (macOS, Linux, Windows) PowerShell 7 management of on-premises Active Directory over LDAP and Microsoft Entra ID via Microsoft Graph. No RSAT, no ADSI, no Windows-only APIs.'
    PowerShellVersion            = '7.4'
    # PowerShellHostName        = ''
    # PowerShellHostVersion     = ''
    DscResourcesToExport         = @()
    CmdletsToExport             = @()
    VariablesToExport           = @()
    AliasesToExport             = @()
    # '*' during development lets the module's own Export-ModuleMember call
    # (Public/*.ps1 basenames only) define the exported surface; build.ps1
    # rewrites this to the explicit function list in the shipped manifest.
    FunctionsToExport           = @('*')
    FormatsToProcess            = @('IdEntity.Formats.ps1xml')
    TypesToProcess              = @()
    RequiredAssemblies          = @()
    # Microsoft.Graph / Microsoft.Entra are OPTIONAL and intentionally NOT
    # listed in RequiredModules: the AD (LDAP) half must work without them
    # installed. The Entra cmdlets detect their absence and prompt to install
    # on demand. (ExternalModuleDependencies is only valid inside
    # RequiredModules entries, so it is not used here.)
    RequiredModules             = @()
    CompatiblePSEditions        = @('Core')
    PrivateData                 = @{
        PSData = @{
            Tags         = @('ActiveDirectory', 'Entra', 'EntraID', 'Graph', 'LDAP', 'CrossPlatform', 'macOS', 'Linux', 'Windows', 'PS7')
            LicenseUri   = 'https://github.com/patricksingletary/identity/blob/main/LICENSE'
            ProjectUri   = 'https://github.com/patricksingletary/identity'
            ReleaseNotes = 'See CHANGELOG.md. Initial scaffold: converters, filter parser, error model.'
        }
    }
}
