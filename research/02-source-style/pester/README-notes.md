# pester/README-notes.md — Pester facts, module testing, coverage, Samba integration, and repo audit

Leg: SA-3-Test-Strategy (2026-12-27 UTC). Fetched sources (all logged in
`research/_cache/fetch-log.jsonl`; quotes are verbatim and were machine-checked against the cached
page text):

- pester/Pester repo at commit `3c2bdb56b5f2af72b65d6d6b694aa0a9c1a5e7f6` (2026-12-14), Apache-2.0
  (LICENSE blob decodes to "Licensed under the Apache License, Version 2.0"; GitHub API reports
  `spdx_id: NOASSERTION`). Releases API: latest tag `6.3.0` (2026-12-05); `5.9.2` also 2026-12-05.
- pester.dev v6 docs: discovery-and-run, mocking, modules, data-driven-tests, code-coverage,
  migrations/v5-to-v6.
- SambaWiki (tier 1 for Samba): "Setting up Samba as an Active Directory Domain Controller", "FAQ".
- Local repo reads (observable, V12): `tests/**`, `.github/workflows/ci.yml`, `docs/VALIDATION.md`,
  `docker-compose.integration.yml`, `build.ps1`.

Tier note: the Pester docs are first-party project docs but pester.dev / GitHub are **tier 3**
(community-maintained) under CONTRACT V6; SambaWiki is tier 1 for Samba semantics.

## 1. Version facts (correcting the plan's assumption)

- **Current major line is Pester 6**, not 5.6.x: GitHub releases API latest = `6.3.0` (2026-12-05);
  `5.9.2` was released the same day and 5.x continues as a maintenance line ("tag_name": "5.9.2",
  "tag_name": "6.2.0" in the 10 most recent releases).
- Supported PowerShell: Pester README — "It is compatible with Windows PowerShell 5.1 and PowerShell
  7.4 and newer."; migration page — "Pester 6 targets **Windows PowerShell 5.1** and **PowerShell 7.4+**."
  and "Support for PowerShell 3, 4, 6 and early/unsupported 7 was removed".
- Local dev machine has Pester **6.3.0** (`docs/VALIDATION.md` line 62: "Dev machine: pwsh 7.5.4, Pester 6.3.0")
  while **CI pins 5.9.2**; so version-sensitive constructs must be valid in both 5.x and 6.x.
- Pester 6 is mostly backwards compatible with 5: "Pester v6 builds on v5 and behaves mostly the same,
  which keeps it backwards-compatible." and "Your existing `Should -Be` assertions keep working, so
  you don't have to rewrite them to upgrade."
- Licence: Apache-2.0 (LICENSE blob); repo HEAD `3c2bdb5` (2026-12-14).

## 2. Pester 5 (and 6) discovery / run model — what changed from v4

| Fact | Verbatim quote | Source |
|---|---|---|
| Two phases | "Pester runs your test files in two phases: Discovery and Run." | pester.dev discovery-and-run |
| Rule 1 | "Put all your test-code into `It`, `BeforeAll`, `BeforeEach`, `AfterAll` or `AfterEach`." | same |
| Rule 2 | "Put no test-code directly into `Describe`, `Context` or on the top of your file, without wrapping it in one of these blocks." | same |
| v4 vs v5 | "In Pester v4 the execution of your test code was mostly top-down, with the exception of all the `Before*` and `After*` blocks." | same |
| v5 complexity | "Pester v5 and later takes this to the next level and manipulates the execution of your test file in a more complex way." | same |
| TestCases evaluated early | "`-TestCases` are evaluated during `Discovery`, but `BeforeAll` won't run until the `Run` phase." | same |
| Dynamic test data | "Running code in Discovery is used for dynamically creating tests. That code should be placed into `BeforeDiscovery`" | same |
| Pester 6 file ordering | "In Pester v6, each file is discovered and run before the next file starts." | same |
| v5 per-file note | "In Pester v5 the phases were global: every file was discovered first, and only then was every file run" | same |

