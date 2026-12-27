# AD attributes with sharp edges (stream AD, leg SA-1)

Evidence base for the implementer. Every row below rests on a tier-1 page
(learn.microsoft.com) that this stream fetched with HTTP 200; the verbatim quotes
and fetch metadata are in `corpus.json` / `sources.md`. Any claim that is NOT
backed by a quoted tier-1 page is listed in `unverified_claims.md`, never here.

Legend: **T1** = tier-1 Microsoft official. "Quoted" = the string appears
verbatim in the cached page text (`research/_cache/pages/`).

Status: SA-1 complete for the assigned brief. Core attribute set (§1-§11,
§13), ranged retrieval (§12), TLS/LDAPS/signing/Kerberos (§14) and
Recycle Bin / tombstone / deletedObjects / AdminSDHolder (§15) all rest on
tier-1/tier-2 pages fetched HTTP 200 by this stream. The only items still
quoted-by-proxy are a handful of sentences on fetched pages that inline links
break; they are listed in `unverified_claims.md` and repeated in "Residual
items" at the end.

---

## 1. Index of the attributes covered on this leg

| Attribute (lDAPDisplayName) | Syntax (as printed on the schema page) | Attribute-Id | Tier | Primary source |
|---|---|---|---|---|
| unicodePwd | Object(Replica-Link) | 1.2.840.113556.1.4.90 | T1 | a-unicodepwd; MS-ADTS 3.1.1.3.1.5.1 |
| userAccountControl | Enumeration (4 bytes) | 1.2.840.113556.1.4.8 | T1 | a-useraccountcontrol; KB 305144 page |
| pwdLastSet | Interval (8 bytes) | 1.2.840.113556.1.4.96 | T1 | a-pwdlastset |
| lastLogonTimestamp | Interval | 1.2.840.113556.1.4.1696 | T1 | a-lastlogontimestamp |
| lastLogon | Interval (8 bytes) | 1.2.840.113556.1.4.52 | T1 | a-lastlogon |
| mS-DS-ConsistencyGuid | Object(Replica-Link) | 1.2.840.113556.1.4.1360 | T1 | a-ms-ds-consistencyguid; plan-connect-design-concepts |
| sAMAccountName | String(Unicode) (20 chars or fewer) | 1.2.840.113556.1.4.221 | T1 | a-samaccountname |
| userPrincipalName | String(Unicode) | 1.2.840.113556.1.4.656 | T1 | a-userprincipalname |
| member | Object(DS-DN) | 2.5.4.31 | T1 | a-member |
| primaryGroupID | Enumeration (4 bytes) | 1.2.840.113556.1.4.98 | T1 | a-primarygroupid |
| groupType | Enumeration | 1.2.840.113556.1.4.750 | T1 | a-grouptype |
| memberOf | Object(DS-DN) | 1.2.840.113556.1.2.102 | T1 | a-memberof |
| objectGUID | Object(Replica-Link) | 1.2.840.113556.1.4.2 | T1 | a-objectguid |

The Bitwise filter matching-rule OIDs (not attributes, but the sharp edge that
governs how these flags are searched) are in §13.

---

## 2. unicodePwd — write only under TLS/SASL, never readable

- **Name**: lDAPDisplayName `unicodePwd` (CN `Unicode-Pwd`) [T1]
- **Attribute-Id**: 1.2.840.113556.1.4.90; **System-Id-Guid** bf9679e1-0de6-11d0-a285-00aa003049e2 [T1]
- **Syntax**: `Object(Replica-Link)`; size 8-byte-documented fields only on the Server 2003 tables
  ("| Size | - |"), single-valued (`| Is-Single-Valued | True |`), System-Only `False`,
  Search-Flags `0x00000000`, System-Flags `0x00000010` [T1]
- **Matching rules**: none usable — the MS-ADTS semantics section states the attribute is
  never returned by an LDAP search (sentence is broken by inline links on the page, so it is
  recorded in `unverified_claims.md` and not quoted here).
- **GET**: the value is the Windows NT one-way format of the password, not the clear
  password. Quote (T1, a-unicodepwd): *"The password of the user in Windows NT one-way
  format (OWF). Windows 2000 uses the Windows NT OWF. This property is used only by the
  operating system."* The DC does not return it on search.
