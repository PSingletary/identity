# publishing-checklist.md — ordered, cited path from local module to PowerShell Gallery

Leg: SA-4-Publishing-Gate (2026-12-27 UTC). Every step cites a page fetched and logged that day
(rows in `corpus.json`). Parameter names in the commands are enumerated from the live
`Publish-PSResource` / `Install-PSResource` Syntax blocks (V11), not recalled. Manifest values come
from reading `src/IdEntity.psd1` (see `manifest-keys.md`).

## 0. Tooling facts that shape the checklist

- PowerShellGallery.com is "The central repository for sharing and acquiring PowerShell code
  including PowerShell modules, scripts, and DSC resources." and its packages "are community
  content and should be regarded as inherently untrusted."
- The current publishing family is **Microsoft.PowerShell.PSResourceGet**:
  "The Microsoft.PowerShell.PSResourceGet module replaces the PowerShellGet and PackageManagement
  modules." PowerShell 7.4 ships PSResourceGet — the same page lists
  "Microsoft.PowerShell.PSResourceGet 1.2.0 - a standalone module that doesn't depend on the
  PowerShellGet or PackageManagement modules"; "For best results, use the latest version of the
  Microsoft.PowerShell.PSResourceGet module."
- PSResourceGet cmdlet equivalents enumerated on `about_PSResourceGet`: `Publish-PSResource` ←
  `Publish-Module`/`Publish-Script`; `Install-PSResource` ← `Install-Module`/`Install-Script`;
  `Test-PSScriptFileInfo` ← `Test-ScriptFileInfo`; `Update-PSModuleManifest` ←
  `Update-ModuleManifest`. The old `Publish-Module` / `Test-ScriptFileInfo` pages still exist for
  PowerShellGet v2; the plan's guess "Install-PS-Resource" is not a cmdlet — the live name is
  `Install-PSResource`.
- "By default, the PSGallery repository is registered with a priority of 50 and is marked as
  untrusted." Trust it with `Set-PSResourceRepository -Name PSGallery -Trusted -PassThru` (verbatim
  command from about_PSResourceGet; `-Name`, `-Trusted`, `-PassThru` are enumerated on the live
  Set-PSResourceRepository page) or rely on `-Repository PSGallery` / `-TrustRepository`.

## 1. Create the Gallery account (one-time)

1. "You must create a PowerShell Gallery account before publishing anything to the PowerShell
   Gallery." Accounts "must be linked to an email-enabled login account" (Entra/work-or-school
   account or a Microsoft ID, per the page). Sign in at https://powershellgallery.com and register
   a username; "The account name can't be changed once it's created."
   Citation: creating-an-account (last updated 2023-08-16).

## 2. Get and protect the API key (NuGetApiKey)

2. After sign-in, "Clicking on your username will take you to the My Account page, where you will
   find the API Key." The FAQ adds: "publishing packages requires a NuGetApiKey, which is provided
   upon registration"; "Afterwards, your NuGetApiKey is available on your profile page."
3. "The API Key must be treated as securely as your login and password. With this key you, or
   anyone else, can update any item you own in the PowerShell Gallery. We recommend updating the
   key regularly, which can be done using Reset Key on your My Account page."
   Citations: publishing-a-package (2023-04-17), faqs (2026-06-12).

## 3. Settle the manifest metadata before anything else

4. Minimum set to publish a module: "All modules published to the Gallery must have module
   manifests." and "To publish a module, PowerShellGet needs to know a few things about it - the
   version, description, author, and how it is licensed." (FAQ). The required primary keys per
   publishing-a-package: "Version - this is a required primary key, format should follow SemVer
   guidelines.", "Author - this is a required primary key", "Description - this is a required
   primary key"; plus a license URI (Module Manifest `PrivateData.PSData.LicenseUri`).
   Strongly recommended: "ProjectURI - this is a strongly recommended URI field in PSData that
   provides a link to a GitHub repo or similar location where you do development on the item",
   and "it is a strong recommendation to tag your package based on its compatibility with
   PSEditions and platforms."
   Citations: faqs, publishing-a-package, publishing-guidelines.
5. Review every key and IdEntity's current value in `manifest-keys.md`. IdEntity currently lacks
   `IconUri`, `Prerelease` (fine for a first stable release), `RequireLicenseAcceptance`, and
   `HelpInfoURI`; `Author`, `Description`, `LicenseUri`, `ProjectUri`, `Tags`, `ReleaseNotes`,
   `PowerShellVersion`, `CompatiblePSEditions`, and the explicit 46-item `FunctionsToExport` are
   present.
