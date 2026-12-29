# CONTRIBUTING.md

## Layout

```
src/IdEntity.psd1         module manifest (GUID + PSGallery metadata)
src/IdEntity.psm1          static region (classes/enums/session state) +
                           dev dot-sourcing of Private/ and Public/
src/Private/*.ps1          internal helpers (one function per file)
src/Public/*.ps1           exported cmdlets (one function per file,
                           filename = function name — the export list is
                           derived from the basenames)
tests/Unit/*.Tests.ps1     domain-free Pester 5 tests (must run with no
                           DC, no network, no Graph/Entra modules)
tests/Fakes/              shared fake builders for the Entra seam tests
tests/Integration/        gated tests (tag 'Integration') + Samba harness
docs/                      AUTH-MATRIX, MIGRATION, COMPARISON, VALIDATION,
                           entra-scopes, macOS Kerberos setup
build.ps1                  composes the single-file module into output/
AGENTS.md                  guardrails for agents/humans (SDK verification,
                           no first-match, fail-loud parameters, ...)
```

## Rules of the road

1. **Classes and enums live only in `IdEntity.psm1`** (inside the marked
   static region) — dot-sourced class definitions do not bind, and the build
   copies the static region verbatim.
2. **One function per Public file, filename = function name.** Both the dev
   module's `Export-ModuleMember` and the build derive the export surface
   from basenames.
3. **Transport seams stay injectable** (`Invoke-IdEntityLdapRequest`,
   `Invoke-IdEntityEntraCommand`) so the unit suite can mock them;
   internal seams that tests fake are deliberately typed `[object]`.
4. **PowerShell pitfalls that have bitten this codebase (all verified
   the hard way):** `@()` unrolls arrays one level — comma-wrap
   (`,$value`) to pass/return an array as one value, and remember
   `DirectoryAttributeModification` itself is a collection; a comma
   inside a method argument list (`[T]::new("..." -f $a, $b)`) splits the
   args — hoist the `-f` out; typed `catch [SomeType]` misses wrapped
   exceptions — walk `InnerException`; the .NET Unix `ResultCode` enum
   carries indices, not wire codes — always use `LdapException.ErrorCode`.
5. **Verify SDK names against the installed module, never assume.** Resolve
   Graph/Entra cmdlets by module-name prefix (`Microsoft.Graph*`,
   `Microsoft.Entra*`) — `Get-Command -Module Microsoft.Graph` returns
   nothing with submodule-only installs. See AGENTS.md before changing a
   cmdlet name, parameter or error ID.

## Gates (every PR)

```powershell
./tests/run-tests.ps1                                  # exit code 0
Invoke-ScriptAnalyzer -Path ./src -Recurse -Severity Information   # 0 findings
./build.ps1                                            # builds clean
# built module imports in < 3 s with the full export list
```

CI runs the same gates on macOS, Ubuntu, and Windows
(`.github/workflows/ci.yml`), plus two extra jobs:

- `sdk-contract` (ubuntu) — installs the real Microsoft.Graph 2.42.0 and
  Microsoft.Entra 1.3.0 submodules and runs the unit suite, so
  `tests/Unit/RealSdkContract.Tests.ps1` checks command-map entries and
  parameter surfaces against the real SDK.
- `integration-samba` (ubuntu) — brings up the Samba AD DC from
  `docker-compose.integration.yml` and runs `./tests/run-tests.ps1
  -Integration`.

## Remotes: GitHub + Tangled

The repository is mirrored between GitHub and Tangled (ATProto git):

- **Canonical / CI**: `https://github.com/PSingletary/identity`
  (GitHub Actions run the 3-OS test matrix; tags `v*` publish to the
  PowerShell Gallery via `.github/workflows/publish.yml` with the
  `PSGALLERY_API_KEY` secret).
- **Mirror**: Tangled at `https://tangled.org/psingletary.com/identity-mirror`
  (ATProto git; issues and pull requests live wherever you prefer to
  receive them).

### Tangled mirror (already set up)

The mirror repo was created via the tangled.org web UI and is on
`knot1.tangled.sh` (repo DID `did:plc:twwaknc7dyrvj3fwzcmcmpra`,
SHA-1 object format — matching this repository's history). The remote is
configured as `tangled`:

```bash
git remote add tangled psingletary.com@tangled.org:did:plc:twwaknc7dyrvj3fwzcmcmpra
git push -u tangled main
```

Pushes use SSH with the handle as the user; if SSH is not yet authorized
on a new checkout, `tangled auth login psingletary.com` followed by
`tangled auth setup-git --repo psingletary.com/identity-mirror` configures
the per-checkout credential helper.

Everyday mirroring is then `git push origin main && git push tangled main`.

## Releasing

1. Update `src/IdEntity.psd1` `ModuleVersion` and `CHANGELOG.md`.
2. Tag `v<version>`; the publish workflow verifies the tag matches the
   manifest, runs all gates, and publishes `output/IdEntity` to PSGallery.