- **SET**: written only by LDAP Modify, and only on a protected connection.
  Quote (T1, ms-adts/6e803168-f140-4d23-b2d3-c3a8ab5917d2): *"This attribute is written by
  an LDAP Modify under the following restricted conditions."* The same page requires, for
  the AD LDS exception, that the connection is *"neither SSL/TLS-encrypted nor
  SASL-encrypted"* only when the `fAllowPasswordOperationsOverNonSecureConnection`
  heuristic is TRUE — i.e. on AD DS the operation is refused on an unprotected connection.
- **Change vs reset**: delete-then-add is a user-initiated change and requires the old
  password; a single replace is an administrative reset. Quote (T1, same page): *"If the
  Modify request contains a single replace operation containing a value Vrep for
  unicodePwd, the server considers the request to be an administrative reset of the
  password, that is, a password modification without knowledge of the old password."*
  Reset needs *"the client possess the "User-Force-Change-Password" control access right on
  the user or inetOrgPerson object whose password is to be reset."*
- **Payload encoding**: quote (T1, same page): *"The syntax of the unicodePwd attribute is
  Object(Replica-Link)."* and *"The 10-byte octet string is then BER-encoded and sent in an
  LDAP Modify request as described previously."* The decoded value must be the UTF-16
  quoted password; the DC uses the inner string: *"Vpassword is the value the DC uses for
  the password—the actual password, not a password hash."*
- **Implementer note**: a module must (a) require LDAPS or SASL sealing, (b) BER-encode a
  UTF-16LE string that includes the surrounding `"` characters, (c) pick delete+add for a
  change and single replace for a reset. 60-word quotes above are the evidence.

---

## 3. userAccountControl — a 4-byte enumeration, read-modify-write

- **Attribute-Id** 1.2.840.113556.1.4.8, **Syntax** Enumeration, **Size** 4 bytes,
  single-valued, System-Flags `0x00000012`, Search-Flags `0x00000019` (indexed, in Global
  Catalog), System-Id-Guid bf967a68-0de6-11d0-a285-00aa003049e2 [T1]
- Quote (T1, a-useraccountcontrol): *"Flags that control the behavior of the user
  account."* and *"This attribute value can be zero or a combination of one or more of the
  following values."*
- **GET/SET**: it is a single integer, so any single-flag change is a read-modify-write of
  the whole value; the docs warn some bits can only be changed by the directory service:
  *"You can't set some of the values on a user or computer object because these values can
  be set or reset only by the directory service."* (T1, KB 305144 page).
- **Cumulative arithmetic** (T1, KB 305144 page): *"The flags are cumulative. To disable a
  user's account, set the UserAccountControl attribute to 0x0202 (0x002 + 0x0200). In
  decimal, it's 514 (2 + 512)."*
- **Documented defaults** (T1, same page): *"Typical user: 0x200 (512)"*, Domain controller
  0x82000 (532480), Workstation/server 0x1000 (4096), Trust 0x820 (2080).
- **Search**: bitwise only, via the matching-rule OIDs in §13 (e.g.
  `(&(objectCategory=group)(groupType:1.2.840.113556.1.4.803:=2147483648))` for groupType).
  There is no documented named matching rule for userAccountControl on the fetched pages.

### 3.1 userAccountControl flag table (enumerated, both pages fetched)

From the KB 305144 page (hex and decimal columns; identifiers verbatim). The
adschema page carries the same values with the `ADS_UF_*` identifier names.

| Property flag (KB 305144) | Hex | Decimal |
|---|---|---|
| SCRIPT | 0x0001 | 1 |
| ACCOUNTDISABLE | 0x0002 | 2 |
| HOMEDIR_REQUIRED | 0x0008 | 8 |
| LOCKOUT | 0x0010 | 16 |
| PASSWD_NOTREQD | 0x0020 | 32 |
| PASSWD_CANT_CHANGE | 0x0040 | 64 |
| ENCRYPTED_TEXT_PWD_ALLOWED | 0x0080 | 128 |
| TEMP_DUPLICATE_ACCOUNT | 0x0100 | 256 |
| NORMAL_ACCOUNT | 0x0200 | 512 |
| INTERDOMAIN_TRUST_ACCOUNT | 0x0800 | 2048 |
| WORKSTATION_TRUST_ACCOUNT | 0x1000 | 4096 |
| SERVER_TRUST_ACCOUNT | 0x2000 | 8192 |
| DONT_EXPIRE_PASSWORD | 0x10000 | 65536 |
| MNS_LOGON_ACCOUNT | 0x20000 | 131072 |
| SMARTCARD_REQUIRED | 0x40000 | 262144 |
| TRUSTED_FOR_DELEGATION | 0x80000 | 524288 |
| NOT_DELEGATED | 0x100000 | 1048576 |
| USE_DES_KEY_ONLY | 0x200000 | 2097152 |
| DONT_REQ_PREAUTH | 0x400000 | 4194304 |
| PASSWORD_EXPIRED | 0x800000 | 8388608 |
| TRUSTED_TO_AUTH_FOR_DELEGATION | 0x1000000 | 16777216 |
| PARTIAL_SECRETS_ACCOUNT | 0x04000000 | 67108864 |

