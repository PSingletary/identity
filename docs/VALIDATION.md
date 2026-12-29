# IdEntity — Validation & Handoff Notes

Status snapshot for any agent (or human) picking this repo up to validate,
test, or extend it. Written 2026-12-26 after the standards/optimization
passes; updated 2026-12-28 after the external-review remediation. Everything
below is checkable with the commands in §5.

## 1. What this repo is

`IdEntity` — a cross-platform (macOS/Linux/Windows) PowerShell 7.4+ module
managing on-premises AD over LDAP (`System.DirectoryServices.Protocols`
only — no RSAT/ADSI) and Entra ID via Microsoft Graph / Microsoft.Entra.
46 exported cmdlets (32 AD + 14 Entra), 47 private helpers, MIT, version
0.1.0 (unreleased; PSGallery publish deliberately deferred).

- GitHub (origin): https://github.com/PSingletary/identity
- Tangled mirror (remote `tangled`): tangled.org/psingletary.com/identity-mirror
- Owner: Patrick Singletary (GitHub: PSingletary)
- Built from spec: `../BUILD-PROMPT.md` (one level above the repo)

## 2. Research sources the standards work is grounded in

These were researched, then enforced in code and tests. A future agent
re-validating should treat these as the normative references:

1. **Microsoft Learn — "Approved Verbs for PowerShell Commands"**: only
   approved verbs; unapproved verbs warn on import. All 46 cmdlets use
   approved verbs (Get/New/Set/Remove/Add/Enable/Disable/Unlock/Connect/
   Disconnect/Test/Search/Move/Rename; Repair/ConvertTo/ConvertFrom/
   Invoke/Resolve/Register/Unregister on private helpers).
2. **Microsoft Learn — PSScriptAnalyzer `PSProvideCommentHelp` rule +
   comment-based help authoring**: every function carries comment-based
   help. Enforced by analyzer (0 findings at Information severity).
3. **PoshCode PowerShellPracticeAndStyle (GitHub) — "Documentation and
   Comments"**: every parameter documented; an example per major use case;
   4-space indent, K&R braces, no trailing whitespace, final newline.
4. **Microsoft Learn — "PowerShell module authoring considerations"**
   (performance): NO wildcards in `FunctionsToExport`/`CmdletsToExport`/
   `AliasesToExport` — a missing key equals `'*'` and forces expensive
   module analysis on every import. Applied to BOTH the dev manifest
   (`src/IdEntity.psd1`) and the built manifest; a drift-guard test pins
   the manifest list to the `src/Public/` basenames.
5. **Microsoft Learn — "PowerShell scripting performance
   considerations"**: OrderedDictionary + one `[pscustomobject]`
   conversion instead of per-property `Add-Member` on hot paths;
   `List[T]` over `+=` array building in loops; hashtable lookups over
   repeated filtering.
6. **Microsoft Learn — module manifest + PowerShell Gallery required
   metadata** (Author, Description, ProjectUri, LicenseUri, ReleaseNotes,
   Tags, GUID).

## 3. Work performed (recent history, oldest first)

### 3.1 Red-team remediation — commit `b8840db`
Five security findings fixed, two informational findings rejected with
evidence:

- SEC-01 tag-name script injection in publish workflow → `env:`
  indirection (no `${{ }}` interpolation inside `run:` scripts)
