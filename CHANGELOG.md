# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.1.0] - Unreleased

Initial release: complete cross-platform AD (LDAP) CRUD plus the Entra ID
(Graph) layer, documentation set, CI, and integration harness.

### Added

- **Session layer**: `Connect-AdDirectory` (TLS-first: Auto/Ldaps/StartTls/None,
  with Auto = LDAPS-only on macOS/Linux because the .NET Unix
  `System.DirectoryServices.Protocols` exposes no public
  `StartTransportLayerSecurity`; Basic/Negotiate/Anonymous/client-certificate
  authentication; a plaintext simple bind is refused without an explicit
  `-AllowUnencrypted` acknowledgement), DNS SRV-based DC auto-discovery
  (`_ldap._tcp.dc._msdcs.<domain>`, implemented as a pure .NET UDP client
  with full RFC 1035 wire parsing), a pooled session table with automatic
  reconnect on server-unavailable (0x51), and
  `Get-AdDirectorySession` / `Disconnect-AdDirectory`.
- **AD read cmdlets** (require an active `Connect-AdDirectory` session):
  - `Get-AdRootDSE` — decoded rootDSE (naming contexts, supported SASL
    mechanisms, DC functionality level, ...).
  - `Get-AdUser`, `Get-AdGroup`, `Get-AdComputer`, `Get-AdOrganizationalUnit`,
    `Get-AdObject` — by `-Identity` (sAMAccountName/name, DN, GUID, SID) or
    `-Filter` (RSAT-style) / `-LdapFilter`, with paged searches
    (`PageResultRequestControl`), `-ResultSetSize`, `-SearchBase`/`-Scope`,
    comma-separated `-Properties`, and classic-AD-style output objects
    (computed `Enabled`, `LockedOut`, `GroupCategory`, `GroupScope`).
  - `Get-AdGroupMember` — direct members with full ranged retrieval for
    >1500-member groups (`member;range=` chunks); `-Recursive` uses the
    LDAP_MATCHING_RULE_TRANSITIVE_EVAL matching rule (1.2.840.113556.1.4.1941)
    and flattens nested groups.
  - `Search-AdDirectory` — generic paged LDAP search with decoded output.
  - `Test-AdCredential` — fresh-bind validation (invalid credentials return
    `$false`; infrastructure failures throw).
- **AD write cmdlets** (full CRUD; all with `-WhatIf`/`-Confirm`):
  - `New-AdUser` (passwordless creation = disabled account per AD rules;
    with `-AccountPassword` = enabled + quoted UTF-16LE `unicodePwd`),
    `New-AdGroup` (groupType computed from -GroupScope/-GroupCategory),
    `New-AdOrganizationalUnit`, `New-AdComputer` (`$`-suffixed
    sAMAccountName, UAC 4096, derived dNSHostName).
  - `Set-AdUser` / `Set-AdGroup` / `Set-AdObject` with the RSAT
    `-Add/-Replace/-Remove/-Clear` attribute operations plus convenience
    parameters; `Set-AdGroup` recomputes groupType read-modify-write.
  - `Set-AdAccountPassword` — the KB269190 `unicodePwd` rule: UTF-16LE bytes
    of the password wrapped in literal double quotes; admin reset = single
    Replace, self-change (`-Old`) = Delete+Add pair; cleartext simple-bind
    sessions are refused up front.
  - `Enable-AdAccount` / `Disable-AdAccount` (read-modify-write of the
    ACCOUNTDISABLE bit — never clobbers unrelated flags) and
    `Unlock-AdAccount` (lockoutTime = 0).
  - `Add-AdGroupMember` / `Remove-AdGroupMember` (identities resolved to
    DNs, single member modification per call).
  - `Move-AdObject` (ModifyDNRequest reparent) / `Rename-AdObject`
    (RDN-preserving rename, DeleteOldRdn).
  - `Remove-AdUser/Group/Computer/Object/OrganizationalUnit`; the OU and
    Object variants use the AD tree-delete control
    (1.2.840.113556.1.4.805) with `-Recursive`/`-TreeDelete`.