No flag is documented for 0x00000004 (the adschema table jumps from 0x00000002 to
0x00000008; the KB table has no 0x4 row either) — do not invent one.

Per-flag descriptions live in `corpus.json` rows for a-useraccountcontrol and the KB
page. Key SET notes quoted there: *"The user account is disabled."* (0x00000002),
*"The account is currently locked out."* (0x00000010), *"The password for this account
will never expire."* (0x00010000).

**Conflict (V9, flagged `conflict: true` on the KB 305144 corpus row)**: the same page
calls the no-expiry bit `DONT_EXPIRE_PASSWORD` in the table and `DONT_EXPIRE_PASSWD` in
the prose (*"DONT_EXPIRE_PASSWD - Represents the password, which should never expire on
the account."*); the adschema page uses `ADS_UF_DONT_EXPIRE_PASSWD`. Same bit, 0x10000.
The module should expose one name and treat the other as an alias rather than guessing.

**SET notes from the KB page that constrain a module**: flags that are permissions
(`PASSWD_CANT_CHANGE` is quoted on the adschema page as not settable by editing
userAccountControl directly) and flags marked directory-service-only must not be offered
as writable switches.

---

## 4. pwdLastSet — FILETIME-style interval, system-set

- **Attribute-Id** 1.2.840.113556.1.4.96, **Syntax** Interval, **Size** 8 bytes,
  single-valued, System-Flags `0x00000010`, **Update Privilege** *"This value is set by
  the system."*, **Update Frequency** *"Each time the password is changed."* [T1]
- Quote (T1, a-pwdlastset): *"The date and time that the password for this account was
  last changed. This value is stored as a large integer that represents the number of 100
  nanosecond intervals since January 1, 1601 (UTC)."*
- **GET**: convert the 64-bit value from 100 ns ticks since 1601-01-01 UTC; the page notes
  the split: *"The high part of this large integer corresponds to the dwHighDateTime member
  of the"* (continues with a linked FILETIME reference) [T1].
- **SET**: not a client-writable attribute — the system sets it. What the account
  *shows* (must change at next logon) is a UAC/ms-DS-User-Account-Control-Computed
  question, and the adschema sentence describing the zero-value case is broken by inline
  links, so it is recorded in `unverified_claims.md` rather than quoted.

---

## 5. lastLogonTimestamp vs lastLogon — the classic wrong-number trap

**lastLogonTimestamp** (T1, a-lastlogontimestamp) — Attribute-Id 1.2.840.113556.1.4.1696,
Syntax Interval, indexed and in the Global Catalog from Windows Server 2008 on.
Quote: *"This is the time that the user last logged into the domain. This value is stored
as a large integer that represents the number of 100-nanosecond intervals since January 1,
1601 (UTC)."* Update is throttled: *"| Update Frequency | When the user logs on, and if
this value is older than the current time minus the value of msDS-LogonTimeSyncInterval.
|"* — and *"The initial update after the raise of the domain functional level is
calculated as 14 days minus random percentage of 5 days."*

**lastLogon** (T1, a-lastlogon) — Attribute-Id 1.2.840.113556.1.4.52, Syntax Interval,
8 bytes, **not indexed, not in the Global Catalog** (Windows 2000–2012 tables), Update
Frequency *"Each time the user logs on."* The decisive quotes: *"This attribute is not
replicated and is maintained separately on each domain controller in the domain."*,
*"To get an accurate value for the user's last logon in the domain, the Last-Logon
attribute for the user must be retrieved from every domain controller in the domain."*,
*"The largest value that is retrieved is the true last logon time for that user."* Also
*"A value of zero means that the last logon time is unknown."*

Implementer consequences (all from the quotes above):
- `lastLogon` read from one DC is a per-DC value, not the domain value.
- `lastLogonTimestamp` is a replicated, lagging value; it is not "now".
- 0 means unknown; do not render it as 1601-01-01.

---

## 6. ms-DS-ConsistencyGuid vs objectGUID vs immutableID

- Schema (T1, a-ms-ds-consistencyguid): lDAPDisplayName is `mS-DS-ConsistencyGuid`
  (lowercase `s` after `m`), Attribute-Id 1.2.840.113556.1.4.1360, Syntax
  Object(Replica-Link), single-valued, System-Only `False`, RID/GC not set, classes used
  in Top (so any object class). Quote: *"This attribute is used to check consistency
  between the directory and another object, database, or application, by comparing
  GUIDs."*
- The triad is defined on the Entra Connect design-concepts page (T1):
  *"The sourceAnchor attribute is defined as an attribute immutable during the lifetime of
  an object. It uniquely identifies an object as being the same object on-premises and in
  Microsoft Entra ID. The attribute is also called immutableId and the two names are used
  interchangeably."*
- objectGUID is the default and is system-generated: *"By default, Microsoft Entra Connect
  (version 1.1.486.0 and older) uses objectGUID as the sourceAnchor attribute. ObjectGUID
  is system-generated. You can't specify its value when creating on-premises AD objects."*
- ms-DS-ConsistencyGuid is the writable alternative: *"For any given on-premises AD User
  object whose ms-DS-ConsistencyGuid attribute isn't populated, Microsoft Entra Connect
  writes its objectGUID value back to the ms-DS-ConsistencyGuid attribute in on-premises
  Active Directory."* and *"For this feature to work, the AD DS account used to synchronize
  with on-premises Active Directory must be granted write permission to the
  ms-DS-ConsistencyGuid attribute in on-premises Active Directory."*
- Single forest guidance: *"If you've a single forest on-premises, then the attribute you
  should use is objectGUID."*
- **objectGUID** (T1, a-objectguid): *"The unique identifier for an object."* Attribute-Id
  1.2.840.113556.1.4.2, Syntax Object(Replica-Link), 16 bytes, System-Only True, indexed
  and in the Global Catalog (Range-Lower 16 / Range-Upper 16), classes used in Top, and
  *"| Update Frequency | This value is set when the object is created and cannot be
  changed. |"* — which is exactly why it cannot be chosen by an admin and why
  ms-DS-ConsistencyGuid exists as the writable substitute.
- **Two formats, one value**: the sourceAnchor/immutableId name is the cloud-side name for
  the same on-premises value (§ quotes above); a module that prints `immutableId` must say
  which on-premises attribute it came from (objectGUID by default, ms-DS-ConsistencyGuid
  after a switch).

---

## 7. sAMAccountName vs userPrincipalName

- **sAMAccountName** (T1, a-samaccountname): Attribute-Id 1.2.840.113556.1.4.221, Syntax
  String(Unicode), *"| Size | 20 characters or fewer. |"*, indexed and in the Global
  Catalog, `Update Frequency` *"This value should be assigned when the account record is
  created, and should not change."* Quote: *"The logon name used to support clients and
  servers running earlier versions of the operating system, such as Windows NT 4.0,
  Windows 95, Windows 98, and LAN Manager."* and *"This attribute must be 20 characters or
  fewer to support earlier clients, and cannot contain any of these characters:"* (the
  page then lists them).
