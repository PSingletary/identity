# COMPARISON.md — IdEntity vs PSOpenAD

**PSOpenAD by jborean93 (MIT) is the closest prior art to IdEntity's AD
half, and this project stands on its shoulders conceptually.** If your
workload is read-mostly AD access from non-Windows machines, PSOpenAD is a
mature, focused, well-maintained choice — study it at
https://github.com/jborean93/PSOpenAD. IdEntity was written independently
but with its session model, auth matrix, and Unix documentation
deliberately informed by the problems PSOpenAD solved first. Credit where
due: the "Auto = LDAPS-only on Unix" TLS behavior and the
plaintext-acknowledgement-flag UX mirror patterns PSOpenAD and Maester's
AD connector established before this module existed.

## Design difference: which LDAP client?

| | PSOpenAD | IdEntity |
|---|---|---|
| LDAP transport | its own managed client (TCP + SslStream + BER), built because .NET's Unix `System.DirectoryServices.Protocols` has hard limitations | `System.DirectoryServices.Protocols` (S.D.S.P), the implementation that ships with PowerShell 7 on every platform |
| Why | full control: client certificates, TLS callbacks, StartTLS, raw protocol access on macOS/Linux | zero extra binary dependencies, first-party library, automatic SSPI/GSSAPI negotiation paths |

The trade-off is explicit: PSOpenAD buys cross-platform capability that
S.D.S.P does not expose (Unix StartTLS, certificate callbacks at all on Unix
— both verified absent by reflection against .NET 10 / pwsh 7.5 during
IdEntity's build); IdEntity accepts those limitations (documented in
docs/AUTH-MATRIX.md) in exchange for never shipping its own LDAP
implementation. On Windows both projects use the same S.D.S.P stack, and
IdEntity's custom-CA validation is a real `VerifyServerCertificateCallback`
that checks the chain against the given CA and the server hostname
(see docs/AUTH-MATRIX.md note C).

## Feature comparison (AD half)

| Capability | PSOpenAD | IdEntity |
|---|---|---|
| Read users / groups / computers | ✅ | ✅ |
| Paged search | ✅ | ✅ (`PageResultRequestControl`) |
| Kerberos (Negotiate) on Unix | ✅ own GSSAPI + Kerberos.NET paths, mature | ✅ via S.D.S.P system-GSSAPI (see AUTH-MATRIX note K) |
| StartTLS on macOS/Linux | ✅ (own client) | ❌ (S.D.S.P limitation) |
| Custom CA / cert-callback on Unix | ✅ (own client) | ❌ system trust store only |
| Create objects (users, groups, OUs, computers) | ➖ limited (v0.7 added group-member writes) | ✅ full |
| Set / modify attributes | ➖ limited | ✅ full (`-Add/-Replace/-Remove/-Clear`) |
| Password reset (`unicodePwd`) | ➖ | ✅ (KB269190 rule, admin reset + self-change) |
| Enable / disable / unlock accounts | ➖ | ✅ (read-modify-write UAC) |
| Move / rename | ❌ | ✅ (`ModifyDNRequest`) |
| Tree-delete (recursive OU removal) | ❌ | ✅ (control 1.2.840.113556.1.4.805) |
| >1500-member groups (ranged retrieval) | ✅ | ✅ (`member;range=` walking) |
| Recursive group membership | ➖ | ✅ (matching rule 1.2.840.113556.1.4.1941) |
| Credential validation | ✅ | ✅ `Test-AdCredential` |

## Feature comparison (Entra ID half)

| Capability | PSOpenAD | IdEntity |
|---|---|---|
| Entra ID (Graph) cmdlets | ❌ | ✅ 12 cmdlets + `Connect-IdEntityEntra` (Graph SDK primary; `Microsoft.Entra` alternative via `-UseEntraModule` — the `Microsoft.Entra` meta-module whose cmdlets live in `Microsoft.Entra.*` submodules; both backends work with submodule-only installs) |
| Hybrid on-prem + Entra object view | ❌ | ✅ `Get-AdHybridUser` |

## Choosing

- **Read-mostly, need Unix StartTLS or client certs on macOS:** use PSOpenAD.
- **Full-CRUD administration, password resets, or Entra hybrid workflows from
  any OS:** use IdEntity (LDAPS everywhere covers the TLS matrix).
- **Both:** they coexist fine; neither exports the other's cmdlet names
  (PSOpenAD uses the `OpenAD` noun prefix).
