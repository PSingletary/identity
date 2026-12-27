# discrepancies.md — IdEntity docs vs. the live, cited sources

Stream AD, leg SA-4 (Existing-Artifact-Audit, plan brief F). Audited:
`README.md`, `docs/MIGRATION.md`, `docs/COMPARISON.md`, `docs/AUTH-MATRIX.md`.
Every claim is quoted with `file:line`. Every evidence string is a verbatim quote
already in `corpus.json` (fetched HTTP 200; tier in the URL list at the end).
Verdicts: **verified** = a cited live page says it; **not-verifiable** = no cited
page says it (implementation/runtime claim, or simply not fetched); **wrong** = a
cited live page contradicts it.

Rule for the implementer: anything marked *wrong* is a documentation defect that
must be fixed in the docs (or the behaviour changed to match the doc); anything
*not-verifiable* is a claim with no source behind it yet — see §4 (claims with no
live source) and `unverified_claims.md`.

## 1. Claim table

| ID | Source | Claim (quoted) | Verdict | Evidence (verbatim quote + URL) |
|---|---|---|---|---|
| D1 | README.md:7-8 | "On-prem AD is accessed with `System.DirectoryServices.Protocols` (`LdapConnection`)" | verified | "Provides the methods defined in the Lightweight Directory Access Protocol (LDAP) version 3 (V3) and Directory Services Markup Language (DSML) version 2.0 (V2) standards." + "creates a TCP/IP or UDP LDAP connection to Microsoft Active Directory Domain Services or an LDAP server." — https://learn.microsoft.com/en-us/dotnet/api/system.directoryservices.protocols |
| D2 | README.md:8-9 | "`LdapConnection`), which ships with PowerShell 7 on every platform" | not-verifiable | The S.D.S.P namespace page states the LDAP v3/DSML scope and nothing about supported operating systems; no fetched page states the OS matrix. See unverified_claims.md #16 |
| D3 | README.md:7 | "No RSAT, no ADSI, no Windows-only APIs." | not-verifiable | Design claim about the code (no code audit this leg). The contrast is documented: ADSI "is a set of COM interfaces" and "client applications using ADSI may be written and run on Windows." — https://learn.microsoft.com/en-us/windows/win32/adsi/active-directory-service-interfaces-adsi |
| D4 | README.md:10-11 | "Simple binds that would send plaintext passwords are refused unless you pass an explicit `-AllowUnencrypted` acknowledgement." | not-verifiable | Module behaviour (no doc source expected). Underlying risk verified: "LDAP signing doesn't protect simple binds. The LDAP protocol layer doesn't protect simple-bind credentials, so use TLS to protect them in transit." — https://learn.microsoft.com/en-us/windows-server/identity/ad-ds/ldap-signing |
| D5 | README.md:12-13 | "password reset (`unicodePwd` over LDAPS / Kerberos-sealed connections)" | verified | "the DC also permits modification of the unicodePwd attribute on a connection protected by 128-bit (or better) Simple Authentication and Security Layer (SASL)-layer encryption instead of SSL/TLS" — MS-ADTS 3.1.1.3.1.5.1 (ad-attributes.md §2) |
| D6 | README.md:13-14 | "group membership with ranged retrieval for >1500-member groups" | verified | "range=<low>-<high>" on the attribute name + Windows Server 2003 limit 1500 (SA-1: MS-ADTS range retrieval; see ad-attributes.md §12) |
| D7 | README.md:14 | "OU tree deletes" | verified | control OID in corpus: "LDAP_SERVER_TREE_DELETE_OID / 1.2.840.113556.1.4.805" (MS-ADTS LDAP extended controls; ad-attributes.md §13) |
| D8 | README.md:14 | "move / rename" | verified | RSAT semantics are documented: "The Move-ADObject cmdlet moves an object or a container of objects from one container to another or from one domain to another within the same forest." — https://learn.microsoft.com/en-us/powershell/module/activedirectory/move-adobject |
| D9 | README.md:15 | "full create/update/delete for Entra ID users and groups through Microsoft Graph" | not-verifiable | Entra half is out of the AD stream's scope (stream entra). Nothing fetched here addresses Graph. |
| D10 | README.md:16-18 | "The AD half works fully without `Microsoft.Graph` / `Microsoft.Entra` installed" | not-verifiable | Product/runtime claim; no doc source. |
| D11 | README.md:20 | "Status: 0.1.0 — complete AD CRUD + Entra layer" | not-verifiable | Self-description; see SA-2 `rsat-parity.md` for the measured coverage (33 AD + 13 Entra files in src/Public, 28 RSAT counterparts). |
| D12 | README.md:25 | "PowerShell 7.4+ (developed against 7.6 LTS; macOS, Linux, Windows)" | not-verifiable | Runtime claim. (PSOpenAD raised its own floor to 7.4 in v0.6.0: "Raised minimum PowerShell version to 7.4" — https://raw.githubusercontent.com/jborean93/PSOpenAD/main/CHANGELOG.md) |
| D13 | README.md:26-27 | "LDAPS 636 recommended ... and either a domain credential (simple bind over TLS) or a Kerberos ticket" | verified | "LDAPS communication occurs over port TCP 636. LDAPS communication to a global catalog server occurs over TCP 3269." (SA-1, ad-attributes.md §14); "Microsoft recommends SASL with Kerberos for LDAP authentication." — ldap-signing page |
| D14 | README.md:59-60 | "No password is passed to the module — the existing ticket cache is reused (`KRB5CCNAME` honored)" | not-verifiable | Runtime claim (no doc source). |
| D15 | README.md:71-73 | ".NET does not allow a pre-connect certificate callback on Unix" | not-verifiable | Runtime/reflection claim about S.D.S.P on Unix (same as AUTH-MATRIX Note C). No fetched page states it. |
| D16 | README.md:93 | filter "(`&`(objectClass=computer)(!(userAccountControl:1.2.840.113556.1.4.803:=2)))" | verified | bitwise matching rule "1.2.840.113556.1.4.803" and UAC bit "0x0002 ACCOUNTDISABLE" are quoted verbatim in SA-1 (ad-attributes.md §1/§2, learn.microsoft.com adschema + UAC bit table) |
| D17 | MIGRATION.md:7 | "`-Server <dc>` on every cmdlet" (RSAT) | verified | every fetched RSAT cmdlet page carries `-Server`; e.g. "For Active Directory Lightweight Directory Services (AD LDS) environments, the Partition parameter must be specified except when:" + `-Server` in the syntax block — https://learn.microsoft.com/en-us/powershell/module/activedirectory/unlock-adaccount |
| D18 | MIGRATION.md:8 | "`-Credential` on every cmdlet" (RSAT) | verified | `-Credential <PSCredential>` appears in the syntax block of every fetched RSAT cmdlet page (rsat-parity.md, 28 cmdlets) |
| D19 | MIGRATION.md:7-8 | "Sessions are pooled per server+auth" / "`-Credential` on `Connect-AdDirectory` only" | not-verifiable | Module design. Note: "no Microsoft doc prescribes Connect-*/Disconnect-*" (SA-2; approved-verbs page). PSOpenAD has its own session model (New-/Get-/Remove-OpenADSession, docs listing) — prior art, not a prescription |
| D20 | MIGRATION.md:8 | "`Negotiate` reuses the current Kerberos ticket (`kinit`) on macOS/Linux" | not-verifiable | Runtime/source claim. Backed only indirectly: "The signing process uses Simple Authentication and Security Layer (SASL) protocols, including Kerberos, NTLM, and Digest." — ldap-signing page |
| D21 | MIGRATION.md:9 | "DNS SRV `_ldap._tcp.dc._msdcs.<domain>`, pure .NET UDP" | verified (SRV name) / not-verifiable ("pure .NET UDP") | "To locate domain controller (DC) hosting NC N, the client machine issues a DNS query for the SRV record \_ldap.\_tcp.dc.\_msdcs.N, constructed from the NC name (N)." — https://learn.microsoft.com/en-us/openspecs/windows_protocols/ms-adts/7fcdce70-5205-44d6-9c3a-260e616a2f04 |
| D22 | MIGRATION.md:10 | "`-Properties *` ... also accepts comma-separated strings" | not-verifiable | Syntax detail; RSAT's own `-Properties` is documented on its cmdlet pages ("Specifies the properties..."), the comma form is IdEntity's. |
| D23 | MIGRATION.md:16 | Get-ADUser "same `-Identity` (name/DN/GUID/SID), `-Filter`, `-LdapFilter`, `-Properties`, `-SearchBase`, `-SearchScope`, `-ResultSetSize`" | verified | "You can identify an account by its distinguished name, GUID, security identifier (SID), or Security Accounts Manager (SAM) account name." + the syntax block with `-Filter`, `-LDAPFilter`, `-Properties`, `-SearchBase`, `-SearchScope`, `-ResultSetSize` — https://learn.microsoft.com/en-us/powershell/module/activedirectory/get-aduser |
| D24 | MIGRATION.md:16 | "output object carries the same computed properties (`Enabled`, etc.)" | not-verifiable | No fetched page lists the default output property set of Get-ADUser. |
| D25 | MIGRATION.md:17 | "`-AccountPassword` (SecureString) creates the account enabled; without it the account is created disabled (AD rule)" | **wrong** | New-ADUser `-AccountPassword`: "User password is specified: Password is set and the account is disabled unless it is requested to be enabled." and "In order to ensure that accounts remain secure, user accounts will never be enabled unless a valid password is set or **PasswordNotRequired** is set to `$true`." — https://learn.microsoft.com/en-us/powershell/module/activedirectory/new-aduser |
| D26 | MIGRATION.md:18 | Set-ADUser "same `-Add/-Replace/-Remove/-Clear` hashtable parameters plus convenience parameters" | verified | Set-ADObject (same family): "Property values that are not associated with cmdlet parameters can be modified by using the Add, Replace, Clear, and Remove parameters." — set-adobject page; Set-ADUser syntax block carries the same four (rsat-parity.md) |
| D27 | MIGRATION.md:19 | "`-New` required; add `-Old` for self-change semantics (Delete+Add)" | **wrong** (names) | RSAT's documented parameters are `-NewPassword` and `-OldPassword` (rsat-parity.md, cmdlet:Set-ADAccountPassword). The Delete+Add/Replace split itself is verified: "If the Modify request contains a delete operation containing a value Vdel for unicodePwd followed by an add operation containing a value Vadd for unicodePwd, the server considers the request to be a request to change the password." / "a single replace operation ... administrative reset of the password" — MS-ADTS 3.1.1.3.1.5.1 |
| D28 | MIGRATION.md:19 | "resets require LDAPS or a Kerberos-sealed session" | verified | MS-ADTS 3.1.1.3.1.5.1: 128-bit SSL/TLS, or on Windows Server 2003+ "a connection protected by 128-bit (or better) Simple Authentication and Security Layer (SASL)-layer encryption" |
| D29 | MIGRATION.md:20 | "read-modify-write of the ACCOUNTDISABLE bit; never clobbers other flags" | verified (bit) / not-verifiable (implementation) | "0x0002 ACCOUNTDISABLE" in the UAC bit table — https://learn.microsoft.com/en-us/troubleshoot/windows-server/active-directory/useraccountcontrol-manipulate-account-properties |
| D30 | MIGRATION.md:21 | "`lockoutTime = 0`" | verified | "A value of zero means that the account is not currently locked out." + "attribute value is only reset when the account is logged onto successfully." — https://learn.microsoft.com/en-us/windows/win32/adschema/a-lockouttime |
| D31 | MIGRATION.md:22 | Get-ADGroup "same computed `GroupCategory`/`GroupScope`" | not-verifiable | No fetched page documents the derived properties; groupType's scope/category mapping is quoted in SA-1 (ad-attributes.md §10) |
| D32 | MIGRATION.md:23 | "`-GroupScope` / `-GroupCategory` identical vocabulary" | verified | New-ADGroup syntax has `-GroupScope <ADGroupScope>` and `-GroupCategory <ADGroupCategory>` (rsat-parity.md); the page prose mentions a non-existent "GroupType parameter" (rsat-parity.md doc-defect note) |
| D33 | MIGRATION.md:24 | "`-Recursive` uses the transitive-evaluation matching rule and flattens nested groups" | verified | "If the Recursive parameter is specified, the cmdlet gets all members in the hierarchy of the group that do not contain child objects." — get-adgroupmember page; matching rule "1.2.840.113556.1.4.1941" (SA-1) |
| D34 | MIGRATION.md:24 | "ranged retrieval handles >1500-member groups automatically" | verified | Windows Server 2003 limit "1500" and `member;range=<low>-<high>` (SA-1, ad-attributes.md §12) |
| D35 | MIGRATION.md:25 | "`-Members` accepts identities (name/DN/GUID/SID)" | verified | Add-ADGroupMember `-Members <ADPrincipal[]>`, `-Identity <ADGroup>` (rsat-parity.md); "You cannot pass user, computer, or group objects through the pipeline to this cmdlet." (remove-adgroupmember page) |
| D36 | MIGRATION.md:26,27-30 | Get-ADComputer "same defaults"; Get/New-ADOrganizationalUnit; Get/Set-ADObject "same attribute-operation parameters" | verified (Set-ADObject) / not-verifiable (rest) | "Property values that are not associated with cmdlet parameters can be modified by using the Add, Replace, Clear, and Remove parameters." — set-adobject page |
| D37 | MIGRATION.md:31 | Move-ADObject "`-TargetPath` is the new parent DN" | verified | "The TargetPath parameter must be specified." + "The Move-ADObject cmdlet moves an object or a container of objects from one container to another ..." — move-adobject page |
| D38 | MIGRATION.md:32 | Rename-ADObject "`-NewName` is the RDN value; the CN/OU prefix is preserved" | verified (part) | "The NewName parameter defines the new name for the object and must be specified." — rename-adobject page (the "RDN value" wording is the implementer's; the page does not spell it out) |
| D39 | MIGRATION.md:33 | OU remove: "add `-Recursive` for the tree-delete control (1.2.840.113556.1.4.805)" | verified | "If the object you want to remove has child objects, you must specify the Recursive parameter." — remove-adorganizationalunit page; "LDAP_SERVER_TREE_DELETE_OID / 1.2.840.113556.1.4.805" — MS-ADTS LDAP controls (ad-attributes.md §13) |
| D40 | MIGRATION.md:35 | "`Test-ADServiceAccount` etc. (gMSA) / not implemented" | verified | src/Public has no gMSA cmdlet; RSAT TOC does list Test-ADServiceAccount (rsat-parity.md, 151-row table) |
| D41 | MIGRATION.md:36 | "`Search-ADAccount` — not implemented — use `Search-AdDirectory -LdapFilter` with a UAC bitwise filter, or `Get-AdUser -Filter 'Enabled -eq $false'`" | verified (status switches, no `-Filter`) | RSAT Search-ADAccount has seven status switches and no `-Filter`/`-Identity`: "The Search-ADAccount cmdlet retrieves one or more user, computer, or service accounts that meet the criteria specified by the parameters." — search-adaccount page (rsat-parity.md) |
| D42 | MIGRATION.md:37 | RSAT "`-WhatIf` / `-Confirm` — identical — on every write cmdlet" | verified (Confirm default) | "By default, this cmdlet has the Confirm parameter set, which prompts you to confirm before a removal of the specified object type can occur." — remove-adcomputer page; `-WhatIf` is in the same syntax blocks |
| D43 | MIGRATION.md:39 | "## AzureAD module (retired April 2025)" | **wrong** | "AzureAD PowerShell will no longer be supported after March 30, 2025, but its retirement will happen in early July 2025." — https://learn.microsoft.com/en-us/entra/fundamentals/whats-new-archive (January 2025 entry; page last updated 06/15/2026) |
| D44 | MIGRATION.md:56 | "## MSOnline module (retired July 2025)" | **wrong** | "As of May 30, 2025, MSOnline is retired." — https://learn.microsoft.com/en-us/powershell/azure/active-directory/migration-faq (last updated 06/24/2025); archive: "The retirement for MSOnline PowerShell module starts in early April 2025, and ends in late May 2025." The two dates in MIGRATION.md are effectively swapped |
| D45 | MIGRATION.md:41-54,58-65 | AzureAD/MSOnline → Entra cmdlet mapping (13 rows) | not-verifiable | Neither legacy module's cmdlet TOC was fetched this leg; belongs to the Entra stream. The mapping table is not contradicted. |
| D46 | MIGRATION.md:65 | "`Get-MsolCompanyInformation` / `Get-MgOrganization` (via the Graph SDK)" | not-verifiable | Graph cmdlet existence not fetched (Entra stream). |
| D47 | MIGRATION.md:75-76 | "`Get-AdHybridUser` matches on `onPremisesSecurityIdentifier` (the synced objectSid) first, then `userPrincipalName`" | not-verifiable | Entra/hybrid claim; the property name is an Entra concept — not verified here. |
| D48 | COMPARISON.md:3 | "PSOpenAD by jborean93 (MIT)" | verified | `"spdx_id": "MIT"`, `"default_branch": "main"`, `"pushed_at": "2026-12-15T03:47:33Z"`, latest commit `68d308645f6971f4f5aa0edbfcb204114ef191f9` — https://api.github.com/repos/jborean93/PSOpenAD |
| D49 | COMPARISON.md:10-11 | "mirror patterns PSOpenAD and Maester's AD connector established" | not-verifiable | Neither PSOpenAD's TLS docs nor Maester were fetched. |
| D50 | COMPARISON.md:18 | PSOpenAD LDAP transport: "its own managed client (TCP + SslStream + BER)" | not-verifiable | README says only: "PSOpenAD aims to be a cross-platform PowerShell module alternative to Microsoft's Active Directory module, enhancing AD management with modern capabilities." — https://github.com/jborean93/PSOpenAD |
| D51 | COMPARISON.md:18-19 | IdEntity: "`System.DirectoryServices.Protocols` ... the implementation that ships with PowerShell 7 on every platform" | not-verifiable | same gap as D2 |
| D52 | COMPARISON.md:22-24 | "both verified absent by reflection against .NET 10 / pwsh 7.5" (Unix StartTLS, certificate callbacks) | not-verifiable | Reflection/runtime claim; no doc source. Not contradicted. |
| D53 | COMPARISON.md:33 | PSOpenAD "Paged search ✅"; IdEntity "`PageResultRequestControl`" | verified | "Add pagination search control to search requests to retrieve large datasets back from the domain controller" — PSOpenAD CHANGELOG v0.1.0-preview3; control OID "1.2.840.113556.1.4.319" in SA-1 corpus |
| D54 | COMPARISON.md:34 | PSOpenAD Kerberos: "own GSSAPI + Kerberos.NET paths, mature" | not-verifiable | Only "Improve GSSAPI and Kebreros library loading" (v0.1.0-preview2, CHANGELOG) supports an own GSSAPI path; Kerberos.NET is not shown in anything fetched |
| D55 | COMPARISON.md:35-36 | PSOpenAD "StartTLS on macOS/Linux ✅ (own client)"; "Custom CA / cert-callback on Unix ✅ (own client)" | not-verifiable | Not in the fetched PSOpenAD docs/changelog. |
| D56 | COMPARISON.md:37 | PSOpenAD "Create objects ... ➖ limited (v0.7 added group-member writes)" | verified | "Added `Add-OpenADGroupMember` and `Remove-OpenADGroupMember` to manage AD group members" (v0.7.0, 2026-08-27); "Creates new AD objects" (New-OpenADObject, v0.4.0) — CHANGELOG. Docs list shows no New-OpenADUser/Group/Computer cmdlets — so "limited" holds |
| D57 | COMPARISON.md:38 | PSOpenAD "Set / modify attributes / ➖ limited" | **wrong** | "Sets existing AD objects" — Set-OpenADObject added in v0.5.0 (2024-03-21), CHANGELOG; and docs/en-US/Set-OpenADObject.md exists in the 21-cmdlet docs listing |
| D58 | COMPARISON.md:39 | PSOpenAD "Password reset (`unicodePwd`) / ➖" | verified (no such cmdlet) | the docs/en-US listing has 21 cmdlets, none for passwords; IdEntity's "(KB269190 rule...)" citation is not in corpus (see §4) |
| D59 | COMPARISON.md:40 | PSOpenAD "Enable / disable / unlock accounts / ➖" | verified (no such cmdlet) | docs/en-US has no Enable-/Disable-/Unlock-OpenAD* doc; only Set-OpenADObject could carry it |
| D60 | COMPARISON.md:41 | PSOpenAD "Move / rename / ❌" | **wrong** | "Move-OpenADObject](./docs/en-US/Move-OpenADObject.md): Moves an AD object to another container" and "Rename-OpenADObject ... Changes the name of an AD object" — both added in v0.5.0 (2024-03-21), CHANGELOG; both .md files present in the docs listing |
| D61 | COMPARISON.md:42 | PSOpenAD "Tree-delete (recursive OU removal) / ❌" | not-verifiable | No Remove-OpenADObject doc page fetched; cannot tell whether it exposes LDAP_SERVER_TREE_DELETE_OID |
| D62 | COMPARISON.md:43 | PSOpenAD ">1500-member groups (ranged retrieval) / ✅" | not-verifiable | Not evidenced in the fetched PSOpenAD docs listing or changelog; ranged retrieval is not mentioned |
| D63 | COMPARISON.md:44 | PSOpenAD "Recursive group membership / ➖" | not-verifiable | PSOpenAD does have a dedicated "Get-OpenADPrincipalGroupMembership.md" (docs listing; v0.3.0), so "partial" is not obviously wrong, but recursion is not shown |
| D64 | COMPARISON.md:45 | PSOpenAD "Credential validation / ✅" | **wrong** (no cmdlet supports it) | the 21-cmdlet docs/en-US listing has no Test-/Validate- cmdlet; closest is "Get-OpenADWhoami.md" (docs listing) |
| D65 | COMPARISON.md:51 | "Entra ID (Graph) cmdlets / ❌ (PSOpenAD) / ✅ 12 cmdlets + `Connect-IdEntityEntra`" | not-verifiable | Entra scope (and PSOpenAD has no Entra — consistent with its 21 AD cmdlets). Out of AD stream |
| D66 | COMPARISON.md:60 | "PSOpenAD uses the `OpenAD` noun prefix" | verified | all 21 entries in the docs/en-US listing are `*-OpenAD*` — https://github.com/jborean93/PSOpenAD/tree/main/docs/en-US |
| D67 | COMPARISON.md (omission) | PSOpenAD session model not mentioned | observation | PSOpenAD ships "New-OpenADSession", "Get-OpenADSession", "Remove-OpenADSession", "New-OpenADSessionOption" (docs listing). IdEntity's Connect/Disconnect session model is therefore not unique; COMPARISON.md should acknowledge it |
| D68 | AUTH-MATRIX.md:5-7 | "Grounded in verification against .NET 10 / PowerShell 7.5 on macOS ... and the Windows implementation" | not-verifiable | Runtime/method statement (no doc source; crediting the method is fine, nothing to check against docs) |
| D69 | AUTH-MATRIX.md:20-23 | the whole Auth × TLS × Platform matrix (Basic/None refused; Negotiate macOS/Linux note K; Cert Windows-only) | not-verifiable | Every cell is a runtime observation of S.D.S.P per platform; no fetched page documents these combinations. The TLS facts underneath are verified: LDAPS 636 / GC 3269, STARTTLS on 389, "Sessions on ports 389 or 3268 ... that don't use TLS/SSL for a simple bind: There's no security for these sessions." (SA-1 §14) |
| D70 | AUTH-MATRIX.md:27-29 | ".NET's Unix implementation performs SASL through the system GSSAPI library (Heimdal on macOS; MIT krb5 on most Linux distributions)" | not-verifiable | No fetched page. |
| D71 | AUTH-MATRIX.md:39-52 | Note C — Windows callback/SkipCertificateValidation work; Unix setters fail with "LDAP 0x51" | not-verifiable | Runtime observation (doc-consistent direction only: "StartTLS"/certificate properties are S.D.S.P API surface). |
| D72 | AUTH-MATRIX.md:54-57 | Note S — "The Unix implementation of `System.DirectoryServices.Protocols` has no public `StartTransportLayerSecurity()` method (verified by reflection)" | not-verifiable | Reflection claim; no doc source. |
| D73 | AUTH-MATRIX.md:59 | "mirroring Maester's AD connector behavior" | not-verifiable | Maester not fetched. |
| D74 | AUTH-MATRIX.md:61-65 | Note E — SASL EXTERNAL needs `SessionOptions.QueryClientCertificate`, unusable pre-connect on Unix | not-verifiable | Runtime claim. |
| D75 | AUTH-MATRIX.md:67-70 | "AD itself requires a confidential channel for `unicodePwd` ... Kerberos-sealed (Negotiate) sessions and TLS sessions are both accepted by AD." | verified | MS-ADTS 3.1.1.3.1.5.1: TLS "128-bit (or better) SSL/TLS-encrypted connection"; Windows Server 2003+ also "128-bit (or better) Simple Authentication and Security Layer (SASL)-layer encryption instead of SSL/TLS"; and the password-change vs reset rules |
| D76 | AUTH-MATRIX.md:72-75 | "a simple bind without TLS sends the password in cleartext, and Windows Server 2025+ DCs reject it by default." | verified (with nuance) | "Windows Server 2025 or later requires LDAP signing by default for new Active Directory deployments." + "When you enforce LDAP signing on a domain controller, it rejects SASL LDAP binds that don't request signing and rejects simple binds over unencrypted connections." — https://learn.microsoft.com/en-us/windows-server/identity/ad-ds/ldap-signing. Nuance: rejection follows from the default-required signing policy; an upgraded DC with an explicit non-required policy would not reject (same page: "No server policy set: if no LDAP server signing policy exists, Windows Server 2025 requires LDAP signing by default.") |
| D77 | AUTH-MATRIX.md:76-77 | "Negotiate and Anonymous are never refused on channel-security grounds (Kerberos protects itself; anonymous carries no secret)." | verified (Kerberos part) | "For the strongest security posture, use SASL authentication with Kerberos over TLS and enforce channel binding." (SA-1 ldap-signing page) — note the page DOES recommend TLS on top of Kerberos, so "Kerberos protects itself" is a simplification |
| D78 | AUTH-MATRIX.md:107-109 | "On macOS/Linux, .NET SecureString is plaintext in process memory ... there is no DPAPI" | not-verifiable | Runtime/.NET platform claim; no fetched doc. |

## 2. Carry-overs from SA-1..SA-3, with verdicts

| ID | Item | Verdict | Evidence |
|---|---|---|---|
| C1 | `Set-AdAccountPassword` parameter names `-New` / `-Old` vs RSAT | **wrong** (parity gap) | RSAT: `-NewPassword` / `-OldPassword` (rsat-parity.md, cmdlet:Set-ADAccountPassword; set-adaccountpassword page) |
| C2 | `New-ADGroup` prose on the Microsoft page names a "-GroupType" parameter | doc defect on Microsoft's page (not an IdEntity claim) | syntax block has only `-GroupCategory <ADGroupCategory>`; "Use the -GroupScope/-GroupCategory vocabulary of the syntax block, never -GroupType" (rsat-parity.md) |
| C3 | `Search` verb: approved-verbs defines Search as "Creates a reference to a resource in a container." while RSAT's `Search-ADAccount` is described as "Gets Active Directory user, computer, or service accounts."; IdEntity uses `Search-AdDirectory` | verb-list tension (recorded, not a wrong claim) | approved-verbs page (SA-2, last updated 03/31/2026) + search-adaccount page |
| C4 | Cmdlet-noun casing `Ad` (IdEntity `Get-AdUser`) vs `AD` (RSAT `Get-ADUser`) | style divergence vs RSAT, consistent internally | rsat-parity.md 151-row TOC (all `-AD*`); src/Public file names (all `-Ad*`) |
| C5 | No Microsoft doc prescribes a Connect-*/Disconnect-* pair for AD cmdlets | not-verifiable as a convention (verb list only approves the verbs) | approved-verbs page: Connect/Disconnect are approved and paired; RSAT has no Connect-/Disconnect- cmdlet in its 151; PSOpenAD does ship New-/Get-/Remove-OpenADSession (docs listing) |
| C6 | `SYSTEM.DIRECTORYSERVICES.PROTOCOLS` cross-platform statement | not-verifiable | namespace page gives the LDAP v3/DSML scope only (unverified_claims.md #16) |
| C7 | PSOpenAD "own managed client (TCP + SslStream + BER)" and "Kerberos.NET paths" | not-verifiable | README/CHANGELOG fetched; no such statement |
| C8 | IdEntity `docs/COMPARISON.md` feature table rows about PSOpenAD (D57, D60, D64) | **wrong** | PSOpenAD CHANGELOG v0.5.0 + docs/en-US listing |
| C9 | `docs/VALIDATION.md`: "46 exported cmdlets (32 AD + 14 Entra)" | **wrong** (count) | src/Public measured 33 AD + 13 Entra (SA-2, rsat-parity.md) |

## 3. Summary of verdicts

Machine-counted over the tables above (script output, 2026-12-27):

| Verdict | Count | Rows |
|---|---|---|
| verified | 35 | D1, D5, D6, D7, D8, D13, D16, D17, D18, D21, D23, D26, D28, D29, D30, D32, D33, D34, D35, D36, D37, D38, D39, D40, D41, D42, D48, D53, D56, D58, D59, D66, D75, D76, D77 |
| not-verifiable | 38 | D2, D3, D4, D9, D10, D11, D12, D14, D15, D19, D20, D22, D24, D31, D45, D46, D47, D49, D50, D51, D52, D54, D55, D61, D62, D63, D65, D68, D69, D70, D71, D72, D73, D74, D78, C5, C6, C7 |
| **wrong** | 10 | D25, D27, D43, D44, D57, D60, D64, C1, C8, C9 |
| observation / doc defect / style | 4 | D67, C2, C3, C4 |
| **total** | 87 | 78 doc claims (D1-D78) + 9 carry-overs (C1-C9) |

Note on D21, D29, D38, D58, D59: the verdict cell records a split ("verified (part)"), so the
row is counted once, under *verified*, in the tally above.

**Discrepancy headlines** (what to fix in the docs before calling them "verified"):

1. Which-account-is-enabled: MIGRATION.md:17 says `-AccountPassword` "creates the account enabled"; New-ADUser's own docs say a password is set and the account is disabled unless requested to be enabled (D25).
2. Retirement dates on MIGRATION.md:39/56 are wrong (effectively swapped): AzureAD support ended 30 Mar 2025 and retirement happened early July 2025; MSOnline retired 30 May 2025 (D43, D44).
3. COMPARISON.md's PSOpenAD column is stale: Move-OpenADObject and Rename-OpenADObject exist since v0.5.0 (2024-03-21), Set-OpenADObject exists since v0.5.0, and there is no credential-validation cmdlet at all (D57, D60, D64).
4. `Set-AdAccountPassword -New/-Old` are not RSAT's parameter names (`-NewPassword/-OldPassword`) in a document whose purpose is parameter parity (C1/D27).
5. docs/VALIDATION.md cmdlet count is wrong (32+14 stated; measured 33+13) (C9).
6. Everything that depends on the .NET runtime on macOS/Linux (AUTH-MATRIX Notes C/S/E/K/R and the whole matrix, the S.D.S.P "on every platform" claim) is a runtime observation with **no** live page behind it; the doc says so ("verified by reflection") but this stream cannot verify it — it must stay labelled a runtime claim, not a cited fact.
7. MIGRATION.md/README.md/COMPARISON.md's **Entra half** (13 AzureAD/MSOnline cmdlet mappings, "12 cmdlets + Connect-IdEntityEntra", `Get-AdHybridUser` matching) is unverified from the AD stream: it belongs to `stream entra`.

## 4. RSAT cmdlet pages and claims with no live source

- **All 28 IdEntity-covered RSAT cmdlets have a live learn.microsoft.com page** (HTTP 200) behind
  their parameter cells — see `rsat-parity.md`. **None is missing a doc URL.**
- The 123 RSAT cmdlets IdEntity does not attempt have no individually verified page (synopsis from the
  module index only; scope decision, `rsat-parity.md`).
- `Connect-AdDirectory`, `Disconnect-AdDirectory`, `Get-AdDirectorySession`, `Test-AdCredential`,
  `Get-AdHybridUser`: **no Microsoft cmdlet exists by that name** (none of the six is in the 151-cmdlet
  RSAT TOC); these are IdEntity's own names. `Search-AdDirectory` differs from RSAT's `Search-ADAccount`.
- Claims in the docs with no cited URL at all (outside the Entra half): KB269190 (COMPARISON.md:39 — the rule
  itself is MS-ADTS 3.1.1.3.1.5.1), Maester's AD connector (AUTH-MATRIX.md:59, COMPARISON.md:11), the
  ".NET 10 / pwsh 7.5 reflection" statements (D52, D72), "docs/macOS-kerberos-setup.md" (internal), and every
  cell of the AUTH-MATRIX matrix (runtime observations).

## 5. URLs relied on in this audit (all fetched HTTP 200, in corpus.json)

Tier 1: `https://learn.microsoft.com/en-us/windows/win32/adsi/active-directory-service-interfaces-adsi`,
`https://learn.microsoft.com/en-us/dotnet/api/system.directoryservices.protocols`,
`https://learn.microsoft.com/en-us/windows-server/identity/ad-ds/ldap-signing`,
`https://learn.microsoft.com/en-us/windows/win32/adschema/a-lockouttime`,
`https://learn.microsoft.com/en-us/openspecs/windows_protocols/ms-adts/7fcdce70-5205-44d6-9c3a-260e616a2f04`,
`https://learn.microsoft.com/en-us/powershell/azure/active-directory/migration-faq`,
`https://learn.microsoft.com/en-us/entra/fundamentals/whats-new-archive`,
plus the 28 RSAT cmdlet pages, 3 Unlock-ADAccount / approved-verbs pages and SA-1's adschema / MS-ADTS pages in `corpus.json`.

Tier 3: `https://github.com/jborean93/PSOpenAD`,
`https://github.com/jborean93/PSOpenAD/tree/main/docs/en-US`,
`https://raw.githubusercontent.com/jborean93/PSOpenAD/main/CHANGELOG.md`,
`https://api.github.com/repos/jborean93/PSOpenAD`,
`https://api.github.com/repos/jborean93/PSOpenAD/commits?per_page=1`.
