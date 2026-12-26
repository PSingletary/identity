#Requires -Version 7.4

function ConvertFrom-IdEntityResolvConf {
<#
.SYNOPSIS
    Parses resolv.conf content into the list of nameserver addresses (pure
    function; used on Unix where .NET's interface enumeration may not report
    the configured resolvers on every platform).
#>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string[]]$Content
    )
    process {
        $servers = [System.Collections.Generic.List[string]]::new()
        foreach ($line in $Content) {
            $trimmed = "$line".Trim()
            if (-not $trimmed -or $trimmed.StartsWith('#') -or $trimmed.StartsWith(';')) { continue }
            if ($trimmed -match '^nameserver\s+(\S+)') {
                $address = $Matches[1]
                $parsed = $null
                if ([System.Net.IPAddress]::TryParse($address, [ref]$parsed)) {
                    $servers.Add($parsed.ToString())
                }
                else {
                    Write-Warning "Ignoring unparseable nameserver entry '$address' in resolv.conf."
                }
            }
        }
        Write-Output $servers
    }
}
