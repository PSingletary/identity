#Requires -Version 7.4

function Send-IdEntityDnsQuery {
<#
.SYNOPSIS
    Sends a raw DNS query over UDP to a resolver and returns the raw response
    bytes.
#>
    [CmdletBinding()]
    [OutputType([byte[]])]
    param(
        [Parameter(Mandatory)]
        [byte[]]$Query,
        [Parameter(Mandatory)]
        [string]$DnsServer,
        [int]$TimeoutMilliseconds = 3000
    )
    process {
        $udp = [System.Net.Sockets.UdpClient]::new()
        try {
            $udp.Client.ReceiveTimeout = $TimeoutMilliseconds
            $udp.Connect($DnsServer, 53)
            [void]$udp.Send($Query, $Query.Length)
            $endpoint = [System.Net.IPEndPoint]::new([System.Net.IPAddress]::Any, 0)
            $response = $udp.Receive([ref]$endpoint)
            if ($response.Count -lt 12) {
                throw (ConvertTo-IdEntityErrorRecord -Message ("DNS response from '{0}' is too short ({1} bytes)." -f $DnsServer, $response.Count) -ErrorId 'IdEntityInvalidDnsResponse' -Category ConnectionError -TargetObject $DnsServer)
            }
            return $response
        }
        finally {
            $udp.Close()
        }
    }
}
