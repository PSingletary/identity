#Requires -Version 7.4

function Get-IdEntityObjectClassFilter {
<#
.SYNOPSIS
    Returns the LDAP filter fragment that selects objects of one AD object
    class, suitable to splice into an (& ...) filter.
.DESCRIPTION
    Uses objectCategory where AD defines one (person for users, group,
    computer, organizationalUnit). objectCategory=person keeps computer
    accounts - whose objectClass chain includes 'user' - out of user results.
    Any other class name falls back to (objectClass=<name>) with the name
    LDAP-escaped.
#>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string]$ClassName
    )
    process {
        switch ($ClassName.ToLowerInvariant()) {
            'user' { return '(&(objectCategory=person)(objectClass=user))' }
            'group' { return '(objectCategory=group)' }
            'computer' { return '(objectCategory=computer)' }
            'organizationalunit' { return '(objectCategory=organizationalUnit)' }
            default {
                $escaped = ConvertTo-IdEntityLdapEscapedString -Value $ClassName
                return ('(objectClass={0})' -f $escaped)
            }
        }
    }
}