- SEC-02 mutable action tags → `actions/checkout` SHA-pinned
  (`3d3c42e5aac5ba805825da76410c181273ba90b1` # v7.0.1)
- SEC-03 unpinned CI module installs → `-RequiredVersion` pins
  (Pester 5.9.2, PSScriptAnalyzer 1.25.0)
- SEC-04 credential retention in session records → **Option B
  (hide-and-document)**: `New-IdEntityAdSessionView` returns pipeline
  objects WITHOUT the `Credential` property; internal pool keeps the
  credential for transparent reconnect; views resolve back to pool
  records by Key; documented in `docs/AUTH-MATRIX.md`
- SEC-05 silent parameter drops in the Entra seam → `Write-Warning`

The full annotated findings ledger lives at
`red-team-output/final-report.md` — **gitignored and intentionally
untracked** (it is a curated vulnerability menu). Read it locally before
publishing anything; do not commit it.

### 3.2 Standards + optimization pass — commit `93ee208`
- Explicit `FunctionsToExport` (46 names) in the dev manifest, replacing
  `@('*')`; `CmdletsToExport`/`AliasesToExport` explicit `@()`.
- 10 cmdlets gained their missing `.EXAMPLE` (Enable/Disable/
  Unlock-AdAccount, the five Remove-*, Set-AdGroup, Set-AdObject) — all
  46 exported cmdlets now documented with synopsis + example.
- Hot-path refactor: `ConvertFrom-AdSearchResultEntry` (per-attribute
  decode path for every search result) from 8 `Add-Member` calls to one
  OrderedDictionary build; `List[string]` for objectClass accumulation.
  Same pattern for `New-IdEntityAdSessionView`.
- Fixed latent `build.ps1` bug: its manifest rewrite regex only
  consumed single-line values (`.*$`); multi-line `FunctionsToExport`
  broke the built manifest. Now consumes the whole `@(...)`.
- Added `.editorconfig` (PoshCode layout) and `.gitattributes` (LF
  normalization — the 3-OS CI matrix must see identical files).
- New `tests/Unit/Standards.Tests.ps1` — see §5 gates.

### 3.3 Full parameter documentation pass — commit `65ad213`
- All **236 declared parameters** across the 46 cmdlets carry
  `.PARAMETER` entries (RSAT semantics for AD, Graph semantics for
  Entra; security-sensitive params spelled out: `-AllowUnencrypted`
  warns cleartext, password params document the UTF-16LE/KB269190 +
  encrypted-channel-only rule).
- **Discovered and fixed a real Get-Help bug**: a file opening with
  `#Requires` breaks comment-based-help association when the `<# #>`
  block sits BEFORE the `function` keyword — Get-Help silently renders
  metadata-only help (empty synopsis/descriptions). Verified with a
  minimal matrix probe. Fix: all 88 files (46 public + 42 private) moved
  their help blocks INSIDE the function body (also PoshCode's preferred
  placement). Help placement is now guarded by a regression test.
- Two new standards tests: every declared parameter documented, and
  Get-Help actually attaches descriptions.

### 3.4 CI matrix incident — commits `77c778f`, `628fad9`
On 2026-12-26 GitHub's macOS fleet failed to provision CI runners for
hours (both arm `macos-latest` and Intel `macos-13` pools; arm jobs were
auto-cancelled at 15-min queue timeout with zero steps run, Intel jobs
queued 3+ hours). Matrix was switched to `macos-13`, then reverted to
`macos-latest` at the owner's request; the macOS code path is proven
green locally. Ubuntu and Windows CI are green on every commit.

### 3.5 External review remediation — 2026-12-28 (working tree on top of `9ffe92a`; commit subject `fix: address external review findings...`)

An external review of the Entra/AD internals produced twelve findings; all
are fixed in the working tree with new regression suites. No public cmdlet
was renamed or removed; the user-visible changes are stricter validation and
loud failures instead of silent fallbacks. Full contract:
`agent/REVIEW-FIX-CONTRACT.md`.

- **AD-1 — no first-match identity selection.** `Get-IdEntityAdObjectDn`
  (shared by every lookup-then-act cmdlet) and `Get-AdGroupMember` require
  exactly one match; two or more throw `IdEntityAmbiguousIdentity` listing
  the candidate DNs (up to five, then "(and N more)"). No object is returned
  and no delete/modify runs.
- **AD-2 — a DN no longer skips the type check.** New private helpers
  `Get-IdEntityObjectClassFilter` (objectCategory-aware fragments:
  `user` → `(&(objectCategory=person)(objectClass=user))`, group/computer/OU
  → `(objectCategory=...)`) and `Test-IdEntityObjectClass`. A DN identity
  whose object is another class now throws `IdEntityObjectTypeMismatch`
  (a computer DN is not a user). Destructive cmdlets all pass the right
  class filter; `Remove-AdObject` stays class-agnostic.
- **AD-3 — real certificate callback.** `New-IdEntityCertificateValidator`
  returns a genuine `VerifyServerCertificateCallback` `(LdapConnection,
  X509Certificate) → bool`: chain to the given CA (PEM chain or DER,
  `CustomRootTrust`), hostname check against SAN DNS/IP (wildcard = one
  left-most label) with Subject CN fallback when no SAN exists,
  fail-closed; a missing/unreadable/empty CA file throws
  `IdEntityCaCertificateNotFound`. Unix still cannot install the callback
  (system trust store only).
- **EN-1 — device code and auth-flow parameters are never dropped.**
  `Connect-IdEntityEntra` splats `UseDeviceCode`, binds by parameter name or
  alias, resolves the connect cmdlet by submodule prefix, and throws
  `IdEntityEntraParameterUnsupported` when an auth-flow parameter
  (`UseDeviceCode`, `ClientSecretCredential`, `CertificateThumbprint`,
  `ClientId`, `TenantId`, `Environment`, `Scopes`, `NoWelcome`) cannot bind.
  App-only flows otherwise unchanged.
- **EN-2 / EN-4 — explicit Graph→Entra command map.** New
  `Get-IdEntityEntraCommandMap` and `Resolve-IdEntityEntraCommand` replace
  the `-Mg`→`-Entra` regex (`Update-MgUser`→`Set-EntraUser`,
  `Get-MgAuditLogSignIn`→`Get-EntraAuditSignInLog`,
  `New-MgGroupMember`→`New-EntraGroupMember`,
  `Remove-MgGroupMemberDirectoryObjectByRef`→`Remove-EntraGroupMember`, with
  `DirectoryObjectId`→`MemberId` and `Search`→`SearchString` renames). Unknown
  names fail with `IdEntityEntraCommandNotFound`. Backend probe/import and
  command resolution use module-name prefixes so submodule-only installs work.
  Dropped `Filter`/`Search`/`SearchString`/`ConsistencyLevel` throw
  `IdEntityEntraParameterUnsupported`; other unknown parameters still warn.
- **EN-3 — `Remove-EntraGroupMember` calls
  `Remove-MgGroupMemberDirectoryObjectByRef`** (a cmdlet that actually
  exists) with `GroupId` + `DirectoryObjectId`.
- **EN-5 — `-SearchString` really filters.** Graph backend: `Search`
  (`"displayName:<s>" OR "userPrincipalName:<s>" OR "mail:<s>"`) plus
  `ConsistencyLevel=eventual`; Entra backend: `SearchString`.
  `Get-EntraGroup` / `Get-EntraServicePrincipal` send `Search` (+
  `ConsistencyLevel`) instead of the non-existent Graph `SearchString`.
- **EN-6 — OData escaping.** `ConvertTo-IdEntityODataEscapedString` doubles
  `'`; `Get-AdHybridUser` escapes the interpolated SID/UPN values.
- **GEN-1 — `Get-AdUser` no longer returns computers.**
  `Get-AdUser`/`Get-AdGroup`/`Get-AdComputer`/`Get-AdOrganizationalUnit`
  AND `(objectCategory=...)` into `-Filter` searches (`person`, `group`,
  `computer`, `organizationalUnit`); `Get-AdObject` stays generic; identity
  lookups unchanged.
- **GEN-2 — strict `-gt`/`-lt`.** `-gt` → `(&(attr>=v)(!(attr=v)))`, `-lt` →
  `(&(attr<=v)(!(attr=v)))`; `-ge`/`-le` unchanged.
- **GEN-3 — `-ResultSetSize` truncates instead of failing.**
  `Invoke-IdEntityLdapSearch` no longer sets `SearchRequest.SizeLimit`
  (which made AD answer LDAP result 4 sizeLimitExceeded); it truncates
  locally at the limit and writes one `Write-Warning`. Help on all Get-Ad*
  cmdlets and `Search-AdDirectory` matches.
- **Tests + CI.** New `tests/Unit/AdSafety.Review.Tests.ps1`,
  `EntraBackend.Review.Tests.ps1`, `FilterLimit.Review.Tests.ps1`,
  `RealSdkContract.Tests.ps1`, shared helpers in `tests/Fakes/`, fake
  conformance tests for the real cmdlets, and two new CI jobs:
  `sdk-contract` (installs Microsoft.Graph 2.42.0 / Microsoft.Entra 1.3.0
  submodules, runs the unit suite) and `integration-samba` (Samba AD DC +
  `-Integration`). Added `AGENTS.md` at the repo root with the six
  guardrails. Unit total rose from 230 to 364 passed (0 failed, 2 skipped);
  ScriptAnalyzer stays at 0 findings. Docs reconciled:
  `research/03-source-entra/discrepancies.md` (dated reconciliation section),
  `docs/entra-scopes.md`, `docs/AUTH-MATRIX.md`, `docs/MIGRATION.md`,
  `docs/COMPARISON.md`, `README.md`, `CONTRIBUTING.md`, `CHANGELOG.md` and
  the comment-based help of the affected cmdlets.

## 4. Verification gates (what "valid" means)

- **Unit tests: 364 passed, 0 failed, 2 skipped** (skips = Windows-only
  StartTLS cases and the Samba-gated integration file). Suite: AD read/write
  CRUD, password/TLS rules, group membership incl. ranged retrieval +
  matching-rule-in-chain, tree-delete, Entra CRUD via the Graph seam
  (mocked), hybrid matching, session-pool/SEC-04 regression, standards
  conformance, and the review-remediation suites (AD safety, Entra backend,
  filter/limit, real-SDK contract).
- **ScriptAnalyzer: 0 findings at Information severity** across `src/`.
- **Build: `./build.ps1`** composes `output/IdEntity` (47 private +
  46 public files) and the built manifest imports with all 46 cmdlets.
- **Import speed: < 3000 ms** (currently ~35 ms built, ~20 ms dev).
- **Help rendering**: `Get-Help <cmdlet> -Full` shows synopsis,
  parameter descriptions, and examples for every exported cmdlet.

## 5. How to validate the entire repo (commands)

```sh
cd identity
pwsh -NoProfile -File ./tests/run-tests.ps1        # 364 passed / 0 failed / 2 skipped expected; exit code = failed tests+containers
pwsh -NoProfile -Command "Invoke-ScriptAnalyzer -Path ./src -Recurse -Severity Information"   # expect 0
./build.ps1                                         # builds output/IdEntity
pwsh -NoProfile -Command "Import-Module ./output/IdEntity/IdEntity.psd1; (Get-Command -Module IdEntity).Count"   # 46
pwsh -NoProfile -Command "Import-Module ./output/IdEntity/IdEntity.psd1; (Get-Help Get-AdUser -Full | Out-String) -match 'RSAT-style PowerShell filter string'"   # True
```

Environment facts a validator needs:

- Dev machine: pwsh 7.5.4, Pester 6.3.0; **CI pins Pester 5.9.2**
  (the version the green 3-OS run validated). Do not "upgrade" the pin
  without re-validating CI. The review remediation was also verified on the
  Mac Studio host (pwsh 7.7.1, same module set).
- Microsoft.Graph 2.42.0 and Microsoft.Entra 1.3.0 ARE installed on the dev
  machine, as **submodules only** (no meta `Microsoft.Graph` /
  `Microsoft.Entra` module; `Get-Module -ListAvailable Microsoft.Graph` is
  `$null` and `Get-Command -Module Microsoft.Graph` returns 0 commands). The
  Entra behaviour tests still run against fakes/mocks; the SDK contract and
  fake-conformance tests run against the real modules and skip with an
  explicit reason when a module is absent. Do not rely on
  `Get-Command -Module Microsoft.Graph` — resolve by module-name prefix.
- Integration suite (`tests/Integration/`) is gated on env vars
  `IDENTITY_TEST_DC/USER/PASSWORD` + a Samba AD DC
  (`docker-compose.integration.yml`, realm corp.example.com). Pester
  binds `-Skip:` at DISCOVERY time — keep the file-level
  `$skipIntegration` pattern.
- Entra tests must stay domain-free/mocked; AD half must work fully
  without any Graph module installed.
- YAML validation on this machine: `ruby -ryaml` (python yaml module
  absent).
- GitHub access: `gh` via GH_TOKEN from Bitwarden vault item "GitHub"
  (id 67e74b2c-74ac-49e6-93f4-ad6600a8c71e, field `BW hermes-cli`);
  repo-local git credential helper `!gh auth git-credential`. Never print
  token values. Tangled remote pushes over git; Tangled CLI is present
  but not logged in.
- Module GUID 84062c19-310d-4d2a-a089-ece680ece005; PS 7.4 floor;
  TLS-first: plaintext simple bind refused without `-AllowUnencrypted`;
  `unicodePwd` writes only over LDAPS/Kerberos-sealed channels.

## 6. Known traps (things that WILL bite you)

1. **`#Requires` + before-function help block** = silent metadata-only
   help (see §3.3). Help stays INSIDE the function body. Regression test
   guards this; do not "tidy" help back to the top of the file.
2. **Pester 5 vs 6 differences**: CI runs 5.9.2, dev box runs 6.3.0.
   Past trap: type literals in `Should -BeOfType` failed on 5.x. If a
   test passes locally but fails in CI, check version-sensitive
   constructs first.
3. **`-Skip:` binds at discovery** — a `$script:skip` set in `BeforeAll`
   produces a container discovery failure, not a skip.
4. **Nested scriptblock params** (e.g. `$name_, $values_` inside
   `$addAttribute = { param(...) }` in `New-AdUser.ps1`) show up in a
   naive whole-AST parameter scan. Parameter-documentation tooling must
   bind to the TOP-LEVEL function's `ParamBlock` only — that is what the
   standards test does.
5. **InModuleScope unrolls single-element arrays** — a hashtable `.Count`
   can become 2 in older Pester. Don't "fix" the module; fix the test.
6. **`Get-Help`'s Examples object** does not serialize reliably under
   Pester (`ConvertTo-Json` → null). Assert on the defining file's
   `.EXAMPLE` text, and on `Get-Help -Full` rendered strings, instead.
7. **zsh 5.9 quirk** on this host: per-iteration `local` in a loop echoes
   to stdout — hoist locals to function top in shell tooling.
8. **macOS S.D.S.P limitations** (documented, by design): Auto =
   LDAPS-only on Unix; StartTLS is Windows-only; Negotiate unavailable
   on Unix. These are DOCUMENTED in `docs/AUTH-MATRIX.md`, not bugs.
9. **GitHub macOS runner outages** happen (see §3.4). If the macOS CI
   job queue-cancels with zero steps and `runner_id: 0`, it is
   infrastructure — rerun later or validate on a local Mac before
   blocking on it.
10. **`Get-Command -Module Microsoft.Graph` (or `Microsoft.Entra`) returns
    nothing with submodule-only installs**, and `Get-Module -ListAvailable
    Microsoft.Graph` is `$null`. Probe availability and resolve commands by
    module-name prefix (`Microsoft.Graph*`, `Microsoft.Entra*`); see
    `AGENTS.md` rule 1.

## 7. Open / deferred items

- `Connect-IdEntityEntra -Environment` still declares
  `Global, USGov, USGovDoD, Germany, China, Canary`, while the installed
  SDK's `Get-MgEnvironment` offers `Global, China, USGov, USGovDoD,
  BleuCloud, DelosCloud, GovSGCloud` (D-18 in
  `research/03-source-entra/discrepancies.md`). Aligning the ValidateSet is
  a param-block change, deliberately left out of the docs remediation.
- PSGallery publish: deferred by owner. `publish.yml` fires only on a
  `v0.1.0` tag (never pushed); the `psgallery` GitHub Environment and
  `PSGALLERY_API_KEY` secret do not exist yet. INFO-02 in the red-team
  ledger notes this assumption.
- 2026-12-26 CI runs on the standards commits: ubuntu + windows green;
  macOS leg blocked by the GitHub fleet outage and cancelled at owner
  request after local macOS validation (230/230). The `628fad9` push
  triggers a fresh run whose macOS job may still queue.
- Dead Bitwarden PAT fields (`portainer-read`, old `BW hermes-cli`) can
  be deleted at the owner's convenience.
