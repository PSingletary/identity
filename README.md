# IdEntity

Cross-platform PowerShell 7 module for managing **on-premises Active Directory
(over LDAP)** and **Microsoft Entra ID (via Microsoft Graph)** from macOS,
Linux, and Windows.

- **No RSAT, no ADSI, no Windows-only APIs.** On-prem AD is accessed with
  `System.DirectoryServices.Protocols` (`LdapConnection`), which ships with
  PowerShell 7 on every platform.
- **TLS-first.** Simple binds that would send plaintext passwords are refused
  unless you pass an explicit `-AllowUnencrypted` acknowledgement.
- **Full CRUD** — including password reset (`unicodePwd` over LDAPS /
  Kerberos-sealed connections), group membership with ranged retrieval for
  >1500-member groups, OU tree deletes, move / rename — plus full
  create/update/delete for Entra ID users and groups through Microsoft Graph.
- **Entra is optional.** The AD half works fully without
  `Microsoft.Graph` / `Microsoft.Entra` installed; the Entra cmdlets detect
  their absence and offer to install. Submodule-only installs (for example
  `Microsoft.Graph.Authentication`, `.Users`, `.Groups`, ...) count as
  installed — there is no need for the meta-module.

Status: **0.1.0** — complete AD CRUD + Entra layer; see
[CHANGELOG.md](CHANGELOG.md).

## Requirements

- PowerShell 7.4+ (developed against 7.6 LTS; macOS, Linux, Windows)
- On-prem AD: reachability to a domain controller (LDAPS 636 recommended)
  and either a domain credential (simple bind over TLS) or a Kerberos ticket
- Entra ID: `Microsoft.Graph` (primary) or `Microsoft.Entra` (alternative) —
  auto-detected with an install offer, and only needed for the Entra half.
  Both work with submodule-only installs (`Microsoft.Graph.*` /
  `Microsoft.Entra.*`); the meta-module is optional. The Entra backend is
  selected with `-UseEntraModule`.

## Install

From the PowerShell Gallery (once published):

```powershell
Install-Module IdEntity -Scope CurrentUser
```

Or build from source (the built module imports from `output/IdEntity`):

```powershell
git clone https://github.com/PSingletary/identity
cd identity && ./build.ps1
```

## Quickstarts

### (a) macOS + kinit + Kerberos Negotiate

```bash
kinit patrick@CORP.EXAMPLE.COM   # realm UPPERCASE; see docs/macOS-kerberos-setup.md
```

```powershell
Connect-AdDirectory -Server dc01.corp.example.com -AuthType Negotiate
Get-AdUser jdoe
```

No password is passed to the module — the existing ticket cache is reused
(`KRB5CCNAME` honored). If the DC rejects SASL GSSAPI, use quickstart (b).

### (b) macOS / Linux + LDAPS simple bind

```powershell
Connect-AdDirectory -Server dc01.corp.example.com -TlsMode Ldaps `
    -AuthType Basic -Credential (Get-Credential)
