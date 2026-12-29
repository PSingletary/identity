# entra-scopes.md — Microsoft Graph permissions per Entra cmdlet

Least-privilege guidance. Scopes apply to delegated sessions
(`Connect-IdEntityEntra -Scopes ...`); application sessions
(`-AppOnly` with certificate/secret) use **application permissions**
granted by admin consent on the app registration — the same permission
string where it is offered in both types, but availability and
admin-consent requirements differ by type (some permissions exist in only
one type, e.g. `User.Read` is delegated-only and `Group.Create` is
application-only).

Every `*-Entra*` name in the Cmdlet column is an **IdEntity** cmdlet; the
Graph command column names the Microsoft Graph SDK cmdlet IdEntity calls.
With `-UseEntraModule` the same call is translated through IdEntity's
explicit command map (`Get-IdEntityEntraCommandMap`) to the
`Microsoft.Entra.*` equivalent — `Get-MgUser` → `Get-EntraUser`,
`Update-MgUser` → `Set-EntraUser`, `Get-MgAuditLogSignIn` →
`Get-EntraAuditSignInLog`, `Remove-MgGroupMemberDirectoryObjectByRef` →
`Remove-EntraGroupMember`, and so on.

| Cmdlet | Graph command | Least-privilege delegated scope | Application permission |
|---|---|---|---|
| `Get-EntraUser` (read) | `Get-MgUser` | `User.Read.All` for full profile reads; `User.ReadBasic.All` for basic list reads; `User.Read` for the signed-in user | `User.Read.All` |
| `New-EntraUser` | `New-MgUser` | `User.Create` | `User.Create` |
| `Set-EntraUser` | `Update-MgUser` | `User.ReadUpdate.All` | `User.ReadUpdate.All` |
| `Remove-EntraUser` | `Remove-MgUser` | `User.ReadWrite.All` | `User.ReadWrite.All` |
| `Set-EntraUserPassword` | `Update-MgUser -PasswordProfile` | `User-PasswordProfile.ReadWrite.All` + User Administrator role (Privileged Authentication Administrator for admin targets) | `User-PasswordProfile.ReadWrite.All` + at least the User Administrator role |
| `Get-EntraGroup` | `Get-MgGroup` | `Group.Read.All` (practical choice; the live least row is `Group-NestingSupport.ReadWrite.All`) | `Group.Read.All` |
| `New-EntraGroup` | `New-MgGroup` | `Group.ReadWrite.All` | `Group.Create` |
| `Remove-EntraGroup` | `Remove-MgGroup` | `Group.ReadWrite.All` | `Group.ReadWrite.All` |
| `Add-EntraGroupMember` / `Remove-EntraGroupMember` | `New-MgGroupMember` / `Remove-MgGroupMemberDirectoryObjectByRef` | `GroupMember.ReadWrite.All` (`User.Read.All` optional — display resolution only) | `GroupMember.ReadWrite.All` for user members; device members also need `Device.Read.All` / `Device.ReadWrite.All`, orgContact members `OrgContact.Read.All`, servicePrincipal members `Application.ReadWrite.All` |
| `Get-EntraServicePrincipal` | `Get-MgServicePrincipal` | `Application.Read.All` | `Application.Read.All` |
| `Get-EntraSignInLog` | `Get-MgAuditLogSignIn` | `AuditLog.Read.All` + a role that supports `signin-list`: Global Reader, Reports Reader, Security Administrator, Security Operator, or Security Reader | `AuditLog.Read.All` |
| `Get-AdHybridUser` | `Get-MgUser` (read only) | `User.Read.All` for full profile reads (`User.ReadBasic.All` for basic list reads) | `User.Read.All` |

Notes:

- The Graph SDK requests scopes at connect time (`Connect-IdEntityEntra
  -Scopes` drives consent); pass exactly what the table above needs instead
  of broad defaults.
- `Set-EntraUserPassword` writes the `passwordProfile` property — that is
  **not** the `resetPassword` action. `resetPassword` is a different flow:
  delegated-only (`UserAuthenticationMethod.ReadWrite.All`), with
  Authentication Administrator / Privileged Authentication Administrator
  (or User/Helpdesk/Password Administrator for non-admin targets), and not
  supported for application permissions. Delegated `passwordProfile` writes
  need the User Administrator role; app-only writes need at least the User
  Administrator role in addition to the application permission.
- App-only registration: **the module recommends certificate thumbprint
  auth over client secrets** for anything long-lived. This is IdEntity's
  operational recommendation, not a rule stated on the Microsoft pages we
  cite (the app-only walkthrough only makes a certificate a prerequisite
  for its flow). Rotate secrets if you must use them and store them in a
  vault, never in scripts. The app-only flows (`-CertificateThumbprint`,
  `-ClientSecret` → `-ClientSecretCredential`) are unchanged.
- Device code: `Connect-IdEntityEntra -UseDeviceCode` passes `UseDeviceCode`
  to the backend connect cmdlet (the Graph parameter name; the Entra
  connect cmdlet mirrors it). It requires a backend whose connect cmdlet
  accepts `UseDeviceCode` or one of its aliases — Microsoft.Graph 2.42.0
  and Microsoft.Entra 1.3.0 both do. If the loaded SDK does not, the call
  fails with `IdEntityEntraParameterUnsupported` instead of silently
  dropping the switch; the other auth-flow parameters (`ClientSecretCredential`,
  `CertificateThumbprint`, `ClientId`, `TenantId`, `Environment`, `Scopes`,
  `NoWelcome`) fail the same way when they cannot bind.
- `-SearchString` on `Get-EntraUser` is sent as `Search` (a `$search`
  expression over `displayName`, `userPrincipalName`, and `mail`) plus
  `ConsistencyLevel = 'eventual'` on the Graph backend, and as
  `SearchString` on the `Microsoft.Entra` backend. `-Filter` is passed
  through unchanged as raw OData.
