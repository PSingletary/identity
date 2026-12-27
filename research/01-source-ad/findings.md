# findings.md — AD stream, top-level findings for the implementer

Condensed from SA-1 (sharp-edged attributes), SA-2 (RSAT parity), SA-3 (ADSI archaeology)
and SA-4 (existing-artifact audit). Each item is a rule the implementation or the docs must
follow, with a citation URL that was fetched HTTP 200 in this stream (full evidence and verbatim
quotes in `corpus.json`, `ad-attributes.md`, `rsat-parity.md`, `adsi-archaeology.md`,
`discrepancies.md`). Quotes are verbatim from the cited page.

1. **A password write (`unicodePwd`) is legal only on a confidential channel — and the channel is
   the server's check, not the module's.** "the DC also permits modification of the unicodePwd
   attribute on a connection protected by 128-bit (or better) Simple Authentication and Security
   Layer (SASL)-layer encryption instead of SSL/TLS" (MS-ADTS 3.1.1.3.1.5.1,
   https://learn.microsoft.com/en-us/openspecs/windows_protocols/ms-adts/6e803168-f140-4d23-b2d3-c3a8ab5917d2).
   `Set-AdAccountPassword` must refuse plaintext simple-bind sessions before touching the wire.

2. **Change vs. reset is Delete+Add vs. Replace, with different rights.** "If the Modify request
   contains a delete operation containing a value Vdel for unicodePwd followed by an add
   operation containing a value Vadd for unicodePwd, the server considers the request to be a
   request to change the password"; "a single replace operation ... administrative reset"
   (same MS-ADTS page). These two branches drive `-OldPassword` (self-change) vs `-Reset`
   (admin). Also: the change branch needs "User-Change-Password" on self; the reset needs
   "User-Force-Change-Password".