Get-AdUser -Identity jdoe -Properties memberOf,lastLogonTimestamp
Set-AdAccountPassword -Identity jdoe -New (Read-Host -AsSecureString)
```

Custom CA on macOS/Linux must live in the **system trust store** (.NET does
not allow a pre-connect certificate callback on Unix — see
docs/AUTH-MATRIX.md note C). On Windows, `-SessionOption
@{ CertificateAuthorityPath = 'ca.pem' }` validates the server certificate's
chain against that CA file (PEM or DER) and the server hostname (SAN DNS/IP,
wildcard, CN fallback; fail-closed):

```bash
sudo security add-trusted-cert -d -r trustRoot -k /Library/Keychains/System.keychain ca.pem
```

Platform/test coverage: the certificate callback is Windows-only at runtime
(Unix uses the system trust store). Its unit tests in
`tests/Unit/AdSafety.Review.Tests.ps1` generate certificates in-process and
invoke the `(LdapConnection, X509Certificate)` delegate directly on every OS,
including the `windows-latest` CI job; they cover untrusted chains, hostname
mismatch, SAN match, wildcard/IP SANs, CN fallback, and fail-closed behaviour
without opening a live LDAPS connection. The `integration-samba` job covers
only the Linux system-trust path (see `tests/Integration/README.md`).

### (c) Client certificate / SASL EXTERNAL (Windows)

```powershell
$cert = [System.Security.Cryptography.X509Certificates.X509Certificate2]::CreateFromPemFile('user.pem')
Connect-AdDirectory -Server dc01 -AuthType Basic -ClientCertificate $cert -TlsMode Ldaps
```

Windows only — see docs/AUTH-MATRIX.md note E for the Unix limitation.

### (d) Anonymous read-only

```powershell
Connect-AdDirectory -Server dc01.corp.example.com -AuthType Anonymous -TlsMode Ldaps
Get-AdRootDSE
Search-AdDirectory -LdapFilter '(&(objectClass=computer)(!(userAccountControl:1.2.840.113556.1.4.803:=2)))'
```

### (e) Entra interactive

```powershell
Connect-IdEntityEntra -Scopes User.Read.All, Group.Read.All
Get-EntraUser -Identity jdoe@corp.example.com
```

`-UseDeviceCode` for the device-code flow; `-UseEntraModule` switches the
backend to the `Microsoft.Entra` module instead of the Graph SDK (either
backend works from its submodules alone). Device code sends the backend's
`UseDeviceCode` parameter and requires a backend that accepts it (or one of
its aliases); if the loaded SDK does not, the call fails with
`IdEntityEntraParameterUnsupported` instead of quietly dropping the switch.
App-only certificate and client-secret flows are unchanged.

### (f) Entra app-only with certificate

```powershell
Connect-IdEntityEntra -AppOnly -TenantId $tenantId -ClientId $clientId `
    -CertificateThumbprint $thumb
New-EntraUser -DisplayName 'Jane' -UserPrincipalName jj@corp.example.com `
    -MailNickname jj -Password $secure
```

### Hybrid (both worlds)

```powershell
Connect-AdDirectory -Domain corp.example.com
Connect-IdEntityEntra -Scopes User.Read.All
Get-AdHybridUser -Identity jdoe   # on-prem + Entra objects side by side
```

## Documentation

| Doc | Contents |
|---|---|
| [docs/AUTH-MATRIX.md](docs/AUTH-MATRIX.md) | every auth × TLS × platform combination, what works and why |
| [docs/MIGRATION.md](docs/MIGRATION.md) | RSAT `ActiveDirectory`, `AzureAD`, `MSOnline` → IdEntity mapping tables |
| [docs/COMPARISON.md](docs/COMPARISON.md) | vs PSOpenAD (with credit to jborean93's prior art) |
| [docs/entra-scopes.md](docs/entra-scopes.md) | least-privilege Graph scopes per Entra cmdlet |
| [docs/macOS-kerberos-setup.md](docs/macOS-kerberos-setup.md) | kinit, Heimdal vs brew MIT krb5, /etc/krb5.conf |
| [tests/Integration/README.md](tests/Integration/README.md) | Samba AD DC docker harness for integration tests |

## Repository layout

```
src/            Module source (IdEntity.psd1 / IdEntity.psm1 / Public / Private)
tests/          Pester 5 tests (Unit/ = domain-free, Integration/ = gated, Fakes/ = shared fakes)
docs/           AUTH-MATRIX.md, MIGRATION.md, COMPARISON.md, VALIDATION.md, setup guides
examples/       Recipes for common admin tasks
build.ps1       Composes the shippable single-file module into output/
.github/        CI workflows (pwsh matrix: macOS, Ubuntu, Windows; sdk-contract; integration-samba)
AGENTS.md       Ground rules for agents/humans adding or changing cmdlets
```

## Development

```powershell
./tests/run-tests.ps1            # domain-free unit tests
Invoke-ScriptAnalyzer -Path ./src -Recurse   # gate: 0 findings
./build.ps1                      # composes output/IdEntity
./tests/run-tests.ps1 -Integration   # against the Samba AD DC harness
```

See [CONTRIBUTING.md](CONTRIBUTING.md) for the gates, layout, and the
GitHub + Tangled mirroring model.

## License

MIT — see [LICENSE](LICENSE). Copyright (c) 2026 Patrick Singletary.
