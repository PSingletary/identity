# ADSI archaeology — Microsoft's ADSI docs, the archived Scripting Blog, community prior art

Stream AD, leg SA-3. Every claim below is backed by a row in `corpus.json`
(verbatim quotes, `fetched_utc`, HTTP 200). Tiers: 1 = learn.microsoft.com,
2 = Microsoft archived (devblogs.microsoft.com/scripting), 3 = community repo.
Nothing here is quoted from memory; where a page does not say something, that is
stated explicitly.

## 0. What was fetched and how it was found

- Plan briefs B and C, `PLAN-IdEntity-SOURCE-AD.md` §2.
- Discovery: `web_search` with `site:devblogs.microsoft.com/scripting ...` and
  `site:learn.microsoft.com ...`, then every candidate page opened with
  `web_extract` (no citation from a snippet). GitHub: repo landing pages by URL
  from the plan, plus `api.github.com` for licence, default branch, latest commit.
- 15 URLs fetched this leg (all HTTP 200): 3 tier-1 doc pages, 5 tier-2 blog
  posts, 7 tier-3 GitHub/API rows. Total corpus after this leg: 75 rows (final merged
  corpus after SA-4/MERGE: 81 rows, 72 tier-1/2, 455 quotes — see `corpus.json`).

## 1. Brief C — Microsoft's ADSI documentation: status, Windows-only, replacement

### 1.1 What ADSI is, and what the current docs say about its status

The ADSI landing page (`windows/win32/adsi/active-directory-service-interfaces-adsi`,
last updated 2020-08-21) opens by defining it as COM:

> "Active Directory Service Interfaces (ADSI) is a set of COM interfaces used to access
> the features of directory services from different network providers."

**Status / deprecation posture — verified, not assumed.** The fetched page carries
**no deprecation, retirement or "not recommended for new development" statement**. It
is still linked from the Win32 ADSI section and still refers the reader to "The
Component Object Model". What can be quoted is its shape, not a deprecation notice:
it is COM, it is documented for Windows, and it expects COM fluency —

> "A good foundation in COM programming is useful to the ADSI programmer."

Do not write "Microsoft says ADSI is deprecated": that statement was not found on the
fetched page (recorded in `unverified_claims.md` if anyone needs it).

### 1.2 Why ADSI is Windows-only (COM) — the doc line

> "Active Directory runs on Windows Server domain controllers. However, client
> applications using ADSI may be written and run on Windows."

and the developer-audience section: *"You can write ADSI client applications in many
languages."* — the languages it lists are Automation/COM languages (VBScript, VB,
Java, C++). COM is a Windows object model: a PowerShell 7 module on macOS/Linux cannot
load ADSI, which is why every ADSI-based module is Windows-only by construction. The
community proof is AdsiPS's own README:

> "Note: This module currently only works on Windows Operating Systems." (tier 3)

### 1.3 The .NET layer that "wraps" ADSI — System.DirectoryServices

The classes the Scripting Blog used (`DirectoryEntry`, `DirectorySearcher`) are not
ADSI replacements; they sit on it. Dotnet API docs, System.DirectoryServices namespace:

> "which use the Active Directory Services Interfaces (ADSI) technology." (sentence tail;
> the two class names before it are links in the extracted text)

> "LDAP is the only system-supplied Active Directory Service Interfaces (ADSI) provider
> that supports searching."

So `DirectorySearcher` / `[ADSISearcher]` examples inherit ADSI's Windows-only
property. That is the single most important archaeology finding for a cross-platform
module: the old blog patterns are not merely old-fashioned, they are unloadable off
Windows.

### 1.4 The contemporary replacement — System.DirectoryServices.Protocols

> "Provides the methods defined in the Lightweight Directory Access Protocol (LDAP)
> version 3 (V3) and Directory Services Markup Language (DSML) version 2.0 (V2)
> standards." — System.DirectoryServices.Protocols namespace (tier 1)

