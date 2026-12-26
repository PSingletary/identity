# IdEntity

Cross-platform PowerShell 7 module for managing **on-premises Active Directory
(over LDAP)** and **Microsoft Entra ID (via Microsoft Graph)** from macOS,
Linux, and Windows.

- **No RSAT, no ADSI, no Windows-only APIs.** On-prem AD is accessed with
  `System.DirectoryServices.Protocols` (`LdapConnection`), which ships with
  PowerShell 7 on every platform.
- **TLS-first.** Simple binds that would send plaintext passwords are refused
  unless you pass an explicit `-AllowUnencrypted` acknowledgement.
- **Full CRUD**, including password reset (`unicodePwd` over LDAPS /
  Kerberos-sealed connections), group membership, OU tree deletes, and move /
  rename — plus read, create, update, and delete cmdlets for Entra ID users and
  groups through Microsoft Graph.
- **Entra is optional.** The AD half of the module works fully without
  `Microsoft.Graph` / `Microsoft.Entra` installed; the Entra cmdlets detect and
  prompt for the backend if you use them.

> Status: **pre-release scaffold (0.1.0)** — core converters, the RSAT-style
> filter parser, and the error model are in place and unit-tested. Session,
> read, write, and Entra cmdlets land in the upcoming phases; see
> [CHANGELOG.md](CHANGELOG.md).

## Requirements

- PowerShell 7.4+ (developed against 7.6 LTS; works on 7.4/7.5)
- For on-prem AD: network reachability to a domain controller (LDAPS 636 /
  StartTLS 389 recommended) and either a domain credential (simple bind over
  TLS) or a Kerberos ticket (`kinit user@REALM`) for Negotiate/GSSAPI auth
- For Entra ID: `Microsoft.Graph` (primary) or `Microsoft.Entra` (alternative)
  — auto-detected, see `docs/entra-scopes.md` once published

## Repository layout

```
src/            Module source (IdEntity.psd1 / IdEntity.psm1 / Public / Private)
tests/          Pester 5 tests (Unit/ = domain-free, Integration/ = gated)
docs/           AUTH-MATRIX.md, MIGRATION.md, COMPARISON.md, setup guides
examples/       Recipes for common admin tasks
build.ps1       Composes the shippable single-file module into output/
.github/        CI workflows (pwsh matrix: macOS, Ubuntu, Windows)
```

## Development commands

```powershell
# Run the domain-free unit tests
./tests/run-tests.ps1

# Analyze the source (clean at Information severity is the gate)
Invoke-ScriptAnalyzer -Path ./src -Recurse

# Build the shippable module into ./output/IdEntity
./build.ps1
```

## Documentation roadmap

- `docs/AUTH-MATRIX.md` — every auth x TLS x OS combination, what works and why
- `docs/MIGRATION.md` — RSAT `ActiveDirectory`, `AzureAD`, and `MSOnline`
  cmdlet -> IdEntity mapping tables
- `docs/COMPARISON.md` — vs PSOpenAD (read-mostly) and this module's full-CRUD
  + Entra hybrid scope, with credit to jborean93's prior art
- Quickstarts: macOS + Kerberos, macOS + LDAPS simple bind, client-cert,
  anonymous read-only, Entra interactive, Entra app-only with certificate

## License

MIT — see [LICENSE](LICENSE). Copyright (c) 2026 Patrick Singletary.
