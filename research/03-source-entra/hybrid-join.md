# Hybrid join — what identifies an object across AD and Microsoft Entra ID

Stream ENTRA, leg SA-4-Portal-Parity-And-Hybrid (PLAN-IdEntity-SOURCE-ENTRA.md §2F). Live sources fetched 2026-12-27 (tier 1), plus the repository files read directly. Dates are each page's own last-updated date. Module-code observations are labelled as *observable in the code* vs *documented as a standard* (V12).

## 1. What the live docs say identifies an object across AD and Entra ID

### 1.1 sourceAnchor / immutableId is the durable identity link

Source: `https://learn.microsoft.com/en-us/entra/identity/hybrid/connect/plan-connect-design-concepts` (last updated 2025-04-09).

- "The sourceAnchor attribute is defined as *an attribute immutable during the lifetime of an object*. It uniquely identifies an object as being the same object on-premises and in Microsoft Entra ID. The attribute is also called **immutableId** and the two names are used interchangeably."
- "The sourceAnchor attribute can only be set during initial installation. If you rerun the installation wizard, this option is read-only. If you need to change this setting, then you must uninstall and reinstall."
- "If the value for sourceAnchor is changed after the object is exported to Microsoft Entra ID, then Microsoft Entra Connect Sync throws an error and doesn't allow any more changes on that object before the issue is fixed and the sourceAnchor is changed back in the source directory."

### 1.2 Which on-premises attribute becomes the sourceAnchor: objectGUID vs ms-DS-ConsistencyGuid

Same page:

- "If you've a single forest on-premises, then the attribute you should use is **objectGUID**. This is also the attribute used when you use express settings in Microsoft Entra Connect and also the attribute used by DirSync."
- "By default, Microsoft Entra Connect (version 1.1.486.0 and older) uses objectGUID as the sourceAnchor attribute. ObjectGUID is system-generated. You can't specify its value when creating on-premises AD objects."
- "Microsoft Entra Connect (version 1.1.524.0 and after) now facilitates the use of ms-DS-ConsistencyGuid as sourceAnchor attribute." Configuration details: "Use ms-DS-ConsistencyGuid as the sourceAnchor attribute for User objects. ObjectGUID is used for other object types." and "For any given on-premises AD User object whose ms-DS-ConsistencyGuid attribute isn't populated, Microsoft Entra Connect writes its objectGUID value back to the ms-DS-ConsistencyGuid attribute in on-premises Active Directory."
- Moving users between forests/domains: "If you move users between forests and domains, then you must find an attribute that doesn't change or can be moved with the users during the move." (objectGUID is not suitable in that case).

### 1.3 The Entra-side property: onPremisesImmutableId, Base64 of the sourceAnchor

Source: `https://learn.microsoft.com/en-us/entra/identity/hybrid/connect/how-to-connect-install-existing-tenant` (last updated 2026-07-02).

- "By default, the SourceAnchor value of an object, for example "abcdefghijklmnopqrstuv==", is the Base64 string representation of the mS-Ds-ConsistencyGUID attribute (or ObjectGUID depending on the configuration) from the on-premises Active Directory object. This value is set as the corresponding ImmutableId in Microsoft Entra ID."
- The Graph user property is `onPremisesImmutableId`: "This property is used to associate an on-premises Active Directory user account to their Microsoft Entra user object." (`https://learn.microsoft.com/en-us/graph/api/resources/user?view=graph-rest-1.0`, last updated 2026-11-02). Advanced-queries table: `onPremisesImmutableId` supports `$filter eq` by default (Default+Advanced) and is not listed for eq Null (`aad-advanced-queries`, last updated 2025-08-29).

### 1.4 Microsoft's matching rules: soft match vs hard match

Same `how-to-connect-install-existing-tenant` page (2026-07-02):

- "There are three attributes used for this process: **userPrincipalName**, **proxyAddresses**, and **sourceAnchor**/ **immutableID**."
- "A match on **userPrincipalName** or **proxyAddresses** is known as a " **soft match**." A match on **sourceAnchor** is known as " **hard match**.""
- "If you matched your objects with a soft match, then the **sourceAnchor** is added to the object in Microsoft Entra ID so a hard match can be used later."
- "When Microsoft Entra ID can't find any object with an ImmutableId that matches the SourceAnchor value, it tries to use the incoming object's userPrincipalName or primary SMTP address to find a match in what's known as a *soft match*."
- "The match is only evaluated for new objects coming from on-premises AD. If you change an existing object so it matches any of these attributes, then you see an error instead."

So: **hard match = sourceAnchor/onPremisesImmutableId; soft match = userPrincipalName or proxyAddresses; the three documented sync-matching attributes are UPN, proxyAddresses and sourceAnchor/immutableID.**

