# MIGRATION.md — From RSAT ActiveDirectory, AzureAD, and MSOnline

## Parameter conventions

| RSAT / legacy | IdEntity | Notes |
|---|---|---|
| `-Server <dc>` on every cmdlet | `Connect-AdDirectory` once, then everything uses the session | Sessions are pooled per server+auth; `Connect-AdDirectory` performs the TLS negotiation and discovery once |
| `-Credential` on every cmdlet | `-Credential` on `Connect-AdDirectory` only | Also `Negotiate` reuses the current Kerberos ticket (`kinit`) on macOS/Linux |
| implicit DC discovery | `Connect-AdDirectory -Domain corp.example.com` | DNS SRV `_ldap._tcp.dc._msdcs.<domain>`, pure .NET UDP |
| `-Properties *` | `-Properties *` | same; also accepts comma-separated strings |

## RSAT ActiveDirectory → IdEntity

| RSAT cmdlet | IdEntity cmdlet | Differences |
|---|---|---|
| `Get-ADUser` | `Get-AdUser` | same `-Identity` (name/DN/GUID/SID), `-Filter`, `-LdapFilter`, `-Properties`, `-SearchBase`, `-SearchScope`, `-ResultSetSize`; output object carries the same computed properties (`Enabled`, etc.) |
| `New-ADUser` | `New-AdUser` | `-AccountPassword` (SecureString) creates the account enabled; without it the account is created disabled (AD rule) |
| `Set-ADUser` | `Set-AdUser` | same `-Add/-Replace/-Remove/-Clear` hashtable parameters plus convenience parameters |
| `Set-ADAccountPassword` | `Set-AdAccountPassword` | `-New` required; add `-Old` for self-change semantics (Delete+Add); resets require LDAPS or a Kerberos-sealed session |
| `Enable-ADAccount` / `Disable-ADAccount` | `Enable-AdAccount` / `Disable-AdAccount` | read-modify-write of the ACCOUNTDISABLE bit; never clobbers other flags |
| `Unlock-ADAccount` | `Unlock-AdAccount` | `lockoutTime = 0` |
| `Get-ADGroup` | `Get-AdGroup` | same computed `GroupCategory`/`GroupScope` |
| `New-ADGroup` | `New-AdGroup` | `-GroupScope` / `-GroupCategory` identical vocabulary |
| `Get-ADGroupMember` | `Get-AdGroupMember` | `-Recursive` uses the transitive-evaluation matching rule and flattens nested groups; ranged retrieval handles >1500-member groups automatically |
| `Add-ADGroupMember` / `Remove-ADGroupMember` | `Add-AdGroupMember` / `Remove-AdGroupMember` | `-Members` accepts identities (name/DN/GUID/SID) |
| `Get-ADComputer` | `Get-AdComputer` | same defaults |
| `Get-ADOrganizationalUnit` | `Get-AdOrganizationalUnit` | |
| `New-ADOrganizationalUnit` | `New-AdOrganizationalUnit` | |
| `Get-ADObject` | `Get-AdObject` | |
| `Set-ADObject` | `Set-AdObject` | same attribute-operation parameters |
| `Move-ADObject` | `Move-AdObject` | `-TargetPath` is the new parent DN |
| `Rename-ADObject` | `Rename-AdObject` | `-NewName` is the RDN value; the CN/OU prefix is preserved |
| `Remove-ADUser/-Group/-Computer/-Object/-OrganizationalUnit` | `Remove-AdUser` etc. | OU: add `-Recursive` for the tree-delete control (1.2.840.113556.1.4.805) |
| `Get-ADRootDSE` | `Get-AdRootDSE` | |
| `Test-ADServiceAccount` etc. (gMSA) | not implemented | roadmap |
| `Search-ADAccount` | not implemented | use `Search-AdDirectory -LdapFilter` with a UAC bitwise filter, or `Get-AdUser -Filter 'Enabled -eq $false'` |
| RSAT `-WhatIf` / `-Confirm` | identical | on every write cmdlet |

## AzureAD module (retired April 2025) → IdEntity Entra cmdlets

| AzureAD cmdlet | IdEntity cmdlet |
|---|---|
| `Connect-AzureAD` | `Connect-IdEntityEntra` |
| `Get-AzureADUser` | `Get-EntraUser` |
| `New-AzureADUser` | `New-EntraUser` |
| `Set-AzureADUser` | `Set-EntraUser` |
| `Remove-AzureADUser` | `Remove-EntraUser` |
| `Set-AzureADUserPassword` | `Set-EntraUserPassword` |
| `Get-AzureADGroup` | `Get-EntraGroup` |
| `New-AzureADGroup` | `New-EntraGroup` |
| `Remove-AzureADGroup` | `Remove-EntraGroup` |
| `Add-AzureADGroupMember` | `Add-EntraGroupMember` |
| `Remove-AzureADGroupMember` | `Remove-EntraGroupMember` |
| `Get-AzureADServicePrincipal` | `Get-EntraServicePrincipal` |

## MSOnline module (retired July 2025) → IdEntity Entra cmdlets

| MSOnline cmdlet | IdEntity cmdlet |
|---|---|
| `Connect-MsolService` | `Connect-IdEntityEntra` |
| `Get-MsolUser` | `Get-EntraUser` |
| `Set-MsolUser` | `Set-EntraUser` |
| `Set-MsolUserPassword` | `Set-EntraUserPassword` |
| `Get-MsolGroup` / `New-MsolGroup` | `Get-EntraGroup` / `New-EntraGroup` |
| `Get-MsolCompanyInformation` | `Get-MgOrganization` (via the Graph SDK) |

## Hybrid workflows (new capability)

```powershell
Connect-AdDirectory -Domain corp.example.com         # on-prem half
Connect-IdEntityEntra -Scopes User.Read.All          # Entra half
Get-AdHybridUser -Identity jdoe                      # both objects side by side
```

`Get-AdHybridUser` matches on `onPremisesSecurityIdentifier` (the synced
objectSid) first, then `userPrincipalName` — built for migration inventories
and audits.