6. Confirm the package name is free: "It is not possible to squat package names." If a package
   name is taken the Gallery returns "Failed to process request." 'The specified API key is
   invalid or does not have permission to access the specified package.' and notes that cross-check
   is `https://www.powershellgallery.com/packages/<packageName>`. A 404 probe of
   https://www.powershellgallery.com/packages/IdEntity on 2026-12-27 found no package (logged as
   404 in the fetch log and `dead_links.md`).
   Citation: faqs.

## 4. Pre-validate locally (required by the Gallery)

7. Validate the manifest: "It must be run for every module prior to publishing it to the PowerShell
   Gallery." Command (Test-ModuleManifest, part of PowerShell):
   `Test-ModuleManifest -Path ./output/IdEntity/IdEntity.psd1` — run against the built output
   shipped by `build.ps1 -SkipAnalyzer` (CI smoke step already imports `./output/IdEntity/IdEntity.psd1`).
   Citation: publishing-a-package ("For modules, Test-ModuleManifest which is part of PowerShell").
8. Run PSScriptAnalyzer: "All errors must be addressed before you publish to the PowerShell
   Gallery." and "The best practice is to run `Invoke-ScriptAnalyzer` with `-Recurse` and
   `-Severity` Warning." The Gallery runs the analyzer at publish time: "PowerShell Script
   Analyzer is run every time an item is published or updated in the PowerShell Gallery."
   IdEntity's CI currently
   runs `-Severity Information` (Information only) — see `analyzer-rules.md` §5; fix before
   publishing.
   Citations: publishing-a-package, publishing-guidelines.
9. Import smoke + help render (project gate, mirroring CI): `Import-Module ./output/IdEntity/IdEntity.psd1 -Force`
   and `Get-Help <exe> -Full`; not a Gallery-mandated tool, keep the existing `build.ps1`/CI checks
   (observable in `.github/workflows/ci.yml`).
10. Scripts only (not applicable to IdEntity, module-only): `Test-ScriptFileInfo -Path <script>`
    ("Validates a comment block for a script."); PSResourceGet equivalent `Test-PSScriptFileInfo`.
    Citations: test-scriptfileinfo, about_PSResourceGet mapping table.

## 5. Dry-run publishing before touching the Gallery

11. "To avoid errors, it is strongly recommended that you try the commands using -WhatIf -Verbose,
    before publishing." `Publish-PSResource` supports `-WhatIf` (listed in both parameter sets).
12. Test against a local repository first: "The PowerShell Gallery isn't designed to be a target for
    testing the publishing process." Use `Register-PSResourceRepository` (PSResourceGet) to register
    a local repository and publish there; "any package you publish to the PowerShell Gallery can't
    be deleted without help from the operations team".
    Citations: publishing-a-package, publishing-guidelines, about_PSResourceGet.

## 6. Dependency rule (never publish an unpublished dependency)

13. `Publish-PSResource` checks dependencies by default: `-SkipDependenciesCheck` "Bypasses the
    default check that all dependencies are present in the target repository." Do NOT pass it:
    every module named in `RequiredModules` must already exist in the Gallery before this publish.
    "It's important to specify modules that your module is dependent on in the Module Manifest."
    IdEntity deliberately sets `RequiredModules = @()` (Microsoft.Graph / Microsoft.Entra are
    optional and loaded on demand), so nothing blocks the first publish; document the minimum
    Microsoft.Graph version in the README/ReleaseNotes instead of pinning it in the manifest
    (regression risk: `RequiredModules` would force Graph install for AD-only users).

## 7. Version the release (SemVer)

14. SemVer: "The version should be structured as three numeric blocks separated by periods";
    major/minor/patch meanings are listed on the guidelines page. Note the Gallery-specific caveat
    on the same page: "When listing versions, PowerShell will sort the versions as strings, so
    `1.01.0` will be treated as greater than `1.001.0`." Never zero-pad version segments.
    IdEntity is at `0.1.0`; "Versions starting with `0` indicate that the package isn't yet
    production ready".
