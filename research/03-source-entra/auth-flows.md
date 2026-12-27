# Auth flows — Connect-MgGraph parameters, app registration, disk state, teardown

Stream ENTRA, leg SA-1-Module-Landscape (plan §2B auth surface). Every name below is enumerated from a live page fetched 2026-12-27 (pages listed in `corpus.json` / `sources.md`). Quotes are verbatim (<= 60 words); dates are the page's own last-updated date, `unknown` if none shown.

## 0. Connect-MgGraph — full parameter enumeration (V13)

Source: `https://learn.microsoft.com/en-us/powershell/module/microsoft.graph.authentication/connect-mggraph` (tier 1, last updated `unknown`). Module: `Microsoft.Graph.Authentication`; TOC: `https://learn.microsoft.com/en-us/powershell/module/microsoft.graph.authentication/`.

The page states: "Microsoft Graph PowerShell supports two types of authentication: delegated and app-only access."

Parameters enumerated from the page's `## Parameters` section (18 total; aliases from each parameter's "Aliases" row; types as displayed):

| Parameter | Type | Aliases | Purpose quoted from page |
|---|---|---|---|
| `-AccessToken` | SecureString | — | "Specifies a bearer token for Microsoft Graph service. Access tokens do timeout and you'll have to handle their refresh." |
| `-Break` | SwitchParameter | — | "Wait for .NET debugger to attach" |
| `-Certificate` | X509Certificate2 | — | "An X.509 certificate supplied during invocation." |
| `-CertificateSubjectName` | String | CertificateSubject, CertificateName | "The subject distinguished name of a certificate. The Certificate will be retrieved from the current user's certificate store." |
| `-CertificateThumbprint` | String | — | "The thumbprint of your certificate. The Certificate will be retrieved from the current user's certificate store." |
| `-ClientId` | String | AppId, ApplicationId | "The client id of your application." |
| `-ClientSecretCredential` | PSCredential | SecretCredential, Credential | "The PSCredential object provides the application ID and client secret for service principal credentials." |
| `-ClientTimeout` | Double | — | "Sets the HTTP client timeout in seconds." |
| `-ContextScope` | ContextScope | — | "Determines the scope of authentication context. This accepts `Process` for the current process, or `CurrentUser` for all sessions started by user." |
| `-Environment` | String | EnvironmentName, NationalCloud | "The name of the national cloud environment to connect to. By default global cloud is used." |
| `-EnvironmentVariable` | SwitchParameter | — | "Allows for authentication using environment variables configured on the host machine." |
| `-Identity` | SwitchParameter | ManagedIdentity, ManagedServiceIdentity, MSI | "Login using a Managed Identity." |
| `-LoginHint` | String | — | "The login hint (typically a username or email) used to pre-populate the account field during interactive browser authentication." |
| `-NoWelcome` | SwitchParameter | — | "Hides the welcome message." |
| `-Scopes` | String[] | — | "An array of delegated permissions to consent to." |
| `-SendCertificateChain` | Boolean | — | "Include x5c header in client claims when acquiring a token to enable subject name / issuer based authentication using given certificate." |
| `-TenantId` | String | Audience, Tenant | "The id of the tenant to connect to. You can also use this parameter to specify your sign-in audience. i.e., common, organizations, or consumers." |
| `-UseDeviceCode` | SwitchParameter | UseDeviceAuthentication, DeviceCode, DeviceAuth, Device | "Use device code authentication instead of a browser control." |

Parameter sets (syntax blocks on the page): `UserParameterSet (Default)`, `AppCertificateParameterSet`, `IdentityParameterSet`, `AppSecretCredentialParameterSet`, `AccessTokenParameterSet`, `EnvironmentVariableParameterSet`.

**Names the plan brief assumed but the live page does NOT contain** (record as corrections, not as claims):

- There is **no `-All` parameter** on Connect-MgGraph.
- There is **no `-ManagedIdentity` parameter**; the switch is `-Identity`, with `ManagedIdentity` as an alias.
- There is **no `-ClientSecret` parameter**; the parameter is `-ClientSecretCredential` (PSCredential), with aliases `SecretCredential` and `Credential`.
- The doc examples write device code as `-UseDeviceAuthentication` (alias) while the parameter table name is `-UseDeviceCode`; `-CertificateName` in examples is the alias of `-CertificateSubjectName`.

Related cmdlets (same module TOC):

