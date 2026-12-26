#Requires -Version 7.4

function New-IdEntityDnsSrvQuery {
<#
.SYNOPSIS
    Builds the raw DNS query packet for an SRV record lookup (no external
    dependencies - the wire format is RFC 1035).
#>
    [CmdletBinding()]
    [OutputType([byte[]])]
    param(
        [Parameter(Mandatory)]
        [string]$RecordName
    )
    $queryName = $RecordName.Trim('.').Trim()
    if (-not $queryName) {
        throw (ConvertTo-IdEntityErrorRecord -Message 'Record name is empty.' -ErrorId 'IdEntityInvalidDnsQuery' -Category InvalidArgument -TargetObject $RecordName)
    }
    $labels = $queryName -split '\.'
    foreach ($label in $labels) {
        if ($label.Length -gt 63) {
            throw (ConvertTo-IdEntityErrorRecord -Message ("DNS label '{0}' exceeds the 63-byte limit." -f $label) -ErrorId 'IdEntityInvalidDnsQuery' -Category InvalidArgument -TargetObject $RecordName)
        }
        if ($label -match '[^\x21-\x7E]') {
            throw (ConvertTo-IdEntityErrorRecord -Message ("DNS label '{0}' contains non-ASCII characters." -f $label) -ErrorId 'IdEntityInvalidDnsQuery' -Category InvalidArgument -TargetObject $RecordName)
        }
    }

    $bytes = [System.Collections.Generic.List[byte]]::new()
    # Header: id, flags (recursion desired), 1 question, 0 others.
    $id = Get-Random -Minimum 0 -Maximum 65536
    $bytes.Add([byte](($id -shr 8) -band 0xFF))
    $bytes.Add([byte]($id -band 0xFF))
    $bytes.Add(0x01) # flags high: recursion desired
    $bytes.Add(0x00) # flags low
    $bytes.AddRange([byte[]](0, 1))  # QDCOUNT = 1
    $bytes.AddRange([byte[]](0, 0))  # ANCOUNT
    $bytes.AddRange([byte[]](0, 0))  # NSCOUNT
    $bytes.AddRange([byte[]](0, 0))  # ARCOUNT
    # QNAME labels.
    foreach ($label in $labels) {
        $bytes.Add([byte]$label.Length)
        $bytes.AddRange([System.Text.Encoding]::ASCII.GetBytes($label))
    }
    $bytes.Add(0x00) # root label
    # QTYPE = 33 (SRV), QCLASS = IN.
    $bytes.AddRange([byte[]](0, 0x21, 0, 1))
    $bytes.ToArray()
}
