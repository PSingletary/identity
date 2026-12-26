#Requires -Version 7.4

function Resolve-AdDomainController {
<#
.SYNOPSIS
    Discovers Active Directory domain controllers via the standard DNS SRV
    lookup '_ldap._tcp.dc._msdcs.<domain>' (RFC 2782), implemented in pure
    .NET UDP - no external tools or NuGet packages.

.DESCRIPTION
    Returns the DC hostnames ordered by SRV priority (ascending) and weight
    (descending). With -All, returns the full SRV record objects (Priority,
    Weight, Port, Target) instead. Resolution order: -DnsServer if given,
    else the system resolvers (see Get-IdEntityDnsServerAddress).
#>
    [CmdletBinding()]
    [OutputType([string], [pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$Domain,
        [string]$DnsServer,
        [switch]$All
    )
    process {
        $domainName = $Domain.Trim('.').Trim()
        if (-not $domainName) {
            throw (ConvertTo-IdEntityErrorRecord -Message 'Domain is empty.' -ErrorId 'IdEntityInvalidDomain' -Category InvalidArgument -TargetObject $Domain)
        }
        $srvName = "_ldap._tcp.dc._msdcs.$domainName"
        $query = New-IdEntityDnsSrvQuery -RecordName $srvName
        $servers = if ($DnsServer) { @($DnsServer) } else { @(Get-IdEntityDnsServerAddress) }

        $records = $null
        foreach ($server in $servers) {
            try {
                $response = Send-IdEntityDnsQuery -Query $query -DnsServer $server
                $records = ConvertFrom-IdEntityDnsResponse -Response $response
                break
            }
            catch {
                Write-Verbose "SRV query against '$server' failed: $($_.Exception.Message)"
            }
        }
        if ($null -eq $records) {
            throw (ConvertTo-IdEntityErrorRecord -Message ("SRV lookup of '$srvName' failed on every resolver tried. If DNS SRV registration is unavailable, pass -Server to Connect-AdDirectory directly.") -ErrorId 'IdEntityDnsLookupFailed' -Category ConnectionError -TargetObject $srvName)
        }
        if ($records.Count -eq 0) {
            throw (ConvertTo-IdEntityErrorRecord -Message ("No SRV records found for '$srvName'. Is '$domainName' an Active Directory domain with registered DCs? Otherwise pass -Server directly.") -ErrorId 'IdEntityNoDomainControllerFound' -Category ConnectionError -TargetObject $srvName)
        }
        if ($All) {
            return $records
        }
        return $records[0].Target
    }
}