15. Prerelease (if used): set a 3-part `ModuleVersion` and `Prerelease` string in
    `PrivateData.PSData` — "Adding a Prerelease string to the PSData section of the module manifest
    identifies the module as a prerelease version." Rules: "Only SemVer v1.0.0 prerelease strings
    are supported at this time."; the string "must not contain either period or +", which are
    allowed in SemVer 2.0; allowed characters are ASCII alphanumerics (`[0-9A-Za-z-]`); sort order
    follows the string. The version being published must be greater than any published version.
    CONFLICT to be aware of: publishing-guidelines (2024-06-25) still says "It doesn't support
    prerelease strings in version numbers." while module-prerelease-support (2023-04-17) documents
    support since PowerShellGet 1.6.0 — both recorded in corpus (conflict=true).
    Citation: module-prerelease-support, publishing-guidelines.
16. Bump `ModuleVersion` and update `ReleaseNotes` (and `CHANGELOG.md`); publish.yml already
    enforces that the git tag (`v*`) equals `ModuleVersion`.

## 8. Publish (PSResourceGet)

17. Build the shipped output first: `./build.ps1 -SkipAnalyzer` (composes `output/IdEntity/` and
    rewrites `FunctionsToExport`; observable in `build.ps1`/`ci.yml`).
18. Dry run:
    `Publish-PSResource -Path ./output/IdEntity -Repository PSGallery -ApiKey $env:PSGALLERY_API_KEY -WhatIf`
19. Publish for real:
    `Publish-PSResource -Path ./output/IdEntity -Repository PSGallery -ApiKey $env:PSGALLERY_API_KEY`
20. Verified parameter names (from the `Publish-PSResource` Syntax blocks, `PathParameterSet` and
    `NupkgPathParameterSet`): `-Path` (mandatory in PathParameterSet), `-ApiKey`, `-Repository`,
    `-DestinationPath`, `-Credential`, `-SkipDependenciesCheck`, `-SkipModuleManifestValidate`,
    `-Proxy`, `-ProxyCredential`, `-ModulePrefix`, `-WhatIf`, `-Confirm`; the `.nupkg` parameter set
    uses `-NupkgPath` instead of `-Path`. Example 2 on the same page:
    `Publish-PSResource -Path c:\TestModule -Repository PSGallery -APIKey '1234567'` ("The API key
    is a secret that's generated by the PowerShell Gallery for a user account.").
    `-Path` "packages all files in the folder into a `.nupkg` file before publishing to the
    repository." Leave `-SkipModuleManifestValidate` off, because it "Skips validating the module
    manifest before publishing."
    Citation: publish-psresource (Microsoft.PowerShell.PSResourceGet).

## 9. After publishing

21. Watch the publishing account's email: the Gallery "will be scanned for viruses, and will be
    analyzed using the PowerShell Script Analyzer. Any issues that arise at that time will be sent
    back to the publisher for resolution."; "Ensure you monitor the email address associated with
    the account used to publish."
22. Consumers install with `Install-PSResource -Name IdEntity -Repository PSGallery` (verified:
    `-Name`, `-Version`, `-Prerelease`, `-Repository`, `-Credential`, `-Scope`, `-TrustRepository`,
    `-Reinstall`, `-Quiet`, `-AcceptLicense`, `-NoClobber`, `-SkipDependencyCheck`, `-AuthenticodeCheck`,
    `-PassThru` on install-psresource). Prerelease consumers add `-Prerelease` ("When specified,
    includes prerelease versions in search results returned."); PowerShellGet v2 users needed
    `-AllowPrerelease` on Find/Install/Update/Save-Module.
23. Fixing a bad release: you cannot delete it — "The PowerShell Gallery does not support users
    permanently deleting their packages." "Instead of removing a package you can unlist it."
    ("Uncheck the 'Listed' checkbox, and select 'Save'."); "The only way to download an unlisted
    package is to specify the exact name and version of the package." To remove entirely, contact
    Gallery administrators via the package page.
24. CI note (observable, `.github/workflows/publish.yml`): the current workflow triggers on tags
    `v*`, checks `ModuleVersion` matches the tag, runs tests + analyzer + build, then calls
    `Publish-Module -Path ./output/IdEntity -NuGetApiKey $env:PSGALLERY_API_KEY -Confirm:$false`
    with secret `PSGALLERY_API_KEY`. That is the PowerShellGet v2 cmdlet; to follow the current
    docs, switch the step to `Publish-PSResource -Path ./output/IdEntity -Repository PSGallery
    -ApiKey $env:PSGALLERY_API_KEY` (and pin/install `Microsoft.PowerShell.PSResourceGet` on the
    runner). `-NuGetApiKey` is not a valid `Publish-PSResource` parameter.
