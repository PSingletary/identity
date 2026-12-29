#Requires -Version 7.4
<#
.SYNOPSIS
    IdEntity - cross-platform Active Directory (LDAP) and Microsoft Entra ID
    (Microsoft Graph) management for PowerShell 7.4+.

.DESCRIPTION
    IdEntity manages on-premises Active Directory over
    System.DirectoryServices.Protocols (LdapConnection) - no RSAT, no ADSI,
    no Windows-only APIs - and Microsoft Entra ID through the Microsoft Graph
    PowerShell SDK (with the Microsoft.Entra module as an alternative
    backend). All classes and enums live directly in this file because
    PowerShell class definitions cannot be dot-sourced from separate files.

.NOTES
    During development this file dot-sources Private/*.ps1 and Public/*.ps1.
    build.ps1 composes the shippable single-file module from the same source.
#>

Set-StrictMode -Version 3.0

# --- IdEntity: static module code BEGIN (managed) ---

# =============================================================================
# Error model
# =============================================================================

class IdEntityLdapException : System.Exception {
    <#
        Wraps an LDAP failure with the raw LDAP result code (RFC 4511 wire
        code, e.g. 49 invalid credentials, 52 unavailable), the server that
        was contacted, and the DN the operation targeted.

        NOTE: the numeric value is deliberately NOT the .NET ResultCode enum -
        the Unix implementation of that enum carries sequential indices
        (e.g. Unavailable = 28), not the wire codes (52).
    #>
    [int]$ResultCode = 0
    [string]$ServerName
    [string]$DistinguishedName

    IdEntityLdapException() : base() { }
    IdEntityLdapException([string]$message) : base($message) { }
    IdEntityLdapException([string]$message, [System.Exception]$innerException) : base($message, $innerException) { }
}

class IdEntityGraphException : System.Exception {
    <#
        Wraps a Microsoft Graph failure (Microsoft.Graph PowerShell SDK
        ErrorResponseException or Microsoft.Entra equivalent) with the HTTP
        status code, Graph error code, and request id for supportability.
    #>
    [int]$HttpStatusCode
    [string]$ErrorCode
    [string]$RequestId

    IdEntityGraphException() : base() { }
    IdEntityGraphException([string]$message) : base($message) { }
    IdEntityGraphException([string]$message, [System.Exception]$innerException) : base($message, $innerException) { }
}

# =============================================================================
# userAccountControl flags (decoded by Get-AdUserAccountControlFlags;
# bit values per ADS_USER_FLAG / [MS-SAMR] 2.2.1.12 ATTRIBUTE userAccountControl)
# =============================================================================

[Flags()]
enum IdEntityUserAccountControl {
    Script                        = 1
    AccountDisable                = 2
    HomeDirectoryRequired         = 8
    Lockout                       = 16
    PasswordNotRequired           = 32
    PasswordCannotChange          = 64
    EncryptedTextPasswordAllowed = 128
    TempDuplicateAccount          = 256
    NormalAccount                 = 512
    InterdomainTrustAccount       = 2048
    WorkstationTrustAccount       = 4096
    ServerTrustAccount            = 8192
    DontExpirePassword            = 65536
    MnsLogonAccount               = 131072
    SmartcardRequired             = 262144
    TrustedForDelegation          = 524288
    NotDelegated                  = 1048576
    UseDesKeyOnly                 = 2097152
    DontRequirePreauth            = 4194304
    PasswordExpired               = 8388608
    TrustedToAuthForDelegation   = 16777216
    PartialSecretsAccount         = 67108864
}

# =============================================================================
# RSAT-style filter parser (ConvertTo-IdEntityLdapFilter is the public-facing
# wrapper; the parsing itself is a pure, unit-tested class).
# =============================================================================

class IdEntityFilterToken {
    [string]$Kind    # string | operator | variable | number | identifier | lparen | rparen
    [string]$Value

    IdEntityFilterToken([string]$kind, [string]$value) {
        $this.Kind = $kind
        $this.Value = $value
    }
}

class IdEntityFilterProperty {
    [string]$Kind = 'Simple'    # Simple | UacFlag | Lockout | Timestamp
    [string]$Attribute = ''
    [int]$Bit = 0
    [bool]$Inverted = $false

    IdEntityFilterProperty() { }
    IdEntityFilterProperty([string]$kind, [string]$attribute) {
        $this.Kind = $kind
        $this.Attribute = $attribute
    }
    IdEntityFilterProperty([string]$kind, [string]$attribute, [int]$bit, [bool]$inverted) {
        $this.Kind = $kind
        $this.Attribute = $attribute
        $this.Bit = $bit
        $this.Inverted = $inverted
    }
}

class IdEntityFilterParser {
    hidden [System.Collections.Generic.List[IdEntityFilterToken]]$Tokens
    hidden [int]$Position = 0
    hidden [System.Collections.Generic.Dictionary[string, IdEntityFilterProperty]]$PropertyMap

    IdEntityFilterParser([System.Collections.Generic.List[IdEntityFilterToken]]$tokens, [System.Collections.Generic.Dictionary[string, IdEntityFilterProperty]]$propertyMap) {
        $this.Tokens = $tokens
        $this.PropertyMap = $propertyMap
        $this.Position = 0
    }

    static [System.Collections.Generic.Dictionary[string, IdEntityFilterProperty]] GetPropertyMap() {
        <#
            Maps the RSAT ActiveDirectory cmdlet property vocabulary onto raw
            LDAP attributes. Names not in this map pass through verbatim as
            LDAP attribute names (dashes allowed, e.g. msDS-* attributes).
        #>
        $map = [System.Collections.Generic.Dictionary[string, IdEntityFilterProperty]]::new([System.StringComparer]::OrdinalIgnoreCase)
        $simple = @{
            Name                    = 'name'
            CommonName              = 'name'
            DisplayName             = 'displayName'
            GivenName               = 'givenName'
            FirstName               = 'givenName'
            Surname                 = 'sn'
            LastName                = 'sn'
            SamAccountName          = 'sAMAccountName'
            UserPrincipalName       = 'userPrincipalName'
            EmailAddress            = 'mail'
            Mail                    = 'mail'
            Department              = 'department'
            Title                   = 'title'
            Company                 = 'company'
            Description             = 'description'
            City                    = 'l'
            State                   = 'st'
            StreetAddress           = 'streetAddress'
            PostalCode              = 'postalCode'
            Country                 = 'c'
            Office                  = 'physicalDeliveryOfficeName'
            OfficePhone             = 'telephoneNumber'
            MobilePhone             = 'mobile'
            HomePage                = 'wWWHomePage'
            Manager                 = 'manager'
            DistinguishedName       = 'distinguishedName'
            ObjectClass             = 'objectClass'
            ObjectGuid              = 'objectGuid'
            ObjectSid               = 'objectSid'
            MemberOf                = 'memberOf'
            Member                  = 'member'
            CN                      = 'cn'
            OU                     = 'ou'
            HomeDirectory           = 'homeDirectory'
            HomeDrive               = 'homeDrive'
            ProfilePath             = 'profilePath'
            ScriptPath              = 'scriptPath'
            WhenCreated             = 'whenCreated'
            WhenChanged             = 'whenChanged'
            ServicePrincipalName    = 'servicePrincipalName'
            DNSHostName             = 'dNSHostName'
            OperatingSystem         = 'operatingSystem'
        }
        foreach ($property in $simple.GetEnumerator()) {
            $map[$property.Key] = [IdEntityFilterProperty]::new('Simple', $property.Value)
        }
        $uacFlags = @{
            Enabled               = 2
            PasswordNeverExpires = 65536
            PasswordNotRequired  = 32
            SmartcardRequired    = 262144
            TrustedForDelegation = 524288
            NotDelegated        = 1048576
            DontRequirePreauth  = 4194304
            PasswordExpired     = 8388608
        }
        foreach ($flag in $uacFlags.GetEnumerator()) {
            # Enabled=true means the ACCOUNTDISABLE bit is CLEAR (inverted).
            $inverted = ($flag.Key -eq 'Enabled')
            $map[$flag.Key] = [IdEntityFilterProperty]::new('UacFlag', 'userAccountControl', $flag.Value, $inverted)
        }
        $map['LockedOut'] = [IdEntityFilterProperty]::new('Lockout', 'lockoutTime')
        $timestamps = @{
            LastLogonDate        = 'lastLogonTimestamp'
            PasswordLastSet      = 'pwdLastSet'
            AccountExpirationDate = 'accountExpires'
            LastBadPasswordAttempt = 'badPwdTime'
            AccountLockoutTime   = 'lockoutTime'
        }
        foreach ($timestamp in $timestamps.GetEnumerator()) {
            $map[$timestamp.Key] = [IdEntityFilterProperty]::new('Timestamp', $timestamp.Value)
        }
        return $map
    }

    static [string] Escape([string]$Value, [bool]$PreserveWildcards) {
        <#
            RFC 4515 / AD escaping: ( ) \ * and control characters become \XX;
            leading/trailing spaces become \20 (AD requires this for indexed
            lookups). With PreserveWildcards (for -like), * stays a wildcard
            and ? is translated to *.
        #>
        $builder = [System.Text.StringBuilder]::new()
        $chars = $Value.ToCharArray()
        for ($index = 0; $index -lt $chars.Length; $index++) {
            $char = $chars[$index]
            $code = [int]$char
            if ($PreserveWildcards -and $code -eq 42) { # '*'
                [void]$builder.Append('*')
                continue
            }
            if ($PreserveWildcards -and $code -eq 63) { # '?' -> '*'
                [void]$builder.Append('*')
                continue
            }
            $mustEscape = ($code -eq 40 -or $code -eq 41 -or $code -eq 42 -or $code -eq 92) # ( ) * \
            if (-not $mustEscape) {
                $mustEscape = ($code -lt 32 -or $code -eq 127)
            }
            if (-not $mustEscape) {
                $isEdgeSpace = ($code -eq 32) -and ($index -eq 0 -or $index -eq $chars.Length - 1)
                $mustEscape = $isEdgeSpace
            }
            if ($mustEscape) {
                [void]$builder.Append('\').Append($code.ToString('x2'))
            }
            else {
                [void]$builder.Append($char)
            }
        }
        return $builder.ToString()
    }

    hidden static [System.Collections.Generic.List[IdEntityFilterToken]] Tokenize([string]$FilterText) {
        $pattern = @'
(?<whitespace>\s+)
|(?<string>'(?:[^']|'')*'|"[^"]*")
|(?<operator>-(?:eq|ne|like|notlike|gt|ge|lt|le|and|or|not)\b)
|(?<variable>\$(?:true|false|null)\b)
|(?<number>\d+(?:\.\d+)?)
|(?<identifier>[A-Za-z_][A-Za-z0-9_]*(?:-[A-Za-z0-9_]+)*)
|(?<lparen>\()
|(?<rparen>\))
'@
        $regex = [System.Text.RegularExpressions.Regex]::new(
            $pattern,
            [System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor
            [System.Text.RegularExpressions.RegexOptions]::IgnorePatternWhitespace)
        # NOTE: locals here are deliberately NOT named $tokens/$position -
        # inside PowerShell class methods those bind to the class members.
        $tokenList = [System.Collections.Generic.List[IdEntityFilterToken]]::new()
        $scanIndex = 0
        while ($scanIndex -lt $FilterText.Length) {
            $match = $regex.Match($FilterText, $scanIndex)
            if (-not $match.Success -or $match.Index -ne $scanIndex) {
                $tail = $FilterText.Substring($scanIndex, [System.Math]::Min(20, $FilterText.Length - $scanIndex))
                throw [System.ArgumentException]::new(("Unable to parse filter at position {0}: '{1}'." -f $scanIndex, $tail))
            }
            if (-not $match.Groups['whitespace'].Success) {
                $kind = $null
                foreach ($groupName in @('string', 'operator', 'variable', 'number', 'identifier', 'lparen', 'rparen')) {
                    if ($match.Groups[$groupName].Success) {
                        $kind = $groupName
                        break
                    }
                }
                $tokenList.Add([IdEntityFilterToken]::new($kind, $match.Groups[$kind].Value))
            }
            $scanIndex = $match.Index + $match.Length
        }
        if ($tokenList.Count -eq 0) {
            throw [System.ArgumentException]::new('Filter is empty.')
        }
        return $tokenList
    }

    static [string] ToLdapFilter([object]$Filter, [System.Collections.Generic.Dictionary[string, IdEntityFilterProperty]]$PropertyMap) {
        $text = if ($Filter -is [scriptblock]) { $Filter.ToString() } else { [string]$Filter }
        $text = $text.Trim()
        if ($text.StartsWith('{')) { $text = $text.Substring(1) }
        if ($text.EndsWith('}')) { $text = $text.Substring(0, $text.Length - 1) }
        $text = $text.Trim()
        if ([string]::IsNullOrWhiteSpace($text)) {
            throw [System.ArgumentException]::new('Filter is empty.')
        }
        $tokenList = [IdEntityFilterParser]::Tokenize($text)
        $parser = [IdEntityFilterParser]::new($tokenList, $PropertyMap)
        $result = $parser.ParseOr()
        if (-not $parser.AtEnd()) {
            $next = $parser.Peek()
            throw [System.ArgumentException]::new(("Unexpected token '{0}' after a complete expression." -f $next.Value))
        }
        return $result
    }

    [bool] AtEnd() {
        return $this.Position -ge $this.Tokens.Count
    }

    hidden [IdEntityFilterToken] Peek() {
        if ($this.AtEnd()) { return $null }
        return $this.Tokens[$this.Position]
    }

    hidden [IdEntityFilterToken] Advance() {
        if ($this.AtEnd()) { return $null }
        $token = $this.Tokens[$this.Position]
        $this.Position++
        return $token
    }

    hidden [bool] MatchOperator([string]$Name) {
        $token = $this.Peek()
        if ($null -ne $token -and $token.Kind -eq 'operator' -and $token.Value.Substring(1) -eq $Name) {
            $this.Position++
            return $true
        }
        return $false
    }

    [string] ParseOr() {
        $terms = [System.Collections.Generic.List[string]]::new()
        $terms.Add($this.ParseAnd())
        while ($this.MatchOperator('or')) {
            $terms.Add($this.ParseAnd())
        }
        if ($terms.Count -eq 1) { return $terms[0] }
        $builder = [System.Text.StringBuilder]::new('(|')
        foreach ($term in $terms) { [void]$builder.Append($term) }
        return $builder.Append(')').ToString()
    }

    [string] ParseAnd() {
        $terms = [System.Collections.Generic.List[string]]::new()
        $terms.Add($this.ParseNot())
        while ($this.MatchOperator('and')) {
            $terms.Add($this.ParseNot())
        }
        if ($terms.Count -eq 1) { return $terms[0] }
        $builder = [System.Text.StringBuilder]::new('(&')
        foreach ($term in $terms) { [void]$builder.Append($term) }
        return $builder.Append(')').ToString()
    }

    [string] ParseNot() {
        if ($this.MatchOperator('not')) {
            return ('(!' + $this.ParseNot() + ')')
        }
        return $this.ParsePrimary()
    }

    [string] ParsePrimary() {
        $token = $this.Peek()
        if ($null -eq $token) {
            throw [System.ArgumentException]::new('Filter ended where an expression was expected.')
        }
        if ($token.Kind -eq 'lparen') {
            $this.Position++
            $inner = $this.ParseOr()
            $closing = $this.Peek()
            if ($null -eq $closing -or $closing.Kind -ne 'rparen') {
                throw [System.ArgumentException]::new('Filter is missing a closing parenthesis.')
            }
            $this.Position++
            return $inner
        }
        return $this.ParseComparison()
    }

    [string] ParseComparison() {
        $propertyToken = $this.Advance()
        if ($propertyToken.Kind -ne 'identifier') {
            throw [System.ArgumentException]::new(("Expected a property name, found '{0}'." -f $propertyToken.Value))
        }
        $operatorToken = $this.Advance()
        if ($null -eq $operatorToken -or $operatorToken.Kind -ne 'operator') {
            throw [System.ArgumentException]::new(("Expected a comparison operator (-eq, -ne, -like, -gt, ...) after property '{0}'." -f $propertyToken.Value))
        }
        $valueToken = $this.Advance()
        if ($null -eq $valueToken) {
            throw [System.ArgumentException]::new(("Expected a value after operator '{0}'." -f $operatorToken.Value))
        }
        return $this.BuildComparison($propertyToken, $operatorToken, $valueToken)
    }

    hidden [string] BuildComparison($PropertyToken, $OperatorToken, $ValueToken) {
        $propertyName = $PropertyToken.Value
        $operatorName = $OperatorToken.Value.Substring(1).ToLowerInvariant() # eq|ne|like|notlike|gt|ge|lt|le

        $entry = $null
        if (-not $this.PropertyMap.TryGetValue($propertyName, [ref]$entry)) {
            # Unknown name: pass through verbatim as a raw LDAP attribute name.
            $entry = [IdEntityFilterProperty]::new('Simple', $propertyName)
        }

        # ---- decode the value token ----
        $value = ''
        $valueKind = ''
        switch ($ValueToken.Kind) {
            'string' {
                $valueKind = 'string'
                $value = $ValueToken.Value
                if ($value.StartsWith("'")) {
                    $value = $value.Substring(1, $value.Length - 2).Replace("''", "'")
                }
                elseif ($value.StartsWith('"')) {
                    $value = $value.Substring(1, $value.Length - 2)
                }
            }
            'variable' {
                $valueKind = 'booleanOrNull'
                $value = $ValueToken.Value.ToLowerInvariant() # '$true' | '$false' | '$null'
            }
            'number' {
                $valueKind = 'number'
                $value = $ValueToken.Value
            }
            'identifier' {
                # Bareword value - accepted as a plain string for leniency.
                $valueKind = 'string'
                $value = $ValueToken.Value
            }
            default {
                throw [System.ArgumentException]::new(("Expected a value, found '{0}'." -f $ValueToken.Value))
            }
        }

        $isBoolean = ($valueKind -eq 'booleanOrNull' -and $value -ne '$null')
        $isNull = ($valueKind -eq 'booleanOrNull' -and $value -eq '$null')
        $truthy = ($value -eq '$true')

        # ---- $null comparisons: presence tests ----
        if ($isNull) {
            if ($operatorName -notin @('eq', 'ne')) {
                throw [System.ArgumentException]::new('Only -eq and -ne support $null values.')
            }
            if ($entry.Kind -ne 'Simple') {
                throw [System.ArgumentException]::new(("Property '{0}' does not support `$null." -f $propertyName))
            }
            if ($operatorName -eq 'eq') {
                return ('(!(' + $entry.Attribute + '=*))')
            }
            return ('(' + $entry.Attribute + '=*)')
        }

        # ---- userAccountControl flag properties ----
        if ($entry.Kind -eq 'UacFlag') {
            if (-not $isBoolean) {
                throw [System.ArgumentException]::new(("Property '{0}' requires `$true or `$false." -f $propertyName))
            }
            $bitSet = ('(' + $entry.Attribute + ':1.2.840.113556.1.4.803:=' + $entry.Bit + ')')
            $bitClear = ('(!' + $bitSet + ')')
            if ($entry.Inverted) {
                # Enabled=true <=> ACCOUNTDISABLE bit is clear.
                $matched = if ($truthy) { $bitClear } else { $bitSet }
            }
            else {
                $matched = if ($truthy) { $bitSet } else { $bitClear }
            }
            if ($operatorName -eq 'eq') { return $matched }
            if ($operatorName -eq 'ne') { return ('(!' + $matched + ')') }
            throw [System.ArgumentException]::new(("Only -eq and -ne are supported for property '{0}'." -f $propertyName))
        }

        # ---- LockedOut (lockoutTime) ----
        if ($entry.Kind -eq 'Lockout') {
            if (-not $isBoolean) {
                throw [System.ArgumentException]::new(("Property '{0}' requires `$true or `$false." -f $propertyName))
            }
            $matched = if ($truthy) { ('(' + $entry.Attribute + '>=1)') } else { ('(' + $entry.Attribute + '=0)') }
            if ($operatorName -eq 'eq') { return $matched }
            if ($operatorName -eq 'ne') { return ('(!' + $matched + ')') }
            throw [System.ArgumentException]::new(("Only -eq and -ne are supported for property '{0}'." -f $propertyName))
        }

        # ---- timestamp properties: date/FILETIME values ----
        if ($entry.Kind -eq 'Timestamp') {
            $numeric = ''
            if ($valueKind -eq 'string') {
                $parsed = [System.DateTimeOffset]::MinValue
                $ok = [System.DateTimeOffset]::TryParse(
                    $value,
                    [System.Globalization.CultureInfo]::InvariantCulture,
                    [System.Globalization.DateTimeStyles]::AssumeUniversal,
                    [ref]$parsed)
                if (-not $ok) {
                    throw [System.ArgumentException]::new(("Value '{0}' for property '{1}' is not a valid date (e.g. '2026-01-01' or '2026-06-15T12:30:45Z')." -f $value, $propertyName))
                }
                $numeric = [string]$parsed.UtcDateTime.ToFileTime()
            }
            elseif ($valueKind -eq 'number') {
                $numeric = $value
            }
            else {
                throw [System.ArgumentException]::new(("Property '{0}' requires a date or a FILETIME integer value." -f $propertyName))
            }
            switch ($operatorName) {
                'eq' { return ('(' + $entry.Attribute + '=' + $numeric + ')') }
                'ne' { return ('(!(' + $entry.Attribute + '=' + $numeric + '))') }
                'gt' { return ('(&(' + $entry.Attribute + '>=' + $numeric + ')(!(' + $entry.Attribute + '=' + $numeric + ')))') }
                'ge' { return ('(' + $entry.Attribute + '>=' + $numeric + ')') }
                'lt' { return ('(&(' + $entry.Attribute + '<=' + $numeric + ')(!(' + $entry.Attribute + '=' + $numeric + ')))') }
                'le' { return ('(' + $entry.Attribute + '<=' + $numeric + ')') }
                default {
                    throw [System.ArgumentException]::new(("Operator '{0}' is not supported for property '{1}'." -f $OperatorToken.Value, $propertyName))
                }
            }
        }

        # ---- simple string/number comparisons ----
        if ($isBoolean) {
            throw [System.ArgumentException]::new(("Property '{0}' does not support `$true/`$false values." -f $propertyName))
        }
        $escaped = [IdEntityFilterParser]::Escape($value, ($operatorName -eq 'like' -or $operatorName -eq 'notlike'))
        switch ($operatorName) {
            'eq' { return ('(' + $entry.Attribute + '=' + $escaped + ')') }
            'ne' { return ('(!(' + $entry.Attribute + '=' + $escaped + '))') }
            'like' { return ('(' + $entry.Attribute + '=' + $escaped + ')') }
            'notlike' { return ('(!(' + $entry.Attribute + '=' + $escaped + '))') }
            'gt' { return ('(&(' + $entry.Attribute + '>=' + $escaped + ')(!(' + $entry.Attribute + '=' + $escaped + ')))') }
            'ge' { return ('(' + $entry.Attribute + '>=' + $escaped + ')') }
            'lt' { return ('(&(' + $entry.Attribute + '<=' + $escaped + ')(!(' + $entry.Attribute + '=' + $escaped + ')))') }
            'le' { return ('(' + $entry.Attribute + '<=' + $escaped + ')') }
            default {
                throw [System.ArgumentException]::new(("Operator '{0}' is not supported." -f $OperatorToken.Value))
            }
        }
        # Unreachable: every operator above returns or throws. Required so the
        # class compiler can verify all code paths of this [string] method.
        throw [System.ArgumentException]::new(('Unhandled operator comparison for property {0}.' -f $propertyName))
    }
}

# =============================================================================
# AD session types & module-level session pool
# =============================================================================

class IdEntityAdSessionOption {
    <#
        Advanced per-session settings passed via Connect-AdDirectory
        -SessionOption (hashtable or an instance of this class).
    #>
    [int]$OperationTimeoutSeconds = 30
    [int]$PageSize = 1000
    [System.DirectoryServices.Protocols.ReferralChasingOptions]$ReferralChasing = [System.DirectoryServices.Protocols.ReferralChasingOptions]::None
    # Ignored on Unix: .NET's Unix LdapSessionOptions does not allow setting the
    # certificate validation callback / TrustedCertificatesDirectory pre-connect.
    # macOS/Linux users must trust the CA in the SYSTEM trust store instead.
    [string]$CertificateAuthorityPath = ''
    [bool]$SkipCertificateValidation = $false
}

class IdEntityTlsAttempt {
    <#
        One connection attempt within a TLS plan: Mode is the resolved TLS mode
        (Ldaps/StartTls/None), with the port and flags to use.
    #>
    [string]$Mode
    [int]$Port
    [bool]$UseSsl
    [bool]$UseStartTls

    IdEntityTlsAttempt([string]$mode, [int]$port, [bool]$useSsl, [bool]$useStartTls) {
        $this.Mode = $mode
        $this.Port = $port
        $this.UseSsl = $useSsl
        $this.UseStartTls = $useStartTls
    }
}

# Session pool: key "server:port:authtype:username" -> session record.
$script:IdEntityAdSessions = @{}
$script:IdEntityDefaultAdSessionKey = $null

# Entra backend session record once Connect-IdEntityEntra succeeds:
# @{ ModuleName; Type = 'Graph'|'Entra'; Connected; ConnectedAtUtc }
$script:IdEntityEntraBackend = $null

# --- IdEntity: static module code END ---

# =============================================================================
# Function loading (development layout).
# build.ps1 replaces everything below with the concatenated Private/ + Public/
# function files and an explicit Export-ModuleMember call.
# =============================================================================

$privateDirectory = Join-Path -Path $PSScriptRoot -ChildPath 'Private'
$publicDirectory = Join-Path -Path $PSScriptRoot -ChildPath 'Public'
$privateFunctionFiles = @(Get-ChildItem -LiteralPath $privateDirectory -Filter '*.ps1' -File -ErrorAction SilentlyContinue)
$publicFunctionFiles = @(Get-ChildItem -LiteralPath $publicDirectory -Filter '*.ps1' -File -ErrorAction SilentlyContinue)
foreach ($functionFile in @($privateFunctionFiles + $publicFunctionFiles)) {
    . $functionFile.FullName
}
if ($publicFunctionFiles.Count -gt 0) {
    Export-ModuleMember -Function $publicFunctionFiles.BaseName
}
