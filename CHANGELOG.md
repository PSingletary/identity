# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.1.0] - Unreleased

### Added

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

[Unreleased]: https://github.com/PROJECT_OWNER/identity/compare/v0.1.0...HEAD
[0.1.0]: https://github.com/PROJECT_OWNER/identity/releases/tag/v0.1.0