- `Get-MgContext` — `https://learn.microsoft.com/en-us/powershell/module/microsoft.graph.authentication/get-mgcontext` (tier 1, `unknown`): "Get-MgContext is used to retrieve the details about your current session, which include: - ClientID - TenantID - Certificate Thumbprint - Scopes consented to - AuthType: Delegated or app-only - AuthProviderType - CertificateName - Account - AppName - ContextScope - Certificate - PSHostVersion - ClientTimeOut." No parameters.
- `Disconnect-MgGraph` — `https://learn.microsoft.com/en-us/powershell/module/microsoft.graph.authentication/disconnect-mggraph` (tier 1, `unknown`): parameter `-SignOutFromBroker` (switch).

## 1. Delegated interactive browser with the default Graph PowerShell app

**Suits:** a person at a workstation who wants a session in one command; the first flow a newcomer should try. **Needs registered:** nothing by the user — the default "Microsoft Graph PowerShell" app registration is used (`Get-MgContext` sample output: `AppName : Microsoft Graph PowerShell`, `Account : admin@Contoso.com`, `AuthType : Delegated`). Scopes are requested at connect time: "An array of delegated permissions to consent to." (`connect-mggraph`) and the page's example is `Connect-MgGraph -Scopes "User.Read.All", "Group.ReadWrite.All"`. Because permissions "aren't pre-authorized and users must perform one-time request for app permissions depending on their needs" (`microsoftgraph/overview`, 2025-01-13), consent happens on first connect; the Entra docs say "Sign in with an admin account for your tenant, if prompted." (`entra-powershell/navigate-entraps`, 2025-05-13). **Disk:** with the default `CurrentUser` context scope the login is persisted: "sign-in persists across PowerShell sessions because Microsoft Graph PowerShell securely caches the token when using the default `CurrentUser` context scope." (`authentication-commands`, 2026-05-06). The exact file path is NOT documented on any fetched page (U-4). **Teardown:** `Disconnect-MgGraph`; "This clears the persisted MSAL token cache from disk when using CurrentUser context scope, as well as removing the in-memory token cache and authentication record." (`disconnect-mggraph`). On Windows add `-SignOutFromBroker` to also clear the shared WAM broker store (same page: "note that the broker store is shared at the OS level, so this can also sign you out of other broker-enabled applications").

## 2. Delegated device code (`-UseDeviceCode`)

**Suits:** headless/remote sessions (SSH, server core, jump host) where no browser opens locally; the sign-in is completed on another device. **Needs registered:** same as flow 1 (default app, requested scopes); the doc example is `Connect-MgGraph -Scopes "User.Read.All", "Group.ReadWrite.All" -UseDeviceAuthentication` (`authentication-commands`, 2026-05-06; parameter name `-UseDeviceCode`, alias `UseDeviceAuthentication`, per `connect-mggraph`). **Disk:** same token-cache persistence rules as flow 1 — current process only with `-ContextScope Process` ("limits the authentication context to the current PowerShell session instead of persisting it for the user across all sessions", `authentication-commands`), otherwise persisted for the user. **Teardown:** `Disconnect-MgGraph` (and `-SignOutFromBroker` on Windows).

## 3. Delegated with your own access token (`-AccessToken`)

**Suits:** a caller that already obtained a token elsewhere and only wants the SDK to call Graph; not a newcomer flow. **Needs registered:** whatever produced the token (outside this doc). **Disk:** page says only "Access tokens do timeout and you'll have to handle their refresh." (`connect-mggraph`); no cache statement either way (U-6). **Teardown:** the token expires; `Disconnect-MgGraph` ends the context. Docs list it as one of "three ways to allow delegated access" (`authentication-commands`): `Connect-MgGraph -AccessToken $AccessToken`.

## 4. Delegated with a custom app registration (`-ClientId`, `-TenantId`)

**Suits:** teams that need to "isolate and limit the consent permissions granted for Microsoft Graph PowerShell usage" (`authentication-commands`, 2026-05-06). **Needs registered** (verbatim steps, same page): Entra admin center → App registrations → New Registration; Supported account types "Accounts in this organization directory"; Redirect URI = **Public client/native** with URI `http://localhost`, plus "An additional Redirect URI is required for Windows Authentication Manager (WAM) broker-based sign-in that will be added subsequently." — add `ms-appx-web://Microsoft.AAD.BrokerPlugin/<YOUR_APP_CLIENT_ID>`; then in Enterprise applications set "Assignment required?" to **Yes** and assign users/groups. Connect with `Connect-MgGraph -ClientId <YOUR_NEW_APP_ID> -TenantId <YOUR_TENANT_ID>`; `-Scopes` can still be requested. **Without the portal:** create the app via Graph (`POST /applications`, 201 Created; body "must contain displayName, which is a required property."; permissions table: delegated work/school least `AppRegistration.Create`, higher `Application.ReadWrite.All`; application least `AppRegistration.Create`, higher `Application.ReadWrite.OwnedBy`, `Application.ReadWrite.All` — `https://learn.microsoft.com/en-us/graph/api/application-post-applications?view=graph-rest-1.0`, last updated 2026-04-16), or use Microsoft's own SDK script (`https://learn.microsoft.com/en-us/powershell/microsoftgraph/app-only`, 2024-10-30): `New-MgApplication` (with `-Web @{ RedirectUris="http://localhost"; }`, `-RequiredResourceAccess` citing Graph appId `00000003-0000-0000-c000-000000000000`, `-KeyCredentials`) then `New-MgServicePrincipal -AppId $appRegistration.AppId` (service principal), then admin consent at `https://login.microsoftonline.com/<tenant>/adminconsent?client_id=<appId>`. That script authenticates first as an admin with `Connect-MgGraph -Scopes "Application.ReadWrite.All User.Read"`. **Disk:** same persistence as flow 1 (ContextScope rules, `authentication-commands`). **Teardown:** `Disconnect-MgGraph`; removing/recycling the app registration is not covered by any fetched page (open).