### 1.5 onPremisesObjectIdentifier — NOT a match key; a hard-match security flag

Source: `https://learn.microsoft.com/en-us/entra/identity/hybrid/connect/tshoot-connect-sync-errors` (last updated 2026-07-02). This live page documents the property (it is a cloud-side user property; see §1 of `graph-semantics.md`):

- "Beginning July 1, 2026, Microsoft Entra ID enforces hard match security hardening automatically." Conditions that block a hard match include "The target cloud user has `onPremisesObjectIdentifier` set." (also a privileged Entra role assigned or eligible).
- Recovery: "| `onPremisesObjectIdentifier` already set | Clear `onPremisesObjectIdentifier` to `null`, then rerun synchronization. |"
- A hard match can change it: "The **onPremisesObjectIdentifier** attribute changed as a result of the hard match operation." (DataValidationFailed / IdentityDataValidationFailed scenario).
- The page also notes "The **ImmutableId** attribute, by definition, shouldn't change in the lifetime of the object."

**Conclusion:** the docs name `onPremisesObjectIdentifier` as a hard-match hardening input to clear, not as a key for matching. Do not present it (or `onPremisesSecurityIdentifier`) as the documented sync-matching key. (U-19 in `unverified_claims.md` is updated accordingly: the name is now verified; its role is a hard-match guard.)

### 1.6 Does Graph expose the on-premises objectGUID itself?

Not verified on any fetched page. The `user` resource page (`resources/user`, 2026-11-02) documents `onPremisesImmutableId` (which equals Base64 of a sourceAnchor that *may* be objectGUID or ms-DS-ConsistencyGuid) and lists other on-premises properties, but no property literally named `objectGUID` was found in the fetched text. Do not claim that Graph exposes AD `objectGUID` directly (`unverified_claims.md` U-23). `onPremisesSecurityIdentifier` is documented as the on-premises SID, not GUID: "Contains the on-premises security identifier (SID) for the user that was synchronized from on-premises to the cloud." (user resource, 2026-11-02).

## 2. What IdEntity actually does

### 2.1 Code and comment-based help: `src/Public/Get-AdHybridUser.ps1`