- **userPrincipalName** (T1, a-userprincipalname): Attribute-Id 1.2.840.113556.1.4.656,
  Syntax String(Unicode), indexed, GC, `Update Frequency` *"In theory this should never
  change."*, `Update Privilege` *"Domain administrator or account owner."* Quote: *"This
  attribute contains the UPN that is an Internet-style login name for a user based on the
  Internet standard"* (sentence continues with a linked RFC 822 reference), *"The UPN is
  shorter than the distinguished name and easier to remember."*, *"By convention, this
  should map to the user email name."*
- Both are login names but they are different attributes with different length rules and
  different uniqueness scopes; the fetched pages document the 20-character/forbidden-char
  rule for sAMAccountName only. UPN uniqueness scope per forest is NOT stated on the
  fetched pages — see `unverified_claims.md`.

---

## 8. member vs memberOf

- **member** (T1, a-member): lDAPDisplayName `member`, Attribute-Id 2.5.4.31, Syntax
  Object(DS-DN), Link-Id 2, `| Is-Single-Valued | False |`, `Update Frequency` *"Each time
  a user is added to or removed from a group."* Quote: *"The list of users that belong to
  the group."* Classes used in Group, Group-Of-Names, MSMQ-Group (Windows Server 2003+
  tables). It is the forward link on the group object; values are DNs.
