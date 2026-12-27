# manifest-keys.md — manifest key | required? | recommended? | IdEntity value | citation

Leg: SA-4-Publishing-Gate (2026-12-27 UTC). IdEntity values were read from `src/IdEntity.psd1`
(not guessed). "Required" verdicts come from the live Gallery pages and `about_Module_Manifests`;
"recommended" from publishing-a-package / publishing-guidelines / package-manifest-affecting-ui.

Requiredness key: **R** = required by the Gallery to publish; **R(G)** = required only for Gallery
publishing per the `about_Module_Manifests` matrix ("Required | PowerShell Gallery"); **Rec** =
strongly recommended; **Opt** = optional.

| Key | Required? | Recommended? | IdEntity value (src/IdEntity.psd1) | Citation (quote) |
|---|---|---|---|---|
| `ModuleVersion` | **R** | – | `'0.1.0'` (3-part; 0.x = not production ready) | publishing-a-package: "Version - this is a required primary key, format should follow SemVer guidelines."; about_Module_Manifests: "This setting specifies the version of the module." |
| `Author` | **R(G)** | – | `'Patrick Singletary'` | publishing-a-package: "Author - this is a required primary key, and contains the name to be associated with the item."; FAQ: "To publish a module, PowerShellGet needs to know a few things about it - the version, description, author, and how it is licensed." |
| `Description` | **R(G)** | – | long cross-platform AD/Entra description (present) | publishing-a-package: "Description - this is a required primary key, used to briefly explain what this item does and any requirements for using it" |
| `GUID` | No (matrix) | Rec | `'84062c19-310d-4d2a-a089-ece680ece005'` | about_Module_Manifests: "While it's not a required setting, not specifying a **GUID** in a manifest has no benefits and may lead to name collisions for modules." |
| `RootModule` | No (matrix) | – | `'IdEntity.psm1'` | about_Module_Manifests: "This setting specifies the primary or root file of the module." |
| `PrivateData.PSData.LicenseUri` | **R** (license terms required) | Rec | `'https://github.com/PSingletary/identity/blob/main/LICENSE'` | publishing-guidelines: "All packages published to the PowerShell Gallery must specify the license terms, or be bound by the"; FAQ: "A URI to the license terms of the module, either as part of the **PrivateData** section of the manifest, or in the **LicenseUri** parameter" |
| `PrivateData.PSData.ProjectUri` | No | **Rec** | `'https://github.com/PSingletary/identity'` | publishing-a-package: "ProjectURI - this is a strongly recommended URI field in PSData that provides a link to a GitHub repo or similar location where you do development on the item" |
| `PrivateData.PSData.Tags` | No | **Rec** | `@('ActiveDirectory','Entra','EntraID','Graph','LDAP','CrossPlatform','macOS','Linux','Windows','PS7')` | publishing-a-package: "it is a strong recommendation to tag your package based on its compatibility with PSEditions and platforms."; publishing-guidelines tags: "PSEdition\_Core: Packages that are compatible with PowerShell 6 and higher", "Windows:", "Linux:", "MacOS:" (IdEntity uses PSEdition via CompatiblePSEditions, has macOS/Linux/Windows tags, lacks the literal `PSEdition_Core` tag — add it) |
| `PrivateData.PSData.ReleaseNotes` | No | Rec | `'See CHANGELOG.md. Initial scaffold: converters, filter parser, error model.'` (stale — update before first publish) | package-manifest-affecting-ui: "Release notes - This information is comes from the **ReleaseNotes** section, under `PSData\PrivateData`." |
| `PrivateData.PSData.IconUri` | No | Rec | **absent** | package-manifest-affecting-ui: "A link is provided for modules in the `PrivateData\PSData` section of the module manifest by specifying an **IconURI**. The URI should point to an 85x85 image with transparency background." |
| `PrivateData.PSData.Prerelease` | No | Opt (only for prerelease releases) | **absent** | module-prerelease-support: "Adding a Prerelease string to the PSData section of the module manifest identifies the module as a prerelease version." (requires 3-part ModuleVersion; SemVer v1.0.0 strings only) |
| `PrivateData.PSData.RequireLicenseAcceptance` | No | Opt | **absent** | package-manifest-affecting-ui: "A module can require that the user accept a license, by setting `RequireLicenseAcceptance = $true`, supplying a **LicenseURI**, and providing a `license.txt` file in the root of the module folder." |
| `PrivateData.PSData.ExternalModuleDependencies` | No | Opt | **absent** (commented in psd1: Graph/Entra are optional) | about_Module_Manifests: "The **PSData.ExternalModuleDependencies** property is an array of module names that are dependencies for this module. This property is informational only and doesn't affect module installation or loading." |
| `PowerShellVersion` | No (matrix) | Rec | `'7.4'` | package-manifest-affecting-ui: "Minimum PowerShell version - This is provided in the manifest using **PowerShellVersion**." |
| `CompatiblePSEditions` | No | Rec | `@('Core')` | package-manifest-affecting-ui: "For modules designed for PowerShell 5.1 and higher, there is a **CompatiblePSEditions** key in the manifest."; about_Module_Manifests accepted values `Desktop`, `Core` |
| `RequiredModules` | No | **Rec if any** | `@()` (deliberate: Graph/Entra loaded on demand; AD half must work without them) | publishing-guidelines: "It's important to specify modules that your module is dependent on in the Module Manifest."; package-manifest-affecting-ui: "Dependencies - This is provided in the manifest using **RequiredModules**."; publishing-a-package: Test-ModuleManifest "must be run for every module prior to publishing it" |
| `FunctionsToExport` | No (matrix) but best practice | **Rec** | explicit 46-name array (rewritten by build.ps1 for output) | package-manifest-affecting-ui: "Functions - This is provided in the module manifest using **FunctionsToExport**. It's a best practice to explicitly list the cmdlet names rather than using the wildcard `*`."; about_Module_Manifests minimal manifest keeps `FunctionsToExport = @()` |
| `CmdletsToExport` | No | Rec | `@()` (explicit empty) | package-manifest-affecting-ui: "Cmdlets - This is provided in the module manifest using **CmdletsToExport**. It's a best practice to explicitly list the cmdlet names rather than using the wildcard `*`." |
| `AliasesToExport` | No | Rec | `@()` (explicit empty) | about_Module_Manifests minimal manifest: "AliasesToExport = @()" |
| `VariablesToExport` | No | – | `@()` (explicit empty; about_Module_Manifests default is `'*'`) | about_Module_Manifests minimal manifest: "VariablesToExport = '*'" |
| `FormatsToProcess` | No | – | `@('IdEntity.Formats.ps1xml')` | about_Module_Manifests minimal manifest lists the key among the settings; file copied by build.ps1 |
| `TypesToProcess` | No | – | `@()` | about_Module_Manifests minimal manifest lists the key |
| `RequiredAssemblies` | No | – | `@()` | about_Module_Manifests minimal manifest: "RequiredAssemblies = @()" |
| `DscResourcesToExport` | No | – | `@()` | package-manifest-affecting-ui: "This value is only supported for modules in PowerShell 5.0 and higher." |
| `CompanyName` | No | – | `'Patrick Singletary'` | about_Module_Manifests: "This setting identifies the company or vendor who created the module." |
| `Copyright` | No | – | `'(c) 2026 Patrick Singletary. MIT licensed - see LICENSE.'` | package-manifest-affecting-ui: "Copyright - This is the **Copyright** field in the module manifest." |
| `HelpInfoURI` | No | Opt (only for Updatable Help) | **absent** | about_Module_Manifests: "This setting specifies the internet address of the HelpInfo XML file for the module." (Updatable Help needs XML help, not comment-based help) |
| `PrivateData.PSData.Tags` position/`PrivateData` container | – | – | `PrivateData = @{ PSData = @{ ... } }` | publishing-a-package: "PrivateData supports adding new keys, so the elements specific to the PowerShell Gallery are in PSData." |

## Gaps and notes for first publish

1. `Author`, `Description`, `ModuleVersion`, `LicenseUri` are all present → the Gallery-required
   minimum is satisfied on paper. `Test-ModuleManifest` and a real publish attempt are the
   authorities (never run here; no Gallery account/API key was used).
2. Recommended-but-missing: `IconUri` (85x85 image), literal `PSEdition_Core` tag (and keep
   macOS/Linux/Windows tags), refreshed `ReleaseNotes` (currently says "Initial scaffold").
3. `ModuleVersion = '0.1.0'`: valid 3-part SemVer, but 0.x signals pre-production — publishing
   guidelines recommend reaching `1.0.0` when production ready.
4. `PrivateData.PSData.ExternalModuleDependencies` is absent and the manifest comment explains why
   (Graph/Entra optional). That matches about_Module_Manifests ("informational only"); do not add it
   inside `RequiredModules` unless Graph becomes a hard dependency.
5. `VariablesToExport = @()` is stricter than the `New-ModuleManifest` default `'*'`; keep explicit.
6. Prerelease releases need a `Prerelease` string in PSData plus a 3-part ModuleVersion; see
   publishing-checklist.md §7.
