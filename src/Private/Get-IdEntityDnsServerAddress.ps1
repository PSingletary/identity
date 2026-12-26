#Requires -Version 7.4

function Get-IdEntityDnsServerAddress {
<#
.SYNOPSIS
    Returns the system DNS server addresses, cross-platform: /etc/resolv.conf
    on Unix first (reliable on macOS), .NET interface enumeration otherwise,
    127.0.0.1 as the last resort (typical for systemd-resolved/mDNSResponder
    setups that proxy through a local resolver).
#>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [string]$ResolvConfPath = '/etc/resolv.conf'
    )
    process {
        $servers = [System.Collections.Generic.List[string]]::new()
        if (-not $IsWindows) {
            try {
                $content = Get-Content -LiteralPath $ResolvConfPath -ErrorAction Stop
                $servers.AddRange([string[]](ConvertFrom-IdEntityResolvConf -Content $content))
            }
            catch {
                Write-Verbose "Could not read '$ResolvConfPath': $($_.Exception.Message)"
            }
        }
        if ($servers.Count -eq 0) {
            try {
                foreach ($adapter in [System.Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
                    if ($adapter.OperationalStatus -ne [System.Net.NetworkInformation.OperationalStatus]::Up) { continue }
                    foreach ($address in $adapter.GetIPProperties().DnsAddresses) {
                        $servers.Add($address.ToString())
                    }
                }
            }
            catch {
                Write-Verbose "Interface enumeration failed: $($_.Exception.Message)"
            }
        }
        if ($servers.Count -eq 0) {
            $servers.Add('127.0.0.1')
        }
        $servers | Select-Object -Unique
    }
}