Read in full 2026-12-27 (88 lines). Its documented behaviour (comment-based help, V12: *documented in the module's own help*):

- "Resolves the user over LDAP ... then matches it against Entra ID ... first by onPremisesSecurityIdentifier (the synced objectSid), falling back to userPrincipalName. The output object (IdEntity.AdHybridUser) carries OnPremises (the decoded AD object), Entra (the Graph user), and MatchedOn ('onPremisesSecurityIdentifier', 'userPrincipalName', or 'None')."
- Parameter help: "The SID is matched against the Entra onPremisesSecurityIdentifier, falling back to the userPrincipalName when no synced match exists."

Observable in the code (V12: *observable*):

- AD attributes requested (line 42-44): `objectSid`, `userPrincipalName`, `sAMAccountName`, `displayName`, `givenName`, `sn`, `mail`, `userAccountControl`, `whenCreated`. It does **not** read `objectGUID` or `ms-DS-ConsistencyGuid`.
- Entra lookup 1 (lines 53-63): `Get-MgUser -Filter "onPremisesSecurityIdentifier eq '$sid'" -All`; if any result → `MatchedOn = 'onPremisesSecurityIdentifier'` and takes the first result.
- Entra lookup 2 fallback (lines 64-74): `Get-MgUser -Filter "userPrincipalName eq '$upn'" -All`; if any → `MatchedOn = 'userPrincipalName'`.
- Errors in the Entra call are caught and downgraded to a warning; the AD half is still returned with `Entra = $null` and `MatchedOn = 'None'`.

### 2.2 Is the key documented or a guess?

| Question | Answer |
|---|---|
| Which key does the module use? | `onPremisesSecurityIdentifier` (from the AD `objectSid`), fallback `userPrincipalName`. |
| Is that documented in the module? | Yes — in the function's own comment-based help and `MatchedOn` output contract. |
| Is it documented **by Microsoft as a sync-matching key**? | No. Microsoft documents `userPrincipalName`, `proxyAddresses` and `sourceAnchor`/`immutableId` as the matching attributes, with sourceAnchor/immutableId as the durable hard-match key (`how-to-connect-install-existing-tenant`, 2026-07-02; `plan-connect-design-concepts`, 2025-04-09). `onPremisesSecurityIdentifier` is documented only as a synced property ("syncs the on-premises security identifier (SID)"), not as a matching key. |
| Is the property valid for the `$filter` the module sends? | Yes — the user resource lists `onPremisesSecurityIdentifier` (`resources/user`, 2026-11-02), and the advanced-queries table marks its `eq` as Default+Advanced (works without ConsistencyLevel) and supports `eq` on null with Advanced. |
| Does `Get-AdHybridUser` use objectGUID / ms-DS-ConsistencyGuid / onPremisesImmutableId? | **No** — none is read or queried. |
| Is the fallback UPN match sound? | It is the same attribute family Microsoft calls a "soft match", but the module matches on exact `userPrincipalName eq` against any existing cloud user; Microsoft's soft-match process applies only to incoming sync objects and carries conflict semantics. Treat the module's UPN fallback as a module heuristic (documented in its help), not a Microsoft-guaranteed join. |

### 2.3 `docs/AUTH-MATRIX.md`

Read in full 2026-12-27 (115 lines): it documents authentication type x TLS mode x platform (Ldaps / StartTls / None; Basic / Negotiate / Anonymous / Cert), notes K/C/S/E/P/R, the PowerShell command cheat sheet, and credential retention. **It says nothing about hybrid matching, objectGUID, ms-DS-ConsistencyGuid, immutableId, SID or UPN.** The only IdEntity documentation of the hybrid matching key is the comment-based help in `Get-AdHybridUser.ps1` (plus whatever `docs/` help text repeats it). (V12: matching key is documented in module help; AUTH-MATRIX is silent.)

## 3. Findings and gaps for the implementation

1. **State the matching key in help text:** "matched on onPremisesSecurityIdentifier (AD objectSid); falls back to userPrincipalName". `MatchedOn` already exposes which key hit; help should warn that the fallback is a heuristic.
2. **The documented durable key is not used.** Microsoft's hard-match key is `sourceAnchor`/`onPremisesImmutableId` (Base64 of `ms-DS-ConsistencyGuid`, or `objectGUID` when configured). The module never reads AD `objectGUID` / `ms-DS-ConsistencyGuid` and never filters on `onPremisesImmutableId`. If a tenant needs the hard-match key, that is a separate lookup (AD attribute `ms-DS-ConsistencyGuid` or `objectGUID` → Base64 → `onPremisesImmutableId eq '<base64>'`, documented as a Default+Advanced `eq` filter).
3. **SID match depends on `onPremisesSecurityIdentifier` being populated.** For cloud-only users (no on-prem object) or objects whose SID is absent, only the UPN fallback applies; that is the module's own documented fallback, not a Microsoft matching rule.
4. **`onPremisesObjectIdentifier` is not a matching key** — docs describe it as a hard-match hardening flag (clear to null before re-sync; hard match changes it). Do not use it for joining AD to Entra and do not present it as the `onPremisesImmutableId` equivalent.
5. **`docs/AUTH-MATRIX.md` has no hybrid section** — if portal/hybrid docs are required to explain the join, add a short reference to `Get-AdHybridUser.ps1` help; do not cite AUTH-MATRIX for matching.
6. **Do not claim Graph exposes AD `objectGUID`** — not found on fetched pages (U-23); the usable cloud keys are `onPremisesImmutableId` (hard match) and `userPrincipalName`/`proxyAddresses` (soft match).

## 4. Quoted evidence map (one line per claim)

| Claim | Source (last updated) |
|---|---|
| sourceAnchor = immutableId, immutable for object lifetime, only set at install | `plan-connect-design-concepts` (2025-04-09) |
| objectGUID default for single forest / express / DirSync | `plan-connect-design-concepts` (2025-04-09) |
| Entra Connect 1.1.524.0+ uses ms-DS-ConsistencyGuid for users, objectGUID for other types, writes objectGUID into empty ms-DS-ConsistencyGuid | `plan-connect-design-concepts` (2025-04-09) |
| SourceAnchor = Base64 of mS-Ds-ConsistencyGuid (or ObjectGUID), set as ImmutableId in Entra | `how-to-connect-install-existing-tenant` (2026-07-02) |
| Three matching attributes: UPN, proxyAddresses, sourceAnchor/immutableID; soft vs hard match | `how-to-connect-install-existing-tenant` (2026-07-02) |
| onPremisesImmutableId definition; onPremisesSecurityIdentifier is the synced SID | `resources/user` (2026-11-02) |
| onPremisesImmutableId eq supported by default; onPremisesSecurityIdentifier eq Default+Advanced | `aad-advanced-queries` (2025-08-29) |
| onPremisesObjectIdentifier: hard-match hardening (set blocks match; clear to null), changed by hard match | `tshoot-connect-sync-errors` (2026-07-02) |
| IdEntity matches SID then UPN, records MatchedOn, does not read GUID/immutableId | `src/Public/Get-AdHybridUser.ps1` (read 2026-12-27) |
| AUTH-MATRIX is silent on hybrid matching | `docs/AUTH-MATRIX.md` (read 2026-12-27) |
