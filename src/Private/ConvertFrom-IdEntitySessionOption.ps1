#Requires -Version 7.4

function ConvertFrom-IdEntitySessionOption {
<#
.SYNOPSIS
    Normalizes the -SessionOption argument of Connect-AdDirectory into an
    IdEntityAdSessionOption instance with defaults.
#>
    [CmdletBinding()]
    [OutputType([IdEntityAdSessionOption])]
    param(
        [Parameter()]
        [object]$SessionOption
    )
    if ($null -eq $SessionOption) {
        return [IdEntityAdSessionOption]::new()
    }
    if ($SessionOption -is [IdEntityAdSessionOption]) {
        return $SessionOption
    }
    $validKeys = @('OperationTimeoutSeconds', 'PageSize', 'ReferralChasing', 'CertificateAuthorityPath', 'SkipCertificateValidation')
    $result = [IdEntityAdSessionOption]::new()
    if ($SessionOption -is [hashtable] -or $SessionOption -is [System.Management.Automation.PSCustomObject]) {
        $entries = if ($SessionOption -is [hashtable]) { $SessionOption.GetEnumerator() } else { $SessionOption.PSObject.Properties }
        foreach ($entry in $entries) {
            $key = if ($SessionOption -is [hashtable]) { [string]$entry.Key } else { $entry.Name }
            $value = if ($SessionOption -is [hashtable]) { $entry.Value } else { $entry.Value }
            $matched = $validKeys | Where-Object { $_ -eq $key }
            if (-not $matched) {
                throw (ConvertTo-IdEntityErrorRecord -Message ("Unknown session option '{0}'. Valid options: {1}." -f $key, ($validKeys -join ', ')) -ErrorId 'IdEntityUnknownSessionOption' -Category InvalidArgument -TargetObject $SessionOption)
            }
            $result.$matched = $value
        }
        return $result
    }
    throw (ConvertTo-IdEntityErrorRecord -Message ("Unsupported -SessionOption type: {0}. Pass a hashtable or an IdEntityAdSessionOption instance." -f $SessionOption.GetType().FullName) -ErrorId 'IdEntityInvalidSessionOption' -Category InvalidArgument -TargetObject $SessionOption)
}