Consequences for a suite: top-level code (and `Describe`/`Context` bodies) runs at discovery; setup
belongs in `BeforeAll`/`BeforeEach`; data used to generate tests belongs in `BeforeDiscovery` or
`-ForEach`; `-Skip:` is bound at discovery (consistent with the repo's own note in
`tests/Integration/AdDirectory.Integration.Tests.ps1`: "the skip condition is evaluated at FILE level
because Pester binds -Skip: at discovery time, before BeforeAll runs").

## 3. Constructs — documented behaviour

| Construct | Documented statement (verbatim) | Source |
|---|---|---|
| `Describe`/`Context`/`It` | "During discovery, it quickly scans your test files and discovers all the Describes, Contexts, Its and other Pester blocks." | discovery-and-run |
| `-ForEach` | "To define examples for a test, use `-ForEach` on an `It` block." | data-driven-tests |
| `-TestCases` | "On `It` block the parameter is also aliased `-TestCases` for backwards compatibility." | data-driven-tests |
| `-ForEach` on blocks | "The same `-ForEach` syntax is used on `Describe` (or `Context`) to generate those blocks from the provided data:" | data-driven-tests |
| `-ForEach` with array | "`-ForEach` is most powerful when used with an array of hashtables, but it can take any array." | data-driven-tests |
| v6 empty ForEach | "Pester v6 will throw an exception when `-ForEach` is passed `$null` or an empty array to avoid silently ignoring the test." | data-driven-tests |
| v6 empty ForEach fix | "Check any `-ForEach`/`-TestCases` that can be empty — it now throws unless you add `-AllowNullOrEmptyForEach`." | v5-to-v6 |
| `Mock` | "Mocks the behavior of an existing command with an alternate implementation." | mocking |
| What can be mocked | "Mock the behavior of ANY powershell command." | mocking |
| Mock scope (v5+) | "Mocks are no longer effective in the whole `Describe` / `Context` in which they were placed." | mocking |
| Mock counting scope | "Counting mocks depends on where the assertion is placed." | mocking |
| ParameterFilter | "Parameter filters no longer require you to use `param()`." | mocking |
| Mocking inside a module | "If you need to mock calls to commands which are made from inside a Script Module, additional code is required." | mocking |
| `$PesterBoundParameters` | "A new `$PesterBoundParameters` variable is included as a replacement." | mocking |
| Native command mocking | "Mocking native commands can be done in a similar way as Powershell functions/cmdlets." | mocking |
| Classes + Mock (PS 6+) | "In PowerShell 6 and later functions called by classes can be mocked as above with no known problems." | mocking |
| v6 mock fall-through | "Mocks no longer fall through to the real command" | mocking |
| `InModuleScope` | "you can cause entire sections of your test script to execute inside the targeted script module." | modules |
| `InModuleScope` guidance | "Avoid putting in InModuleScope around your Describe and It blocks." | modules |
| Why avoid it | "`InModuleScope` is a simple way to expose your internal module functions to be tested, but it prevents you from properly testing your published functions, does not ensure that your functions are actually published and slows down test discovery by loading the module." | modules |
| No -ModuleName inside | "Notice that when using `InModuleScope`, you no longer need to specify a `-ModuleName` parameter when calling `Mock` or `Should-Invoke` for commands within that module." | modules |
| InModuleScope persistence | "Variables and functions created inside InModuleScope won't persist by default" | modules |
| Script modules | "Pester fully supports Script modules, so both `Mock` and `InModuleScope` can be used without any workarounds." | modules |
| Manifest modules | "Pester supports Manifest modules, so both `Mock` and `InModuleScope` can be used without any workarounds." | modules |
| Binary modules | "Use of `InModuleScope` and injecting mocks inside module (using `-ModuleName MyBinaryModule`) are not possible and there are no workarounds." | modules |

Should operators (Pester 5): the v5 syntax `Should -Be`, `Should -Throw`, `Should -BeNullOrEmpty`,
`Should -Not -Contain` etc. is the baseline; `Should -Invoke` / `Should -InvokeVerifiable` replaced
`Assert-MockCalled` / `Assert-VerifiableMock` (v5 deprecated, v6 removed: "Replace `Assert-MockCalled`
/ `Assert-VerifiableMock` with `Should -Invoke` / `Should -InvokeVerifiable`.").
Pester 6 adds an optional `Should-*` family (`Should-Be`, `Should-Throw`, `Should-Invoke`, ~40 more)
— "They are **not** part of upgrading".

## 4. What changed in Pester 6 (v5-to-v6 migration page)

- PowerShell support: only Windows PowerShell 5.1 and PowerShell 7.4+.
- `-ForEach`/`-TestCases` with `$null` or empty array now throws unless `-AllowNullOrEmptyForEach`
  (or `Run.FailOnNullOrEmptyForEach = $false`).
- Duplicate `BeforeAll`/`BeforeEach`/`AfterAll`/`AfterEach` in the same block removed (migration checklist item 3).
- `Assert-MockCalled` and `Assert-VerifiableMock` removed ("Both were deprecated back in v5 and are now fully removed.").
- Mocks no longer fall through to the real command; add a default unfiltered mock.
- `Invoke-Pester` legacy v4 parameter set removed ("The long-deprecated v4-style parameter set was removed from `Invoke-Pester`.").
- `Set-ItResult -Pending` removed; `CodeCoverage.OutputFormat = 'CoverageGutters'` removed.
- Coverage uses a profiler-based tracer by default; `CodeCoverage.UseBreakpoints = $true` restores v5 breakpoint behaviour.
- `Mock.Global` is experimental (opt-in via `Mock.Global` config).
- Per-file discovery+run (see §2).

## 5. Coverage — documented options and thresholds

- Not `-CodeCoverage` any more: "To generate Code Coverage metrics we no longer rely in the `-CodeCoverage` parameter of the `Invoke-Pester` command." Configure `New-PesterConfiguration`:
  `CodeCoverage.Enabled`, `CodeCoverage.Path`, `CodeCoverage.OutputFormat` (JaCoCo default, Cobertura option),
  `CodeCoverage.OutputPath`, `CodeCoverage.OutputEncoding`, `CodeCoverage.UseBreakpoints`,
  `CodeCoverage.ReportRoot` (defaults to `Run.RepoRoot` found via `.git`).
- Threshold: "The final line displays both the current code coverage and the desired target coverage."
  and "You can customize the target coverage by configuring the CodeCoverage.CoveragePercentTarget option."
  (display target; the fetched page does not state that Pester fails the run when below target — see
  unverified_claims U22).
- Output: "By default, Pester generates a `coverage.xml` file in [JaCoCo](https://www.jacoco.org/) format."
  "Pester v6 can also output [Cobertura](https://cobertura.github.io/cobertura/) format if you need it."
- Gotcha: "Pester does not traverse directories." — set `CodeCoverage.Path` or locate tests beside the code.
- Exclusion: "To exclude a function (or scriptblock) from code coverage,"
  place `[System.Diagnostics.CodeAnalysis.ExcludeFromCodeCoverage()]` before the param block.
- Pester 6 default collector: "By default Pester v6 collects coverage using a **profiler-based tracer**".
- The repo has **no** code-coverage configuration anywhere (`tests/`, `.github/`: 0 matches for
  CodeCoverage/code coverage).

## 6. Pester + .NET types / LdapConnection — documented vs community

Documented on the fetched Pester pages (tier 3, first-party):
- Mocking *PowerShell commands* only: "Mock the behavior of ANY powershell command."; native apps via
  `$args` ("Mocking native commands can be done in a similar way as Powershell functions/cmdlets.").
- Classes calling functions: PS 6+ works ("In PowerShell 6 and later functions called by classes can be
  mocked as above with no known problems."); Windows PowerShell up to 5.1 has class-caching breakage
  with the Start-Job workaround.
- Module scoping: `InModuleScope` / `Mock -ModuleName`; binary-module limits; Manifest/Script module support.

**Not documented** on the fetched pages: mocking .NET *types*, static methods, or
`[System.DirectoryServices.Protocols.LdapConnection]` / `LdapConnection.SendRequest` directly. Pester's
Mock intercepts commands resolved in a PowerShell scope, not CLR type members. Any pattern for
`System.DirectoryServices.Protocols` therefore is **community pattern (tier 3/4, not fetched)** — the
recommended, evidence-backed approach for IdEntity is to keep the .NET protocol calls behind module
functions/seams and mock those commands from inside the module (`InModuleScope` + `Mock`), which is
what the repo already does for module-internal commands (see §7). Record .NET-type mocking recipes in
`unverified_claims.md` (U21) until a Pester page or maintainer statement is fetched.

Repo evidence for the seam approach: `tests/Unit/Entra.Tests.ps1` mocks `Get-Module` etc. inside
`InModuleScope -ModuleName IdEntity`, and the Entra backend is faked with `New-Module` dynamic modules.

## 7. Repo audit — tests/ vs Pester 5 practice (observable, V12)

Files: `tests/run-tests.ps1`, `tests/Unit/*.Tests.ps1` (9 files), `tests/Integration/AdDirectory.Integration.Tests.ps1`,
`tests/Integration/README.md`, `docker-compose.integration.yml`.

| Practice | Observed in repo | Assessment |
|---|---|---|
| Pester version floor | `#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }` on test files; `run-tests.ps1` checks `Version -ge [version]'5.0'` | Valid for 5.x and 6.x; CI pins 5.9.2, dev has 6.3.0 |
| Configuration | `New-PesterConfiguration` with `Run.Path`, `Run.PassThru`, `Run.Exit = $false`, `Output.Verbosity = 'Detailed'`, `Filter.ExcludeTag` | Pester 5/6 idiom |
| Exit code | `exit ($result.FailedCount + $containerFailures)` using `FailedContainersCount` when present | Good: catches discovery failures |
| Discovery-safe setup | Module imported in `BeforeAll`; `AfterAll` removes it | Compliant |
| `InModuleScope` | 175 occurrences, all inside `It`/`BeforeEach` bodies; uses `-Parameters @{...}` and `-ModuleName IdEntity` | Placement follows Pester guidance ("at least limit it to inside the It block"); heavy use has the documented discovery cost ("slows down test discovery by loading the module") and can be replaced by `Mock -ModuleName` where only mocks are needed |
| Mocks | 46 `Mock` calls in 4 files (Entra, ReadCmdlets, SessionLayer, WriteCmdlets); all inside `InModuleScope` (so no `-ModuleName` needed); `-ParameterFilter` used; `0` `Assert-MockCalled`, `0` `Should -Invoke` | Compatible with v5/v6; no v6 mock fall-through reliance observed (default mocks exist alongside filtered ones, e.g. Entra.Tests lines 39-43) |
| `-ForEach` | 6 uses, all in `tests/Unit/FilterParser.Tests.ps1`, with literal hashtable arrays | No empty-array risk (v6 throw) observed |
| `-TestCases` | 0 uses | – |
| `BeforeDiscovery` | 0 uses | – |
| `-Skip:` | 8 uses: platform skips (`-Skip:$IsWindows` / `-Skip:(-not $IsWindows)`) in SessionLayer.Tests; integration uses file-level `$skipIntegration` because "Pester binds -Skip: at discovery time" | Correct discovery-time handling |
| `Should` syntax | 344 `Should -Be` plus `Should -Throw -ErrorId`, `Should -BeNullOrEmpty`, `Should -Not -Contain`, `Should -BeGreaterThan` | v5 syntax, still supported in v6 |
| Coverage | none configured | Gap: no CodeCoverage.Enabled/Path/CoveragePercentTarget in run-tests.ps1 or CI |
| `Should -Be` on collections | `Should -Be @()` etc. in Standards.Tests.ps1 | v5 collection semantics; note v6 warns/changes `Should -Be` for collections per migration doc hints (verify with 5.9.2 and 6.3.0) |
| Integration gating | `-Tag 'Integration'`, env vars `IDENTITY_TEST_DC/USER/PASSWORD`, excluded by tag in default run | Compliant |
| Pester 6 upgrades | No `Set-ItResult -Pending`, no `Assert-MockCalled`, no v4 `Invoke-Pester` params | Low v6 migration risk |

Standards.Tests.ps1 documents a local quirk (observable, not a web claim): a `<# #>` help block placed
*before* `function` fails to associate when the file opens with `#Requires`; help must live inside the
function body. Carry to findings.md (SA-5).

## 8. Samba AD DC for integration tests (tier 1 for Samba)

- "Starting from version 4.0 (released in 2012,) Samba is able to serve as an Active Directory (AD)
  domain controller (DC)." and "Samba operates at the forest functional level of **Windows Server 2008 R2**".
- Provisioning: "The `samba-tool domain provision` command provides several parameters to use with the
  interactive and non-interactive setup."; `--use-rfc2307` recommended for a new AD; DNS backends
  `SAMBA_INTERNAL`, `BIND9_DLZ` (BIND9_FLATFILE/NONE unsupported and to be removed); "Samba does not
  support renaming the AD DNS zone and Kerberos realm."
- Backends: "Samba as an AD DC only supports:" the integrated LDAP server as AD back end and the
  Heimdal KDC (experimental MIT KDC with `--with-system-mitkrb5`, Samba >= 4.7).
- LDAP-vs-AD differences documented in the FAQ: "Active Directory requires features, such as ACLs
  stored within the directory and a different schema, that are not supported by LDAP servers."
  "Active Directory uses a different schema than other LDAP servers and thus replicating with non-AD
  DCs is not supported or planned to be supported." The FAQ points at "AD Schema Version Support" for
  schema versions (not fetched).
- Repo harness (observable): `docker-compose.integration.yml` uses image `nowsci/samba-domain:latest`
  (third-party image, not an official Samba image), env `DOMAIN=CORP`, `DNS=true`,
  `DNS_FORWARDER=8.8.8.8`, ports 53/88/389/636/464/135, `cap_add: SYS_ADMIN`, hostname dc01.
  `tests/Integration/README.md` notes: self-signed LDAPS cert not trusted by the host store; Samba
  "max range" default 1500 (suite creates >1500 members for `member;range=`); CI does not run the
  integration tests.
- Not sourced here (quarantined): a point-by-point LDAP feature matrix vs Microsoft AD (schema
  version numbers, functional-level restrictions, unsupported controls) — only the statements quoted
  above are admissible; see unverified_claims U24.

## 9. Known issues / advisories

The fetched Pester docs publish no dedicated known-issues or advisory page. Issues are tracked on
GitHub (`repo.json`: `"has_issues": true`, `"open_issues_count": 59` at fetch) and the README points
contributors to the issues page. Pester release notes/changelog live in the repo (`docs/CHANGELOG.md`
per docs contents listing). No CVE/advisory claim is made here (not fetched).