## 5. App-only with a certificate (`-ClientId -TenantId -CertificateThumbprint | -CertificateSubjectName | -Certificate`)

**Suits:** unattended scripts and automation; app-only "grants permissions directly to an application, and requires an administrator to consent to the required permission scopes." (`app-only`, 2024-10-30). **Needs registered:** an app registration with your certificate's public key ("A certificate to use as a credential for the application. This certificate can be a self-signed certificate or a certificate from an authority." — `app-only`), its service principal, and the application permissions plus admin consent. The certificate is loaded from the `Cert:\CurrentUser\My` or `Cert:\LocalMachine\My` store (`authentication-commands` calls these "either `Cert:\CurrentUser\My` or `Cert:\LocalMachine\My`"; verbatim sentence: "Ensure the certificate you're using is present in either certificate store before calling Connect-MgGraph.", 2026-05-06). Connect example from `app-only`: `Connect-MgGraph -ClientID YOUR_APP_ID -TenantId YOUR_TENANT_ID -CertificateName YOUR_CERT_SUBJECT` (or `-CertificateThumbprint`); the returned context shows `AuthType : AppOnly`, `ContextScope : Process` in that example (but see U-5 — not stated as a default rule). `-SendCertificateChain` exists for subject-name/issuer-based auth (`connect-mggraph`). **Disk:** no cache path documented; the sample app-only context shows `ContextScope : Process`, which the flow-1 quote defines as session-only; do not assume app-only persists (U-5). **Teardown:** `Disconnect-MgGraph` (example script ends with it); rotate/remove the key in the app registration (procedure not in fetched pages).

## 6. App-only with a client secret (`-ClientSecretCredential`)

**Suits:** "when you need interactions in the background without a user to sign in." (`authentication-commands`, 2026-05-06). **Needs registered:** app registration + service principal + application permission + admin consent, and a client secret; the page builds it as `$ClientSecretCredential = New-Object -TypeName System.Management.Automation.PSCredential -ArgumentList $ApplicationClientId, $SecureClientSecret` then `Connect-MgGraph -TenantId $TenantId -ClientSecretCredential $ClientSecretCredential`. **Microsoft's stated guidance on client secrets as fetched:** only "It's recommended to use PowerShell 7 and above when using client secret credentials, as it provides improved security features and better compatibility with modern authentication methods." (`authentication-commands`). The "why not client secrets" guidance asked for in the brief was **not found** on any fetched page; the separate app-only walkthrough just makes a certificate its prerequisite ("A certificate to use as a credential for the application.", `app-only`). Recorded as U-7, not asserted. **Disk:** same ContextScope rules as other flows; no app-only cache statement. **Teardown:** `Disconnect-MgGraph`; rotate the secret in Entra (procedure not in fetched pages).

## 7. Managed identity (`-Identity`; user-assigned also `-ClientId`)

**Suits:** code running on an Azure resource where a managed identity can be assigned — "Eliminate the need to manage credentials by allowing the module to obtain access tokens for Microsoft Entra resources that are protected by Microsoft Entra ID. The identity is managed by the Microsoft Entra platform and does not require you to provision or rotate any secrets." (`authentication-commands`, 2026-05-06). **Needs registered:** the managed identity on the host (system-assigned: "Uses an automatically managed identity on a service instance"; user-assigned: `Connect-MgGraph -Identity -ClientId "<USER_ASSIGNED_MANAGED_IDENTITY_CLIENT_ID>"`, same page), plus Graph app permissions granted to that identity's service principal (the page does not spell out the grant step). The Entra module overview adds that Entra PowerShell "supports running Microsoft Entra PowerShell using your own service principal or user-assigned managed identity." (`entra-powershell/overview`, 2025-02-12). **Disk:** no cache statement on fetched pages. **Teardown:** `Disconnect-MgGraph`; managed identity itself is removed on the Azure resource (not in fetched pages).

