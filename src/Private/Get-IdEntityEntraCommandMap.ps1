#Requires -Version 7.4

function Get-IdEntityEntraCommandMap {
<#
.SYNOPSIS
    The explicit Microsoft Graph -> Microsoft.Entra command and parameter
    name map used by the Entra backend seam.

.DESCRIPTION
    Returns a hashtable keyed by the canonical Microsoft Graph SDK cmdlet
    name. Each value is:

        @{ Entra = '<Entra cmdlet name>'; Parameters = @{ <graphName> = <entraName> } }

    Parameters is optional and lists only the Graph -> Entra renames that are
    actually required (PowerShell parameter binding is case-insensitive, so
    case-only differences need no entry). A mapping to the empty string ('')
    means the Graph-only parameter has no Entra equivalent and is dropped
    when the Entra backend is used (e.g. ConsistencyLevel, which only exists
    for Graph $search).

    There is deliberately no wildcard '-Mg' -> '-Entra' translation: an
    unknown Graph command name resolves to nothing and fails with
    IdEntityEntraCommandNotFound rather than guessing an Entra name.
#>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param()
    process {
        return @{
            'Get-MgUser'                              = @{
                Entra      = 'Get-EntraUser'
                Parameters = @{ Search = 'SearchString'; ConsistencyLevel = '' }
            }
            'Update-MgUser'                           = @{ Entra = 'Set-EntraUser' }
            'New-MgUser'                              = @{ Entra = 'New-EntraUser' }
            'Remove-MgUser'                           = @{ Entra = 'Remove-EntraUser' }
            'Get-MgGroup'                             = @{
                Entra      = 'Get-EntraGroup'
                Parameters = @{ Search = 'SearchString'; ConsistencyLevel = '' }
            }
            'New-MgGroup'                             = @{ Entra = 'New-EntraGroup' }
            'Remove-MgGroup'                          = @{ Entra = 'Remove-EntraGroup' }
            'New-MgGroupMember'                       = @{
                Entra      = 'New-EntraGroupMember'
                Parameters = @{ DirectoryObjectId = 'MemberId' }
            }
            'Remove-MgGroupMemberDirectoryObjectByRef' = @{
                Entra      = 'Remove-EntraGroupMember'
                Parameters = @{ DirectoryObjectId = 'MemberId' }
            }
            'Get-MgAuditLogSignIn'                    = @{ Entra = 'Get-EntraAuditSignInLog' }
            'Get-MgServicePrincipal'                  = @{
                Entra      = 'Get-EntraServicePrincipal'
                Parameters = @{ Search = 'SearchString'; ConsistencyLevel = '' }
            }
            'Connect-MgGraph'                         = @{ Entra = 'Connect-Entra' }
        }
    }
}