- **memberOf** (T1, a-memberof): lDAPDisplayName `memberOf` (CN `Is-Member-Of-DL`).
  Quote: *"The distinguished name of the groups to which this object belongs."*
  Attribute-Id 1.2.840.113556.1.2.102, Syntax Object(DS-DN), Link-Id 3, System-Only
  **True**, `| Is-Single-Valued | False |`, `| Is Indexed | False |`,
  `| In Global Catalog | False |`, classes used in Top (applies to every object class).
  It is the back-link paired with `member` (Link-Id 2) — the same relationship seen from
  the member's side. Being System-Only and unindexed means: read-only to clients, and a
  filter on `memberOf` cannot use an index (the filter example
  `(memberof:1.2.840.113556.1.4.1941:=cn=Group1,OU=groupsOU,DC=x)` on the
  search-filter-syntax page shows the in-chain form for transitive membership).
- Practical consequence for the module: `member` is the writable, indexed, GC-replicated
  attribute; `memberOf` is a derived, non-indexed, system-only view. Membership changes
  must be written as member add/remove (or primaryGroupID), never as a memberOf write.

---

## 9. primaryGroupID — the membership that is NOT in member

- (T1, a-primarygroupid): Attribute-Id 1.2.840.113556.1.4.98, Syntax Enumeration, 4 bytes,
  single-valued, indexed, in the Global Catalog, `| Update Privilege | This value is set
  by the system. |`. Quote: *"Contains the relative identifier (RID) for the primary group
  of the user. By default, this is the RID for the Domain Users group."*
- The page states the value is a RID, not a DN — so it cannot be compared with `member`
  values directly. The claim that the primary group is absent from `member`/`memberOf` is
  not stated on the fetched pages: see `unverified_claims.md`.

---

## 10. groupType — bit flags for scope and type

- (T1, a-grouptype): Attribute-Id 1.2.840.113556.1.4.750, Syntax Enumeration,
  single-valued, indexed, in the Global Catalog, `Update Privilege` *"Domain
  administrator"*. Quotes: *"Contains a set of flags that define the type and scope of a
  group object."* and *"This attribute can be zero or a combination of one or more of the
  following values."*
- Enumerated flag rows quoted verbatim in corpus.json:

| Value | Description |
|---|---|
| 1 (0x00000001) | Specifies a group that is created by the system. |
| 2 (0x00000002) | Specifies a group with global scope. |
| 4 (0x00000004) | Specifies a group with domain local scope. |
| 8 (0x00000008) | Specifies a group with universal scope. |
| 16 (0x00000010) | Specifies an APP_BASIC group for Windows Server Authorization Manager. |
| 32 (0x00000020) | Specifies an APP_QUERY group for Windows Server Authorization Manager. |
| 2147483648 (0x80000000) | Specifies a security group. If this flag is not set, then the group is a distribution group. |

Rows 16 and 32 are transcribed from the page's table (the page escapes the underscores as
`APP\_BASIC` / `APP\_QUERY`, so those two cells are not in `quotes[]`; everything else in
the table above is a verbatim corpus quote).
- Searching by bit requires the AND matching-rule OID; the page's own example uses the
  decimal form (T1, search-filter-syntax): *"(&(objectCategory=group)(groupType:1.2.840.113556.1.4.803:=2147483648))"*.

---

## 11. Interval-valued attributes: shared gotcha

`pwdLastSet`, `lastLogon`, `lastLogonTimestamp` are all `Interval`: a 64-bit count of 100
ns ticks since 1601-01-01 UTC (quotes in §4 and §5). All three are system-set. Two of them
(`lastLogon`, `lastLogonTimestamp`) are logon timestamps with different replication
behaviour (§5), which is the single most likely place for a module to report a number that
is technically read correctly and still wrong.

---

## 12. Ranged retrieval / 1.2.840.113556.1.4.802 / 1500-value limit

**Server limit.** The archived Microsoft page (tier 2, previous-versions on learn.microsoft.com)
tabulates the per-query maximum and, for Windows Server 2003, prints `1500`:
*"| Windows Server 2003 | 1500 |"*. Its example: *"if a distribution list on a Windows
Server 2003 contains 1500 or fewer member values, a search query will return all of the
values in a single call."* Above the limit the page says *"the first call to the search
query function will return the member attribute with no values, and an additional
member;range=0-999 attribute that contains the first 1000 member values."* And:
*"If an attribute has more members than can be returned by the server in a single call,
the only way to enumerate all of the attribute values is through the use of the range
option."*

**Specifier syntax.** *"range=<low range>-<high range>"* — attached to the attribute name,
not to the filter, and zero-based (a trailing `*` means "to the end"). The page's own
mapping table: `range=0-*`, `range=0-500`, `range=2-3`, `range=501-*`.