with `LdapConnection` as the connection type (*"creates a TCP/IP or UDP LDAP connection
to Microsoft Active Directory Domain Services or an LDAP server."*) and request classes
(`AddRequest` *"adds an entry to the directory."*, `SearchRequest`, `ModifyRequest`, …).
This is the namespace IdEntity targets (per docs/COMPARISON.md), and the docs line that
supports calling it the current LDAP API is the LDAP-v3/DSML-v2 scope statement above.

### 1.5 The three stacks in one table

| Stack | What the docs say | Windows-only? | Status |
|---|---|---|---|
| ADSI (COM) | "a set of COM interfaces" (tier 1) | Yes — "written and run on Windows" (tier 1) | No deprecation statement found; documented as COM, last touched 2020 |
| System.DirectoryServices (`DirectoryEntry`, `DirectorySearcher`) | "which use the Active Directory Services Interfaces (ADSI) technology" (tier 1) | Yes, because it wraps ADSI | The stack the 2005–2011 Scripting Blog posts use |
| System.DirectoryServices.Protocols (`LdapConnection`, `SearchRequest`) | "LDAP version 3 (V3) and … DSML … 2.0 (V2) standards" (tier 1) | Not stated on the namespace page; it is plain .NET and IdEntity depends on it on macOS/Linux/Windows (docs/COMPARISON.md) — the cross-platform property itself was not verified this leg | The replacement |

## 2. Brief B — the archived Scripting Blog ("Hey, Scripting Guy!") harvest

**Archive banner:** present on every post fetched. Each page opens with *"This is an
archived blog."* and *"The “Hey, Scripting Guys!” blog has been retired."* The banner
adds that new content moved to the PowerShell Community blog. Tier for all five: 2.
Dates below are the post dates printed on the pages.

| # | Post (URL) | Post date | Archived banner | Code pattern, one sentence |
|---|---|---|---|---|
| B1 | https://devblogs.microsoft.com/scripting/use-powershell-to-query-active-directory-from-the-console/ | 2010-12-01 | yes | `[ADSISearcher]"LDAP filter"` (= DirectorySearcher) → `.FindAll() \| Select Path`; LDAP filter syntax cited as RFC 2254; alternate credentials shown via `Invoke-Command -Credential` |
| B2 | https://devblogs.microsoft.com/scripting/hey-scripting-guy-how-can-i-create-users-from-a-csv-file/ | 2008-10-20 | yes | `Import-Csv` → `[ADSI]"LDAP://ou,dc"` → `.create("User","cn=…")` → `.put("userPassword", …)` → `.put("SamaccountName", …)` → `.setInfo()` per row |
| B3 | https://devblogs.microsoft.com/scripting/how-can-i-use-alternate-credentials-when-searching-active-directory/ | 2005-12-09 | yes | VBScript ADO `ADsDSOObject` connection with `User ID` / `Password` / `Encrypt Password` / `ADSI Flag = 3` properties for alternate-credential searches |
| B4 | https://devblogs.microsoft.com/scripting/hey-scripting-guy-how-can-i-generate-a-list-of-all-groups-of-which-a-user-is-a-member/ | 2009-10-08 | yes | `System.DirectoryServices.AccountManagement` `UserPrincipal` → `getGroups()` (direct) and `GetAuthorizationGroups()` (transitive) |
| B5 | https://devblogs.microsoft.com/scripting/weekend-scripter-use-powershell-to-create-users-in-active-directory/ | 2015-04-19 | yes | CSV → hashtable splat → `New-ADUser` inside `Try`/`Catch`/`Finally` with `$ErrorActionPreference = "Stop"`, then reset to `SilentlyContinue` |

Supporting verbatim quotes (all in `corpus.json`):

- B1: *"There are a couple of options available to you for querying Active Directory
  from the Windows PowerShell prompt."*; *"LDAP Search Filter Syntax is defined in RFC
  2254 and is represented by Unicode strings."*; *"It is also best to submit the
  credentials in a user principal name (UPN) manner as well."*
- B2: *"We used the Import-Csv cmdlet and read the CSV file and created the users in
  Active Directory."*; the code lines `$User = $ADSI.create($Class,$cnuser)`,
  `$User.put("userPassword", $($strUser.Password))`,
  `$User.put("SamaccountName", $($strUser.user))`.
- B3: *"objConnection.Properties("Encrypt Password") = TRUE"*;
  *"objConnection.Properties("ADSI Flag") = 3"*; *"Setting Encrypt Password to True
  simply tells the script to encrypt the password when sending it across the network;
  by default, this value is set to False."*; *"As for the password, we've hard-coded the
  password into the script for educational purposes."*
- B4: *"There is no way using the GUI to identify all of the indirect group
  memberships."*; *"All of that has changed with .NET Framework 3.5 because of the
  introduction of a new class."*
- B5: *"Because I expect the script to run into a few issues (for example, I do not
  check for duplicate account names), I use Try/ Catch/ Finally."*; *"The reason for
  setting the error action to SilentlyContinue, is that I do not check for the length
  of first names when I use SubString to select only the first two letters."*; code
  line `$ErrorActionPreference = "Stop"`.

