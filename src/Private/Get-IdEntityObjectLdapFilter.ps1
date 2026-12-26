#Requires -Version 7.4

function Get-IdEntityObjectLdapFilter {
<#
.SYNOPSIS
    Builds the LDAP search plan for an -Identity value: the filter to use, or
    a base-DN base search when the identity IS a distinguished name.

.DESCRIPTION
    Identity forms (RSAT ActiveDirectory semantics):

      - GUID ('36238110-...' or '{...}') -> (objectGuid=\xx...) with the raw
        GUID bytes escaped per RFC 4515.
      - SID ('S-1-5-21-...')             -> (objectSid=\xx...).
      - Distinguished name (starts with CN=/OU=/DC=) -> base search on the DN
        itself (Scope Base, filter (objectClass=*)).
      - Anything else                    -> (<NameAttribute>=value), typically
        sAMAccountName (users/groups/computers) or name (OUs/objects).

    Returns a hashtable: @{ Filter; Base; Scope }.
#>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Identity,
        [Parameter(Mandatory)]
        [string]$NameAttribute,
        [Parameter()]
        [string]$Base
    )
    process {
        $guidPattern = '^\{?([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})\}?$'
        $sidPattern = '^S-\d{1,3}-\d{1,15}(?:-\d{1,10})+$'

        if ($Identity -match $guidPattern) {
            $guid = [System.Guid]::new($Matches[1])
            $escaped = ($guid.ToByteArray() | ForEach-Object { '\{0:x2}' -f $_ }) -join ''
            return @{ Filter = "(objectGuid=$escaped)"; Base = $Base; Scope = 'Subtree' }
        }
        if ($Identity -match $sidPattern) {
            $sidBytes = ConvertTo-AdSecurityIdentifierBinary -Sid $Identity
            $escaped = ($sidBytes | ForEach-Object { '\{0:x2}' -f $_ }) -join ''
            return @{ Filter = "(objectSid=$escaped)"; Base = $Base; Scope = 'Subtree' }
        }
        if ($Identity -match '^(?i)(CN|OU|DC)=') {
            return @{ Filter = '(objectClass=*)'; Base = $Identity; Scope = 'Base' }
        }
        $escapedName = ConvertTo-IdEntityLdapEscapedString -Value $Identity
        return @{ Filter = "($NameAttribute=$escapedName)"; Base = $Base; Scope = 'Subtree' }
    }
}