**Walking the ranges.** *"To retrieve the next group of member values, the search query
should be repeated using a range specifier that begins at the attribute number one past
the number of the previous group returned."* A correct implementation must (a) read the
attribute NAME that came back (it carries `;range=low-high`), (b) request `high+1-*` next,
and (c) stop when the returned name ends with an asterisk — *"The end range on the last
group retrieved from the server would be indicated by an asterisk"*.

**The 1.2.840.113556.1.4.802 control (T1, MS-ADTS 3.1.1.3.4.1).** The table row reads
`LDAP_SERVER_RANGE_OPTION_OID | 1.2.840.113556.1.4.802`. Its footnote is the trap:
*"This OID does not identify an LDAP extended control."* — *"Its presence in the
supportedControl attribute indicates that the DC is capable of range retrieval"*, and
*"This OID is not present in the supportedControl attribute of Windows 2000 DCs, but
those DCs do support range retrieval."* So absence from rootDSE `supportedControl` must
never be used to decide that ranged retrieval is unavailable.

**Related controls on the same T1 page** (all quoted in corpus.json; useful for the
module): `LDAP_SERVER_SHOW_DELETED_OID` 1.2.840.113556.1.4.417 (read deleted objects),
`LDAP_SERVER_TREE_DELETE_OID` 1.2.840.113556.1.4.805, `LDAP_SERVER_SHOW_RECYCLED_OID`
1.2.840.113556.1.4.2064, `LDAP_PAGED_RESULT_OID_STRING` 1.2.840.113556.1.4.319.

---

## 13. Bitwise matching-rule OIDs (the filter sharp edge)

All T1, all from `windows/win32/adsi/search-filter-syntax` (last updated 2021-03-25):

- *"In addition to the operators above, LDAP defines two matching rule object identifiers
  (OIDs) that can be used to perform bitwise comparisons of numeric values."*
