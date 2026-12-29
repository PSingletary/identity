#Requires -Version 7.4

function ConvertTo-IdEntityLdapFilter {
<#
.SYNOPSIS
    Converts an RSAT ActiveDirectory-style -Filter expression to an RFC 4515
    LDAP search filter.

.DESCRIPTION
    Supported syntax (operators are case-insensitive):

        Property -eq|-ne|-like|-notlike|-gt|-ge|-lt|-le 'value' | number | $true | $false | $null
        Expressions combine with -and, -or, -not and parentheses.

    Property names follow the RSAT ActiveDirectory cmdlet vocabulary (Name,
    Surname, Enabled, LockedOut, PasswordNeverExpires, LastLogonDate, ...).
    Unknown names pass through verbatim as raw LDAP attribute names (dashes
    allowed), e.g. msDS-AllowedToDelegateTo.

    Implementation notes:

    - Enabled / PasswordNeverExpires / etc. expand to bitwise userAccountControl
      tests using the LDAP_MATCHING_RULE_BIT_AND rule (1.2.840.113556.1.4.803).
    - LockedOut maps to lockoutTime (>= 1 locked, = 0 unlocked).
    - -gt/-lt are expressed as an inclusive bound plus an inequality exclusion
      (RFC 4511 defines no strict greater/less operators), so the boundary
      value is excluded: -gt -> (&(attr>=v)(!(attr=v))), -lt ->
      (&(attr<=v)(!(attr=v))). -ge/-le stay (attr>=v)/(attr<=v).
    - Date values for timestamp properties (LastLogonDate, PasswordLastSet,
      AccountExpirationDate, ...) are converted to FILETIME integers.
    - String values are escaped per RFC 4515; for -like, * stays a wildcard
      and ? is translated to *.

.EXAMPLE
    ConvertTo-IdEntityLdapFilter -Filter "Name -like 'j*' -and Enabled -eq `$true"
    # -> (&(name=j*)(!(userAccountControl:1.2.840.113556.1.4.803:=2)))
#>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [object]$Filter
    )
    try {
        return [IdEntityFilterParser]::ToLdapFilter($Filter, [IdEntityFilterParser]::GetPropertyMap())
    }
    catch [System.ArgumentException] {
        throw (ConvertTo-IdEntityErrorRecord -Message $_.Exception.Message -ErrorId 'IdEntityInvalidFilter' -Category InvalidArgument -TargetObject $Filter)
    }
}

<#
.SYNOPSIS
    Escapes a value for safe inclusion in an LDAP filter (RFC 4515).

.DESCRIPTION
    ( ) \ * and control characters become \XX hex escapes; leading/trailing
    spaces become \20 (required by AD for indexed lookups). With
    -PreserveWildcards (for -like patterns), * stays a wildcard and ? is
    translated to *.
#>
function ConvertTo-IdEntityLdapEscapedString {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Value,
        [switch]$PreserveWildcards
    )
    [IdEntityFilterParser]::Escape($Value, [bool]$PreserveWildcards)
}