## 8. Environment / sovereign cloud (`-Environment`)

`Connect-MgGraph` "targets the global public cloud" by default (`connect-mggraph`). `Get-MgEnvironment` lists `Global`, `China`, `USGov`, `USGovDoD`, `BleuCloud`, `DelosCloud`, `GovSGCloud` with endpoints (`authentication-commands`, 2026-05-06). Sovereign clouds "require you to register a custom application. You can't use the default Microsoft Graph PowerShell application in these environments." (same page) and require an extra redirect URI `ms-appx-web://Microsoft.AAD.BrokerPlugin/<YOUR_APP_CLIENT_ID>`; `Set-MgGraphOption -DisableLoginByWAM $true` is documented when the WAM popup hangs. Suits admins of national clouds; otherwise N/A.

## 9. Entra module surface (alternative)

`Connect-Entra` is the Entra-module equivalent: "Specify the permissions in the `Connect-Entra` cmdlet." with example `Connect-Entra -Scopes 'User.Read.All'` (`entra-powershell/navigate-entraps`, 2025-05-13); "Microsoft Entra PowerShell supports two types of authentication: delegated access and app-only access." (same page). An app-only page for Entra exists (`https://learn.microsoft.com/en-us/powershell/entra-powershell/app-only-access-auth?view=entra-powershell`, seen in search results, NOT fetched) and the `Connect-Entra` TOC page (`https://learn.microsoft.com/en-us/powershell/module/microsoft.entra.authentication/connect-entra`) was not fetched this leg. **Do not** map Connect-MgGraph parameters to Connect-Entra without fetching that TOC (V13).

## 10. What is written to disk (documented statements only)

- Default context scope `CurrentUser`: "for all sessions started by user" (`connect-mggraph`, `-ContextScope`); "sign-in persists across PowerShell sessions because Microsoft Graph PowerShell securely caches the token when using the default `CurrentUser` context scope." (`authentication-commands`, 2026-05-06).
- `-ContextScope Process`: "limits the authentication context to the current PowerShell session instead of persisting it for the user across all sessions." (`authentication-commands`).
- `Disconnect-MgGraph`: "clears the persisted MSAL token cache from disk when using CurrentUser context scope, as well as removing the in-memory token cache and authentication record." (`disconnect-mggraph`).
- Windows WAM broker store: shared OS-level; `-SignOutFromBroker` "additionally remove cached accounts from the Windows broker (WAM)" and "can also sign you out of other broker-enabled applications (for example Visual Studio, Azure CLI, or Azure PowerShell)" (`disconnect-mggraph`).
- **Not stated on any fetched page: the filesystem path/filename of the MSAL token cache.** The browser/OS certificate store is referenced for certificates ("current user's certificate store", `connect-mggraph`), not tokens.

## 11. Delegated vs application permissions — what the fetched pages say about failure

- Delegated: "An array of delegated permissions to consent to." (`connect-mggraph`); permissions "aren't pre-authorized and users must perform one-time request for app permissions depending on their needs" (`microsoftgraph/overview`). Missing consent / missing scope failure text (e.g. a specific 403 error code) is **not** on the fetched pages — U-6.
- Application (app-only): "App-only access grants permissions directly to an application, and requires an administrator to consent to the required permission scopes." (`app-only`, 2024-10-30).
- The app-only sample asks for delegated scopes to build the registration (`Connect-MgGraph -Scopes "Application.ReadWrite.All User.Read"`) and then switches to certificate app-only for runtime — i.e. registration itself uses delegated admin access.

## 12. Newcomer path without the portal — minimum supported sequence

Every step below is supported by a fetched page:

1. Install: `Install-Module Microsoft.Graph -Scope CurrentUser -Repository PSGallery -Force` (or individual submodules incl. `Microsoft.Graph.Authentication`) — `microsoftgraph/installation`, 2025-03-26.
2. Connect interactively: `Connect-MgGraph -Scopes "User.Read.All", "Group.ReadWrite.All"` — `connect-mggraph` / `authentication-commands`, 2026-05-06.
3. Check who/what you are: `Get-MgContext` (fields incl. `AuthType`, `Scopes`, `ContextScope`) — `get-mgcontext`.
4. For unattended: create the app registration through the SDK (script on `app-only`, 2024-10-30) using `New-MgApplication` + `New-MgServicePrincipal`, open the printed admin-consent URL, then `Connect-MgGraph -ClientId ... -TenantId ... -CertificateName ...`.
5. Sign out: `Disconnect-MgGraph` (add `-SignOutFromBroker` on Windows) — `disconnect-mggraph`.