**What the harvest shows about the era.** Four of the five posts (2005–2011) reach AD
through ADSI / `DirectorySearcher` / ADO / AccountManagement — all ADSI-lineage, all
Windows-only. The one 2015 post uses the RSAT `New-ADUser` cmdlet instead. The blog
covers: LDAP filter syntax and the `[ADSISearcher]` accelerator (B1), bulk creation and
password-at-create (B2), alternate credentials (B3), transitive group membership (B4),
error handling (B5). It does **not** cover paged/ranged retrieval, LDAPS, or
`unicodePwd` — those topics are absent from the fetched posts.

## 3. Community prior art (tier 3 — style/idiom only, never a semantics source)

Licence and commit SHA recorded per V7; nothing was copied. All facts are in
`corpus.json` (repo landing pages + `api.github.com` rows).

| Repo | Licence | Default branch | Latest commit (SHA, date) | Stars | What it is (README) | Last push |
|---|---|---|---|---|---|---|
| lazywinadmin/AdsiPS | MIT | master | `481de55e87a185a6ee6c1d01d0f811f2da28f680`, 2020-10-14 | 207 | "PowerShell module to interact with Active Directory using the .NET Framework (ADSI, System.DirectoryServices namespace,...)" | 2020-10-28 |
| lazywinadmin/LazyWinAdmin_GUI | MIT | master | (not fetched) | 516 | "PowerShell Script that generates a GUI/WinForms loaded with tons of functions" | 2019-01-15 |
| lazywinadmin/Monitor-ADGroupMembership | MIT | master | (not fetched) | 275 | "PowerShell script to monitor Active Directory groups and send an email when someone is changing the membership" | 2019-11-28 |
| lazywinadmin/PowerShell | MIT | master | (not fetched) | 2914 | "PowerShell functions and scripts (Azure, Active Directory, SCCM, SCSM, Exchange, O365, ...)" | 2026-10-14 |
| jborean93/PSOpenAD | MIT | main | `68d308645f6971f4f5aa0edbfcb204114ef191f9`, 2026-12-15 | 145 | "Cross-platform PowerShell module alternative to Microsoft's Active Directory module" (C#) | 2026-12-15 |

Verbatim:

- AdsiPS README: *"AdsiPS is a PowerShell module to interact with Active Directory using
  the .NET Framework (ADSI, System.DirectoryServices namespace,...)"* and *"Note: This
  module currently only works on Windows Operating Systems."*
- PSOpenAD README: *"PSOpenAD aims to be a cross-platform PowerShell module alternative
  to Microsoft's Active Directory module, enhancing AD management with modern
  capabilities."*; requirements *"PowerShell v7.4 or newer"*.
- `api.github.com/repos/lazywinadmin/AdsiPS`: `"spdx_id": "MIT"`,
  `"default_branch": "master"`, `"archived": false`, `"pushed_at":
  "2020-10-28T17:27:21Z"`.
- `api.github.com/repos/jborean93/PSOpenAD`: `"spdx_id": "MIT"`, `"language": "C#"`,
  `"pushed_at": "2026-12-15T03:47:33Z"`.
- `api.github.com/users/lazywinadmin/repos?per_page=100`: 68 public repos; the plan's
  three extra leads exist (LazyWinAdmin_GUI, Monitor-ADGroupMembership, PowerShell).

**What could not be verified here:** the AdsiPS function/cmdlet names (the repo's
`docs/doc_functions.md` was not fetched) and the internals of either module. No
statement is made about their cmdlet surface beyond the README text above.
Monitor-ADGroupMembership is a monitoring script, not a directory-client library, so it
is prior art for a *use case*, not for an API design.

## 4. "Do not imitate" list

Each item is a pattern seen in the fetched source, with the citation behind the
"do not".

1. **`[ADSI]"LDAP://…"` + `.put("userPassword", …)` + `.setInfo()` for creation.**
   Seen at tier 2 in B2. Do not imitate: the ADSI object is COM (tier 1: *"a set of COM
   interfaces"*; *"client applications using ADSI may be written and run on Windows"*),
   and writing `userPassword` over a plain LDAP bind contradicts the documented rule
   that `unicodePwd` may be modified only on a protected connection (SA-1 evidence in
   `ad-attributes.md` §2). No cross-platform path, no TLS rule.
2. **`DirectorySearcher` / `[ADSISearcher]` as the search surface.** B1, tier 2. The
   class *"use[s] the Active Directory Services Interfaces (ADSI) technology"* (tier 1),
   so same Windows-only problem; a module that wants portability uses
   `System.DirectoryServices.Protocols` search requests. Do not echo `[ADSISearcher]`
   in help examples.
3. **Unbounded `.FindAll()` result sets.** B1 calls `FindAll()` straight to the
   pipeline; nothing in the post asks for paging or a size cap. Do not imitate: the
   platform has an explicit paged-results control
   (`LDAP_PAGED_RESULT_OID_STRING | 1.2.840.113556.1.4.319`, SA-1 corpus) and RSAT
   exposes `-ResultPageSize`/`-ResultSetSize` on its search cmdlets (SA-2 corpus).
4. **ADO `ADsDSOObject` with credentials in script text.** B3 software-hardcodes
   `User ID`/`Password`/`ADSI Flag = 3`; the post itself says *"that's not the way we
   recommend that you do things"*. Do not imitate the pattern; accept a `PSCredential`
   (as every RSAT cmdlet does: `-Credential <PSCredential>`).
5. **A third directory stack (`System.DirectoryServices.AccountManagement`
   `UserPrincipal`).** B4. It is another ADSI-ecosystem API, Windows-only for the same
   reason, and would add a dependency IdEntity does not need; the transitive-membership
   problem is solved with an LDAP matching rule (SA-1 corpus:
   `1.2.840.113556.1.4.1941`, LDAP_MATCHING_RULE_IN_CHAIN).
6. **`$ErrorActionPreference = "Stop"` … reset to `SilentlyContinue` to hide known
   errors.** B5. The author states the `SilentlyContinue` exists to suppress
   data-quality failures. A module should surface per-object errors (and keep RSAT's
   confirm/WhatIf behaviour — SA-2 corpus) rather than silence them globally.
7. **Shipping a module whose README itself says it is Windows-only (AdsiPS).** The
   README's own *"currently only works on Windows Operating Systems"* is the
   constraint IdEntity exists to avoid; do not inherit ADSI-era function shapes,
   VBScript-style `Put`/`InvokeSet` verbs, or WinForms/GUI helpers from the
   lazywinadmin family (LazyWinAdmin_GUI is a WinForms GUI, tier 3).

## 5. Existing-artifact note (for SA-4, not a full audit)

Read `docs/COMPARISON.md` and `docs/MIGRATION.md` to connect the archaeology to what
IdEntity claims. Points an auditor should chase (none resolved here):

- **docs/COMPARISON.md** says PSOpenAD uses *"its own managed client (TCP + SslStream +
  BER)"*. This leg verified the repo exists, is MIT, C#, active (commit
  `68d308645f6971f4f5aa0edbfcb204114ef191f9`), and calls itself *"Cross-platform
  PowerShell module alternative to Microsoft's Active Directory module"*. The transport
  claim is not confirmed or contradicted by anything fetched here — verify against
  PSOpenAD's own docs.