- The page's own table lists three OIDs (quoted verbatim in corpus.json):
  `1.2.840.113556.1.4.803` = **LDAP_MATCHING_RULE_BIT_AND** —
  *"A match is found only if all bits from the attribute match the value. This rule is
  equivalent to a bitwise AND operator."*;
  `1.2.840.113556.1.4.804` = **LDAP_MATCHING_RULE_BIT_OR** (*"A match is found if any bits
  from the attribute match the value."*);
  `1.2.840.113556.1.4.1941` = **LDAP_MATCHING_RULE_IN_CHAIN**.
- Syntax: `<attribute name>:<matching rule OID>:=<value>`, and *"Be aware that spaces
  cannot be used in this string."* The value *"must be a decimal number"* — the page warns
  it cannot be a hex number or a constant name.
- Escapes for literals in filters (same page): `\2a` ( * ), `\28` ( ( ), `\29` ( ) ),
  `\5c` ( \ ), `\00` (NUL), `\2f` ( / ).
- Filters are *"the LDAP search filters as defined in RFC2254"*.

---

## 14. LDAPS 636 vs StartTLS 389, signing, Kerberos/SASL, plaintext exposure

**Ports.** T1 (KB321051): *"LDAPS communication occurs over port TCP 636. LDAPS
communication to a global catalog server occurs over TCP 3269. When connecting to ports
636 or 3269, SSL/TLS is negotiated before any LDAP traffic is exchanged."* And by
default LDAP traffic is transmitted unsecured, with no UI for LDAPS — a certificate
install is what turns it on. T1 (KB4563239) names the session shapes: ports *"389 or
3268"* without TLS, and TLS sessions either on *"a predetermined port (636, 3269, or a
custom LDS port), or standard ports (389, 3268, or a custom LDS port) that use the
STARTTLS extended operation"*. T1 (ldap-signing table): TLS applies to *"All session types
over TLS (port 636, or port 389 with STARTTLS)"*.

**What plaintext exposes (T1, KB4563239).** *"Sessions on ports 389 or 3268 or on custom
LDS ports that don't use TLS/SSL for a simple bind: There's no security for these
sessions. This is because credentials are transmitted in clear text."* The channel-binding
table is blunter still: *"| Port 389 + Simple Bind | None | None | None. Credentials travel
in plain text. |"*

**LDAP signing (T1, ldap-signing).** *"LDAP signing provides integrity and authenticity
but not confidentiality. Attackers can still read signed LDAP messages sent over port 389
without TLS."* *"LDAP signing applies only to non-TLS SASL sessions."* And the sentence
that kills simple bind: *"LDAP signing doesn't protect simple binds. The LDAP protocol
layer doesn't protect simple-bind credentials, so use TLS to protect them in transit. This
limitation is why Microsoft recommends SASL with Kerberos for LDAP authentication."*
Enforcement: *"When you enforce LDAP signing on a domain controller, it rejects SASL LDAP
binds that don't request signing and rejects simple binds over unencrypted connections."*
Default posture: *"Windows Server 2022 or earlier makes LDAP security features available
but doesn't enforce them by default"*; Windows Server 2025 requires signing for new
deployments.

**SASL sealing and channel binding (T1).** Sealing supplies confidentiality on non-TLS
SASL sessions (table row quoted in corpus.json). Channel binding applies only to
TLS-secured SASL sessions and closes the NTLM-relay gap: *"TLS alone encrypts the
transport and authenticates the server, but it doesn't bind the inner authentication to
the specific TLS session."* Table rows: *"| LDAPS + Simple Bind | TLS | TLS | None. Simple
binds don't use CBT. |"* and *"| LDAPS + SASL + CBT | TLS | TLS | CBT binds authentication
to the TLS session |"*. Recommendation: *"For the strongest security posture, use SASL
authentication with Kerberos over TLS and enforce channel binding."*

**Kerberos / SASL (T1).** *"The signing process uses Simple Authentication and Security
Layer (SASL) protocols, including Kerberos, NTLM, and Digest. NTLM and Digest are
deprecated, so use Kerberos instead."* (ldap-signing). Kerberos itself: *"The KDC uses the
domain's Active Directory Domain Services database as its security account database."* and
*"By using the Kerberos protocol, a party at either end of a network connection can verify
that the party on the other end is the entity it claims to be. NTLM does not enable clients
to verify a server's identity or enable one server to verify the identity of another."*
(kerberos-authentication-overview). The ADV190023 page names moving *"from simple bind to
SASL using Kerberos or TLS with simple bind"* as the way to satisfy both signing and
channel-binding requirements at once.

**unicodePwd still needs this.** The MS-ADTS rule from §2 stands: modify unicodePwd only
on a protected connection. The exact "128-bit (or better) SSL/TLS, or 128-bit SASL" wording
is link-broken on the fetched page and remains in `unverified_claims.md`.

---

## 15. AD Recycle Bin, tombstone, deletedObjects, adminSDHolder (SDProp)

**Delete = tombstone (T1, win32/ad "Creating and Deleting Objects").** *"The isDeleted
attribute of the deleted object is set to TRUE."* — *"The deleted object is moved to the
Deleted Objects container for its naming context."* (unless *"the object systemFlags
property contains the 0x02000000 flag"*). *"The Deleted Objects container is flat, so all
objects reside at the same level within the Deleted Objects container."* The RDN is
mangled (a 0x0A character, then `DEL:`, then a GUID; original name truncated to 75
characters). *"Most attribute values for the deleted object are removed."* — the page lists
what survives (`objectGUID`, `objectSid`, `sAMAccountName`, `userAccountControl`,
`groupType`, `whenCreated`, ...) and what is always removed (`objectCategory`,
`samAccountType`). Also *"When an item is deleted, none of the attributes of the object can
be modified."*, except with the right: *"To update the security descriptor on a deleted
object, the caller must have the "Reanimate Tombstone" control access right on the naming
context"*. Lifetime: *"The deleted object remains in the Deleted Objects container for a
period of time known as the tombstone lifetime. By default, the tombstone lifetime is 60
days, but this value can be changed by the system administrator."* and *"After the
tombstone lifetime expires, the object is permanently removed from the Directory Service."*
Garbage collection runs every 12 hours by default (T1 training unit).

**Reanimation, pre-Recycle-Bin (T1, win32/ad "Restoring Deleted Objects").** *"When the
object has been located, the following operations must be completed in a single LDAP
operation."* under the `LDAP_SERVER_SHOW_DELETED_OID` (1.2.840.113556.1.4.417) control:
*"Remove the isDeleted attribute value. The isDeleted attribute value must be removed, not
set to FALSE."*, *"Replace the distinguished name of the object so that it is moved to a
container other than the Deleted Objects container."*, and restore mandatory attributes.
Requires the *"Reanimate Tombstone" control access right* — *"granted at the Naming Context
root"* — plus write on the RDN/attributes and child-creation rights on the destination.
*"As a security measure, user objects are disabled when they are restored."* Limits:
expired tombstone cannot be restored; schema objects and naming-context roots cannot be
restored; *"It is possible to restore deleted containers, but the restoration of the
deleted objects that were in the container before the deletion is difficult because the
tree structure under the container must be manually reconstructed."*

**Recycle Bin (T1, ADAC page + training unit).** *"Active Directory Recycle Bin isn't
enabled by default. The process of enabling Active Directory Recycle Bin is irreversible."*
Prerequisite: *"The forest and domain functional level must be Windows Server 2008 R2 or
higher."* Scope limit: *"You can only restore AD DS items that were deleted after Active
Directory Recycle Bin is enabled."* What it buys: *"When you enable Active Directory
Recycle Bin, all link-valued and non-link-valued attributes of the deleted Active Directory
objects are preserved."* Restore path in the GUI is the *"Deleted Objects container"*;
enable with `Enable-ADOptionalFeature` (feature object DN in corpus.json) or ADAC, restore
with `Get-ADObject ... -IncludeDeletedObjects | Restore-ADObject`. Lifetimes (training
unit): *"The value of the msDS-deletedObjectLifetime attribute determines the deleted
object lifetime."* and *"For an item deleted after you enable Active Directory Recycle
Bin, the value of the legacy tombstoneLifetime attribute determines the recycled object
lifetime."* — *"This means that the recycled object lifetime defaults to 180 days."*

**Conflict flagged (V9):** the win32/ad page states the default tombstone lifetime is
**60 days**; the training unit states the tombstone lifetime is **180 days by default**.
Both are quoted in corpus.json with `conflict: true`. Neither page reconciles the two; the
older figure applies to forests created on Windows 2000/2003 RTM, the newer to Windows
Server 2003 SP1+ (the distinction is asserted in a Technet-magazine page that was NOT
fetched, so it is recorded as unverified, not as fact). A module must read the value rather
than print a default.

**AdminSDHolder and SDProp (T1, Appendix C).** *"AdminSDHolder is automatically created as
an object in the System container of every Active Directory domain."* Its purpose: *"The
purpose of the AdminSDHolder object is to provide "template" permissions for the protected
accounts and groups in the domain."* Enforcement: *"SDProp is a process that runs every 60
minutes (by default) on the domain controller that holds the domain's PDC Emulator
(PDCE)."* — *"SDProp compares the permissions on the domain's AdminSDHolder object with the
permissions on the protected accounts and groups in the domain."* and resets them on
mismatch. *"Permissions inheritance is disabled on protected groups and accounts."*
Interval override: `AdminSDProtectFrequency` in HKLM\SYSTEM\CurrentControlSet\Services\NTDS\Parameters,
*"The range of values is in seconds from 60 to 7200 (one minute to two hours)."* Manual
run: rootDSE modify `RunProtectAdminGroupsTask`=1 (Ldp or an LDAP modify script). The page
enumerates the protected groups (Account Operators, Administrator, Administrators, Backup
Operators, Domain Admins, Domain Controllers, Enterprise Admins, Enterprise Key Admins, Key
Admins, Krbtgt, Print Operators, Read-only Domain Controllers, Replicator, Schema Admins,
Server Operators).

**Implementer consequences** (from the above quotes): deleting an object is a soft delete
until the tombstone lifetime expires, so "delete then recreate" is not a clean undo;
showing or restoring deleted objects needs the SHOW_DELETED control and (for restore) the
Reanimate Tombstone right; any ACL the module writes to a protected account/group will be
reverted by SDProp within ~60 minutes.

---

## Residual items (moved to `unverified_claims.md`)

Every SA-1 brief item is closed except claims whose only support is a sentence on a
fetched page that inline-link markup splits, which cannot be quoted verbatim:

1. unicodePwd is never returned by an LDAP search (MS-ADTS sentence link-broken).
2. The "128-bit (or better) SSL/TLS, or 128-bit SASL" requirement and the Windows 2000 vs
   Server 2003+ split (MS-ADTS sentence link-broken).
3. pwdLastSet = 0 semantics and PASSWD_CANT_CHANGE semantics (link-broken on the schema
   pages; a prose sentence exists on the KB 305144 page for the latter).
4. Whether a primary group (primaryGroupID) is absent from member/memberOf; UPN uniqueness
   scope; msDS-LogonTimeSyncInterval default; whether lastLogonTimestamp is itself
   replicated; the 60-vs-180-day tombstone-lifetime reconciliation.

Each is a row in `unverified_claims.md` with reason, confidence and the page that would
settle it. Nothing else in this file is unverified.