- **Entra ID layer**: `Connect-IdEntityEntra` (Microsoft.Graph primary /
  `Microsoft.Entra` alternative via `-UseEntraModule`; delegated, device
  code, and app-only certificate/secret flows; national clouds), plus
  `Get/New/Set/Remove-EntraUser`, `Get/New/Remove-EntraGroup`,
  `Add/Remove-EntraGroupMember`, `Get-EntraServicePrincipal`,
  `Set-EntraUserPassword`, `Get-EntraSignInLog`, and the hybrid bridge
  `Get-AdHybridUser` (matches on `onPremisesSecurityIdentifier`, falls back
  to UPN, degrades to AD-only with a warning). Backends are optional and
  lazily detected with an interactive install offer; the execution seam
  translates `-Mg` → `-Entra` command names and adaptively filters the
  parameter splat against the loaded SDK's real parameter surface.
- **Core plumbing**: request executor with automatic 0x51 reconnect,
  default naming-context discovery with per-session caching, generalized-time
  and attribute-value decoding (SID/GUID/FILETIME/integers/UTF-8 heuristics),
  classic-cmdlet table formatting (`IdEntity.Formats.ps1xml`), error model
  (`IdEntityLdapException` with raw wire codes, `IdEntityGraphException`),
  pure converters (binary SID ↔ SDDL, objectGuid, FILETIME, UAC flags decoder,
  RFC 4515 escaper), and the RSAT-style `-Filter` parser (bitwise
  userAccountControl matching rules included).
- **Documentation set**: `docs/AUTH-MATRIX.md` (every auth × TLS × platform
  combination, grounded in reflection probes of .NET 10 / pwsh 7.5),
  `docs/MIGRATION.md` (RSAT `ActiveDirectory` + retired `AzureAD`/`MSOnline`
  mapping tables), `docs/COMPARISON.md` (vs PSOpenAD, with credit to
  jborean93's prior art), `docs/entra-scopes.md` (least-privilege Graph
  scopes per cmdlet), `docs/macOS-kerberos-setup.md`, and a README with the
  six quickstarts (macOS+Kerberos, LDAPS simple bind, client-cert, anonymous,
  Entra interactive, Entra app-only).
- **CI + harness**: GitHub Actions 3-OS test matrix (unit tests, ScriptAnalyzer
  gate, build + import-speed smoke), PSGallery publish workflow on `v*` tags,
  and a Samba AD DC docker-compose harness for the gated integration suite
  (`tests/Integration/`).
- **Standards conformance suite** (`tests/Unit/Standards.Tests.ps1`),
  grounded in Microsoft Learn and PoshCode guidance: approved verbs for
  every cmdlet, comment-based help with a synopsis AND example for every
  exported command, explicit `FunctionsToExport` (no wildcards - per
  Microsoft's module-authoring performance guidance) with a drift guard
  against the `Public/` source basenames, explicit empty
  `CmdletsToExport`/`AliasesToExport`, `Test-ModuleManifest` validation,
  and the Gallery-required metadata fields.
- **Full parameter documentation**: every one of the 236 declared
  parameters across the 46 exported cmdlets carries a `.PARAMETER` entry
  (RSAT semantics for AD, Graph semantics for Entra, session/TLS/auth
  parameters documented per cmdlet). Help blocks live INSIDE the function
  body - a file opening with `#Requires` breaks Get-Help association for
  a before-function comment block, silently rendering metadata-only
  help. Two new standards tests pin this: one asserts every declared
  parameter is documented, one asserts Get-Help actually attaches the
  descriptions (regression guard for the placement quirk).
- **Repo hygiene**: `.editorconfig` (PoshCode layout rules) and
  `.gitattributes` (LF normalization for identical files across the
  macOS/Linux/Windows CI matrix).

### Notable platform findings baked into the implementation

- The .NET Unix `ResultCode` enum carries **sequential indices instead of
  RFC 4511 wire codes** (e.g. `Unavailable = 28`, not 52) — all error
  mapping uses the raw `LdapException.ErrorCode`.
- Integer-syntax AD values arrive on the wire as **decimal strings**, not
  binary FILETIMEs; the decoder normalizes accordingly.
- On Unix, `LdapSessionOptions` allows only `ProtocolVersion`,
  `ReferralChasing`, and `SecureSocketLayer` to be set pre-connect —
  `VerifyServerCertificate` / `TrustedCertificatesDirectory` throw 0x51, so
  custom CA validation on macOS/Linux must go through the system trust
  store (documented in AUTH-MATRIX.md).

[Unreleased]: https://github.com/PSingletary/identity/compare/v0.1.0...HEAD
[0.1.0]: https://github.com/PSingletary/identity/releases/tag/v0.1.0
