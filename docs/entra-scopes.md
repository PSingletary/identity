# entra-scopes.md — Microsoft Graph permissions per Entra cmdlet

Least-privilege guidance. Scopes apply to delegated sessions
(`Connect-IdEntityEntra -Scopes ...`); application sessions
(`-AppOnly` with certificate/secret) use **application permissions**
granted by admin consent on the app registration — same permission names,
`Application` type instead of `Delegated`.

| Cmdlet | Graph command | Least-privilege delegated scope | Application permission |
|---|---|---|---|
| `Get-EntraUser` (read) | `Get-MgUser` | `User.Read.All` | `User.Read.All` |
| `New-EntraUser` / `Set-EntraUser` / `Remove-EntraUser` | `New/Update/Remove-MgUser` | `User.ReadWrite.All` | `User.ReadWrite.All` |
| `Set-EntraUserPassword` | `Update-MgUser -PasswordProfile` | `UserAuthenticationMethod.ReadWrite.All` (+ `Directory.AccessAsUser.All` for other users) | `User.ReadWrite.All` + `Directory.AccessAsApp` |
| `Get-EntraGroup` | `Get-MgGroup` | `Group.Read.All` | `Group.Read.All` |
| `New-EntraGroup` / `Remove-EntraGroup` | `New/Remove-MgGroup` | `Group.ReadWrite.All` | `Group.ReadWrite.All` |
| `Add-EntraGroupMember` / `Remove-EntraGroupMember` | `New/Remove-MgGroupMember` | `GroupMember.ReadWrite.All` (plus `User.Read.All` to resolve member identities) | `GroupMember.ReadWrite.All` |
| `Get-EntraServicePrincipal` | `Get-MgServicePrincipal` | `Application.Read.All` | `Application.Read.All` |
| `Get-EntraSignInLog` | `Get-MgAuditLogSignIn` | `AuditLog.Read.All` (needs the *Audit Reader* directory role) | `AuditLog.Read.All` |
| `Get-AdHybridUser` | `Get-MgUser` (read only) | `User.Read.All` | `User.Read.All` |

Notes:

- The Graph SDK requests scopes at connect time (`Connect-MgGraph -Scopes`
  drives consent); pass exactly what the table above needs instead of
  broad defaults.
- App-only registration: **certificate thumbprint auth is strongly
  preferred over client secrets** for anything long-lived; rotate secrets
  if you must use them and store them in a vault, never in scripts.
- Delegated user sessions cannot reset other users' passwords in most
  tenants — expect `Set-EntraUserPassword` to require an app-only session.
