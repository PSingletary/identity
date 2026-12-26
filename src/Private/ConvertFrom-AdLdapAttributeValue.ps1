#Requires -Version 7.4

function ConvertFrom-AdLdapAttributeValue {
<#
.SYNOPSIS
    Decodes one or more raw LDAP attribute values (byte[] or string) into
    PowerShell-typed values based on the well-known AD attribute semantics.

.DESCRIPTION
    - objectSid / objectGuid -> SDDL SID string / System.Guid
    - FILETIME attributes (pwdLastSet, accountExpires, lockoutTime,
      lastLogon*, badPwdTime) -> DateTimeOffset (or $null for 0 / never)
    - whenCreated / whenChanged -> DateTimeOffset (generalized time)
    - Known integer attributes (userAccountControl, groupType, ...) -> [int]
    - Everything else -> UTF-8 string when the bytes decode to printable
      text, otherwise the raw byte[].
#>
    [CmdletBinding()]
    [OutputType([object], [object[]])]
    param(
        [Parameter(Mandatory)]
        [string]$Name,
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Values
    )
    process {
        # PowerShell's @() and parameter binding unroll byte[] values into
        # individual bytes; if every element is a lone byte, treat the whole
        # collection as ONE binary value (AD byte-valued attributes are blobs,
        # never lists of single bytes).
        if ($Values.Count -gt 1) {
            $allBytes = $true
            foreach ($element in $Values) {
                if ($element -isnot [byte]) { $allBytes = $false; break }
            }
            if ($allBytes) {
                # Comma-wrap (NOT @()): @([byte[]]$Values) would unroll again.
                $Values = , [byte[]]$Values
            }
        }
        $lowerName = $Name.ToLowerInvariant()
        $binarySidAttributes = @('objectsid')
        $binaryGuidAttributes = @('objectguid')
        $integerAttributes = @('useraccountcontrol', 'grouptype', 'instancetype', 'objectversion', 'systemflags', 'domaincontrollerfunctionality', 'msds-behavior-version')
        $fileTimeAttributes = @('accountexpires', 'pwdlastset', 'lastlogon', 'lastlogontimestamp', 'lockouttime', 'badpwdtime')
        $generalizedTimeAttributes = @('whencreated', 'whenchanged', 'currenttime', 'creattimestamp')

        $decoded = foreach ($value in $Values) {
            if ($null -eq $value) { continue }

            # AD stores integer-syntax and time-syntax values as decimal /
            # generalized-time STRINGS on the wire; normalize to text first
            # (GetValues([byte[]]) yields the raw UTF-8 bytes of those strings).
            $valueText = if ($value -is [byte[]]) { [System.Text.Encoding]::UTF8.GetString($value) } else { "$value" }

            if ($binarySidAttributes -contains $lowerName) {
                if ($value -is [byte[]]) { ConvertFrom-AdSecurityIdentifier -Sid $value }
                else {
                    $bytes = ConvertTo-AdSecurityIdentifierBinary -Sid $valueText
                    ConvertFrom-AdSecurityIdentifier -Sid $bytes
                }
                continue
            }
            if ($binaryGuidAttributes -contains $lowerName) {
                ConvertFrom-AdObjectGuid -ObjectGuid ([byte[]]$value)
                continue
            }
            if ($fileTimeAttributes -contains $lowerName) {
                ConvertFrom-AdFileTime -FileTime $valueText -AsUtc
                continue
            }
            if ($generalizedTimeAttributes -contains $lowerName) {
                ConvertFrom-AdGeneralizedTime -Value $valueText
                continue
            }
            if ($integerAttributes -contains $lowerName) {
                [int]$valueText
                continue
            }

            # Unknown attribute: decode printable UTF-8, otherwise raw bytes.
            if ($value -is [byte[]]) {
                $text = $valueText
                $isPrintable = $true
                foreach ($char in $text.ToCharArray()) {
                    $code = [int]$char
                    if ($code -lt 0x20 -and $code -ne 9 -and $code -ne 10 -and $code -ne 13) { $isPrintable = $false; break }
                }
                if ($isPrintable -and $text.Length -gt 0) {
                    # Guard against multi-byte decode garbage: re-encode and compare.
                    $roundTrip = [System.Text.Encoding]::UTF8.GetBytes($text)
                    if ($roundTrip.Length -eq $value.Length) {
                        $text
                        continue
                    }
                }
                ,$value
                continue
            }
            "$value"
        }
        # Single-valued attributes surface as scalars; multi-valued as arrays.
        $result = @($decoded)
        if ($result.Count -eq 1) { return $result[0] }
        return $result
    }
}
