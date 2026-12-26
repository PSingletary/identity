# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.1.0] - Unreleased

### Added

- **AD read cmdlets** (require an active `Connect-AdDirectory` session):
  - `Get-AdRootDSE` - decoded rootDSE (naming contexts, supported SASL
    mechanisms, DC functionality level, ...).
  - `Get-AdUser`, `Get-AdGroup`, `Get-AdComputer`, `Get-AdOrganizationalUnit`,
    `Get-AdObject` - by `-Identity` (sAMAccountName/name, DN, GUID, SID) or
    `-Filter` (RSAT-style) / `-LdapFilter`, with paged searches
    (`PageResultRequestControl`), `-ResultSetSize`, `-SearchBase`/`-Scope`,
    comma-separated `-Properties`, and classic-AD-style output objects
    (computed `Enabled`, `LockedOut`, `GroupCategory`, `GroupScope`).
  - `Get-AdGroupMember` - direct members with full ranged retrieval for
    >1500-member groups (`member;range=` chunks); `-Recursive` uses the
    LDAP_MATCHING_RULE_TRANSITIVE_EVAL matching rule (1.2.840.113556.1.4.1941)
    and flattens nested groups.
  - `Search-AdDirectory` - generic paged LDAP search with decoded output.
  - `Test-AdCredential` - fresh-bind validation (invalid credentials return
    `$false`; infrastructure failures throw).
- LDAP transport core: request executor with automatic reconnect on
  server-unavailable (0x51) using the stored session parameters, default
  naming-context discovery with per-session caching, generalized-time and
  attribute-value decoding (SID/GUID/FILETIME/integers/UTF-8 heuristics),
  and classic-cmdlet table formatting (`IdEntity.Formats.ps1xml`).
- Notable platform findings baked into the implementation: the .NET Unix
  `ResultCode` enum carries sequential indices instead of RFC 4511 wire
  codes (all error mapping uses the raw `LdapException.ErrorCode`), and
  integer-syntax AD values arrive as decimal strings, not binary FILETIMEs.

- Project scaffold: `src/` module layout (`Public/`, `Private/`), MIT `LICENSE`,
  `build.ps1` (single-file module composer, ModuleBuilder-equivalent), Pester 5
  unit-test harness, and CI-ready test runner (`tests/run-tests.ps1`).
- Error model: `IdEntityLdapException` (wraps LDAP `ResultCode` + server + DN)
  and `IdEntityGraphException` (wraps Graph HTTP status / request id), plus the
  `ConvertTo-IdEntityErrorRecord` helper used by all cmdlets.
- Pure converters (unit-tested, domain-independent):
  - `ConvertFrom-AdSecurityIdentifier` / `ConvertTo-AdSecurityIdentifierBinary`
    (binary SID <-> SDDL string, per [MS-DTYP] encoding).
  - `ConvertFrom-AdObjectGuid` (16 raw bytes -> `System.Guid`).
  - `ConvertFrom-AdFileTime` / `ConvertTo-AdFileTime` (Windows FILETIME <->
    `DateTimeOffset`, with 0 / `Int64.MaxValue` "never" sentinel handling).
  - `Get-AdUserAccountControlFlags` (int -> decoded `[Flags]` enum
    `IdEntityUserAccountControl`, matching RSAT ActiveDirectory semantics).
  - `ConvertTo-IdEntityLdapEscapedString` (RFC 4515 escaping, optional
    wildcard preservation for `-like` patterns).
- RSAT-style `-Filter` parser (`ConvertTo-IdEntityLdapFilter`): supports
  `-eq/-ne/-like/-notlike/-gt/-ge/-lt/-le`, `-and/-or/-not`, parentheses,
  `$true/$false/$null` and DateTime values; maps RSAT ActiveDirectory property
  vocabulary (Name, Surname, Enabled, LockedOut, PasswordNeverExpires,
  LastLogonDate, ...) to LDAP attributes including bitwise
  `userAccountControl` tests (`1.2.840.113556.1.4.803` matching rule).

- **AD write cmdlets** (full CRUD; all with `-WhatIf`/`-Confirm`):
  - `New-AdUser` (passwordless creation = disabled account per AD rules;
    with `-AccountPassword` = enabled + quoted UTF-16LE `unicodePwd`),
    `New-AdGroup` (groupType computed from -GroupScope/-GroupCategory),
    `New-AdOrganizationalUnit`, `New-AdComputer` (`$`-suffixed
    sAMAccountName, UAC 4096, derived dNSHostName).
  - `Set-AdUser` / `Set-AdGroup` / `Set-AdObject` with the RSAT
    `-Add/-Replace/-Remove/-Clear` attribute operations plus convenience
    parameters; `Set-AdGroup` recomputes groupType read-modify-write.
  - `Set-AdAccountPassword` - the KB269190 `unicodePwd` rule: UTF-16LE bytes
    of the password wrapped in literal double quotes; admin reset = single
    Replace, self-change (`-Old`) = Delete+Add pair; cleartext simple-bind
    sessions are refused up front.
  - `Enable-AdAccount` / `Disable-AdAccount` (read-modify-write of the
    ACCOUNTDISABLE bit - never clobbers unrelated flags) and
    `Unlock-AdAccount` (lockoutTime = 0).
  - `Add-AdGroupMember` / `Remove-AdGroupMember` (identities resolved to
    DNs, single member modification per call).
  - `Move-AdObject` (ModifyDNRequest reparent) / `Rename-AdObject`
    (RDN-preserving rename, DeleteOldRdn).
  - `Remove-AdUser/Group/Computer/Object/OrganizationalUnit`; the OU and
    Object variants use the AD tree-delete control
    (1.2.840.113556.1.4.805) with `-Recursive`/`-TreeDelete`.

[Unreleased]: https://github.com/patricksingletary/identity/compare/v0.1.0...HEAD
[0.1.0]: https://github.com/patricksingletary/identity/releases/tag/v0.1.0