- **docs/COMPARISON.md** states PSOpenAD *"uses the `OpenAD` noun prefix"*. Cmdlet
  names were not fetched this leg; verify from the PSOpenAD cmdlet TOC before SA-4
  marks it verified.
- **docs/MIGRATION.md** maps `Set-ADAccountPassword` to `-New` / `-Old`. RSAT's own
  contract (SA-2, `cmdlet:Set-ADAccountPassword` row) is `-NewPassword` and
  `-OldPassword`; worth an SA-4 entry about IdEntity's parameter naming deviating from
  RSAT while claiming parity.
- **docs/MIGRATION.md** says `Search-ADAccount` is *"not implemented"*. True for
  `src/Public/` (SA-2 measured list), and note RSAT's `Search-ADAccount` has no
  `-Filter`/`-Identity` — it selects status with switches (SA-2 corpus), so the
  suggested substitute (`Get-AdUser -Filter 'Enabled -eq $false'`) is reasonable but
  not a parameter-for-parameter equivalent.
- **docs/VALIDATION.md** says *"46 exported cmdlets (32 AD + 14 Entra)"*; the files in
  `src/Public/` measure 33 AD + 13 Entra (noted in SA-2 `rsat-parity.md`). Not an ADSI
  matter, but it belongs in the same SA-4 sweep.

## 6. Copies

`corpus.json` rows this leg added: `adsi:status` ×3 (tier 1), `prior-art:*` ×7
(tier 3, including the four `api.github.com` rows), `blog:*` ×5 (tier 2). `sources.md`
is rendered from it (canonical; do not hand-edit).