3. **`New-ADUser`'s enabling rule is the opposite of what MIGRATION.md says.** "User password is
   specified: Password is set and the account is disabled unless it is requested to be enabled."
   and "user accounts will never be enabled unless a valid password is set or
   **PasswordNotRequired** is set to `$true`."
   (https://learn.microsoft.com/en-us/powershell/module/activedirectory/new-aduser).
   `New-AdUser` must default to disabled unless `-Enabled` is given, and `-AccountPassword`
   must not imply Enabled. Fix MIGRATION.md:17.

4. **Never "set the flag": read-modify-write `userAccountControl` bits.** 0x0002 ACCOUNTDISABLE
   and the rest of the bit table are quoted in `ad-attributes.md` §1 from
   https://learn.microsoft.com/en-us/troubleshoot/windows-server/active-directory/useraccountcontrol-manipulate-account-properties.
   Two Microsoft pages name the same flag differently (`DONT_EXPIRE_PASSWORD` vs
   `DONT_EXPIRE_PASSWD`) — recorded as `conflict: true` in `corpus.json`; write bit values, not names.
   The bitwise filter form `userAccountControl:1.2.840.113556.1.4.803:=2` is the documented
   matching-rule OID (same page family; quoted in `ad-attributes.md`).

5. **Recursive group membership: matching rule 1.2.840.113556.1.4.1941, and RSAT's `-Recursive`
   means "leaf members".** RSAT: "If the Recursive parameter is specified, the cmdlet gets all
   members in the hierarchy of the group that do not contain child objects."
   (https://learn.microsoft.com/en-us/powershell/module/activedirectory/get-adgroupmember).
   The matching rule filter `(memberOf:1.2.840.113556.1.4.1941:=<DN>)` is quoted in
   `ad-attributes.md`. `Get-AdGroupMember -Recursive` should return principal objects, not
   group objects, and must work across a >1500-member `member` attribute.

6. **Ranged retrieval and paging are two different mechanisms; both are required.**
   `member;range=<low>-<high>` on the attribute name walks an attribute larger than the server
   range limit; the 1500-value limit is documented for Windows Server 2003
   (`ad-attributes.md` §12). Paged results are a separate LDAP control
   `1.2.840.113556.1.4.319` (same section). Do not let a 1500+ member group fail silently.

7. **TLS: 636 (LDAPS) vs. 389+STARTTLS, and what LDAP signing does not do.** "LDAPS
   communication occurs over port TCP 636. LDAPS communication to a global catalog server occurs
   over TCP 3269." (SA-1, `ad-attributes.md` §14). "LDAP signing doesn't protect simple binds. The
   LDAP protocol layer doesn't protect simple-bind credentials, so use TLS to protect them in
   transit." (https://learn.microsoft.com/en-us/windows-server/identity/ad-ds/ldap-signing).
   A plaintext simple bind is the one thing the module must refuse (README's "TLS-first" claim).

8. **Windows Server 2025 DCs reject unencrypted simple binds by default (because signing is required
   by default).** "Windows Server 2025 or later requires LDAP signing by default for new Active
   Directory deployments." + "When you enforce LDAP signing on a domain controller, it rejects
   SASL LDAP binds that don't request signing and rejects simple binds over unencrypted
   connections." (ldap-signing page). On Windows Server 2022 and earlier, signing is not
   required by default — a plaintext simple bind is both a security bug and a behaviour that
   will surprise the operator on 2025.

9. **Deletion has three layers: tree-delete control, Recycle Bin, tombstone.** The tree-delete
   control is `LDAP_SERVER_TREE_DELETE_OID / 1.2.840.113556.1.4.805` (MS-ADTS LDAP extended
   controls, `ad-attributes.md` §13); `Remove-AdOrganizationalUnit -Recursive` is the documented
   RSAT shape ("If the object you want to remove has child objects, you must specify the Recursive
   parameter.", https://learn.microsoft.com/en-us/powershell/module/activedirectory/remove-adorganizationalunit).
   The default tombstone lifetime is quoted **differently** on two Microsoft pages (60 days vs
   180 days) — recorded as `conflict: true`; publish no single default without saying
   "configurable".

10. **`lockoutTime` is not a boolean: 0 means "not locked out" and the value resets only on a
    successful logon.** "A value of zero means that the account is not currently locked out." and
    "This attribute value is only reset when the account is logged onto successfully."
    (https://learn.microsoft.com/en-us/windows/win32/adschema/a-lockouttime). `Unlock-AdAccount`
    writes `lockoutTime = 0`; a "is this account locked" display must add Lockout-Duration to the
    stamp, not just test for non-zero.

11. **The DC-locator record is `_ldap._tcp.dc._msdcs.<NC name>`.** "To locate domain controller (DC)
    hosting NC N, the client machine issues a DNS query for the SRV record
    \_ldap.\_tcp.dc.\_msdcs.N, constructed from the NC name (N)."
    (https://learn.microsoft.com/en-us/openspecs/windows_protocols/ms-adts/7fcdce70-5205-44d6-9c3a-260e616a2f04).
    `Connect-AdDirectory -Domain` discovery should query exactly that name; the page names the
    record, not the transport details MIGRATION.md attributes to it.

12. **ADSI is COM and Windows-only: the modern module must never grow an ADSI-shaped surface.**
    "Active Directory Service Interfaces (ADSI) is a set of COM interfaces" and "client
    applications using ADSI may be written and run on Windows"
    (https://learn.microsoft.com/en-us/windows/win32/adsi/active-directory-service-interfaces-adsi).
    No fetched Microsoft page calls ADSI deprecated — say "COM, Windows-only", not "deprecated".
    `[ADSISearcher]` examples from the archived blog (2005-2011) are all on the ADSI stack:
    System.DirectoryServices "use[s] the Active Directory Services Interfaces (ADSI) technology"
    (https://learn.microsoft.com/en-us/dotnet/api/system.directoryservices).

13. **The replacement is `System.DirectoryServices.Protocols` (`LdapConnection`), and that is the
    stack IdEntity already uses.** "Provides the methods defined in the Lightweight Directory
    Access Protocol (LDAP) version 3 (V3) and Directory Services Markup Language (DSML) version
    2.0 (V2) standards."
    (https://learn.microsoft.com/en-us/dotnet/api/system.directoryservices.protocols).
    Do not claim the namespace docs say it is cross-platform — they do not; that is a runtime fact.

14. **RSAT parity baseline: 151 cmdlets enumerated from the live index; IdEntity covers 28 by name,
    123 are `MISSING`.** TOC: https://learn.microsoft.com/en-us/powershell/module/activedirectory/
    (full table in `rsat-parity.md`). Every one of the 28 covered cmdlets has a verified parameter
    contract from its own page. The 123 non-covered cmdlets (domain/forest, replication, FGPP,
    claims, service accounts, trusts, AuthenticationPolicy) stay synopsis-only by decision.

15. **The highest-value missing cmdlets are the domain/password-policy/domain-controller reads and
    the general object writers.** `Get-ADDomainController`, `Get-ADDefaultDomainPasswordPolicy`,
    `Get-ADDomain`, `Get-ADForest`, `New-ADObject`, `Set-ADComputer`, `Restore-ADObject` are in the
    RSAT TOC and absent from IdEntity; their parameter contracts were not page-verified (scope
    decision), but `Get-ADDomainController`/`Get-ADRootDSE` are the natural discovery surface.

16. **Parameter parity: RSAT's password cmdlet uses `-NewPassword` / `-OldPassword` / `-Reset`, not
    `-New` / `-Old`.** Quoted from the Set-ADAccountPassword page in `rsat-parity.md`
    (https://learn.microsoft.com/en-us/powershell/module/activedirectory/set-adaccountpassword).
    docs/MIGRATION.md describes the IdEntity names in the parity table; either add aliases
    (`[Alias('New','Old')]`) or row the difference explicitly — do not present it as "same".

17. **The documented RSAT surface for group creation is `-GroupScope` / `-GroupCategory`; Microsoft's
    New-ADGroup prose mentions a "-GroupType parameter" that does not exist.**
    https://learn.microsoft.com/en-us/powershell/module/activedirectory/new-adgroup — implement
    only what the syntax block has (rsat-parity.md doc-defect note).

18. **`Search` is a verb with a definition that does not match RSAT's `Search-ADAccount` usage, and
    IdEntity's `Search-AdDirectory` is its own name.** The approved-verbs page defines Search as
    "Creates a reference to a resource in a container."
    (https://learn.microsoft.com/en-us/powershell/scripting/developer/cmdlet/approved-verbs-for-windows-powershell-commands),
    while RSAT's Search-ADAccount "retrieves one or more user, computer, or service accounts that
    meet the criteria specified by the parameters."
    (https://learn.microsoft.com/en-us/powershell/module/activedirectory/search-adaccount). Note
    RSAT's Search-ADAccount has no `-Filter` — it selects by status switches, so
    `Search-AdDirectory -LdapFilter` is not a drop-in replacement.

19. **Sessions: Connect-*/Disconnect-* is IdEntity's own convention, not an RSAT pattern; the prior
    art for a session model is PSOpenAD's.** RSAT has no Connect-/Disconnect- cmdlet in its 151;
    every RSAT cmdlet takes `-Server/-Credential/-AuthType` per call. PSOpenAD ships
    `New-OpenADSession`, `Get-OpenADSession`, `Remove-OpenADSession`, `New-OpenADSessionOption`
    (https://github.com/jborean93/PSOpenAD/tree/main/docs/en-US). The verbs are approved; keep the
    session model, but stop implying Microsoft prescribes it.

20. **The AzureAD / MSOnline retirement dates in MIGRATION.md are wrong.** "As of May 30, 2025,
    MSOnline is retired." (https://learn.microsoft.com/en-us/powershell/azure/active-directory/migration-faq);
    "AzureAD PowerShell will no longer be supported after March 30, 2025, but its retirement will
    happen in early July 2025."
    (https://learn.microsoft.com/en-us/entra/fundamentals/whats-new-archive). Fix the two
    headings (MIGRATION.md:39 and :56).

21. **COMPARISON.md's PSOpenAD column is stale and must be corrected before it is used as a
    selling point.** PSOpenAD's changelog: v0.5.0 (2024-03-21) added `Move-OpenADObject`
    ("Moves an AD object to another container"), `Rename-OpenADObject` ("Changes the name of an AD
    object") and `Set-OpenADObject` ("Sets existing AD objects"); v0.7.0 (2026-08-27) added
    `Add-OpenADGroupMember` / `Remove-OpenADGroupMember`
    (https://raw.githubusercontent.com/jborean93/PSOpenAD/main/CHANGELOG.md). The 21-cmdlet docs
    listing has no credential-validation or password cmdlet, so "Credential validation ✅" for
    PSOpenAD is unsupported. PSOpenAD is MIT, C#, commit
    68d308645f6971f4f5aa0edbfcb204114ef191f9 (https://api.github.com/repos/jborean93/PSOpenAD).

22. **AUTH-MATRIX.md is a runtime-observation document; label it as such.** None of the matrix
    cells, Notes C (`.NET does not allow setting the certificate-validation callback ... before the
    connection exists`), S (Unix StartTLS absent), E, K are backed by any fetched page — they are
    "verified by reflection" on the author's machine. That is defensible, but a docs claim in a
    cited-evidence stream must carry the word "runtime observation", not a URL it does not have.
    The underlying TLS rules it rests on ARE cited (finding 7-8).
