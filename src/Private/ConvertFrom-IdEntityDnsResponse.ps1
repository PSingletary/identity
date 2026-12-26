#Requires -Version 7.4

function ConvertFrom-IdEntityDnsResponse {
<#
.SYNOPSIS
    Parses a raw DNS response packet and returns the SRV records it contains
    (RFC 1035 wire format, including compression-pointer name reconstruction).

.DESCRIPTION
    Returns PSCustomObject records: Priority, Weight, Port, Target - sorted by
    Priority ascending, then Weight descending. Non-SRV answers are skipped.
#>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [byte[]]$Response
    )

    if ($Response.Count -lt 12) {
        throw (ConvertTo-IdEntityErrorRecord -Message ('Malformed DNS response: {0} bytes is shorter than the 12-byte header.' -f $Response.Count) -ErrorId 'IdEntityInvalidDnsResponse' -Category InvalidData -TargetObject $Response)
    }

    $flags = ([int]$Response[2] -shl 8) -bor [int]$Response[3]
    $isResponse = ($flags -band 0x8000) -ne 0
    $responseCode = $flags -band 0x0F
    if (-not $isResponse) {
        throw (ConvertTo-IdEntityErrorRecord -Message 'Malformed DNS response: the QR bit is not set (this is a query, not a response).' -ErrorId 'IdEntityInvalidDnsResponse' -Category InvalidData -TargetObject $Response)
    }
    if ($responseCode -ne 0) {
        throw (ConvertTo-IdEntityErrorRecord -Message ("DNS lookup failed with response code {0} (3 = NXDOMAIN/domain does not exist, 2 = server failure)." -f $responseCode) -ErrorId 'IdEntityDnsLookupFailed' -Category ConnectionError -TargetObject $Response)
    }
    $questionCount = ([int]$Response[4] -shl 8) -bor [int]$Response[5]
    $answerCount = ([int]$Response[6] -shl 8) -bor [int]$Response[7]

    # Name reader: handles labels, compression pointers (0xC0), and guards
    # against pointer loops. Returns the name plus bytes consumed from the
    # ORIGINAL position (2 for a pointer, labels + 1 for plain names).
    $readName = {
        param([byte[]]$Bytes, [int]$Position)
        $labels = [System.Collections.Generic.List[string]]::new()
        $position = $Position
        $consumed = 0
        $depth = 0
        while ($true) {
            if ($position -lt 0 -or $position -ge $Bytes.Count) {
                throw [System.FormatException]::new('Malformed DNS response: name runs past the end of the message.')
            }
            $length = $Bytes[$position]
            if ($length -eq 0) {
                # Root label: its 0x00 byte counts against the ORIGINAL
                # position only while not chasing a compression pointer.
                if ($depth -eq 0) { $consumed++ }
                break
            }
            if (($length -band 0xC0) -eq 0xC0) {
                if ($position + 1 -ge $Bytes.Count) {
                    throw [System.FormatException]::new('Malformed DNS response: truncated compression pointer.')
                }
                $depth++
                if ($depth -gt 16) {
                    throw [System.FormatException]::new('Malformed DNS response: compression pointer depth exceeded (loop?).')
                }
                if ($depth -eq 1) { $consumed += 2 }
                $position = (($length -band 0x3F) -shl 8) -bor $Bytes[$position + 1]
                continue
            }
            if ($position + 1 + $length -gt $Bytes.Count) {
                throw [System.FormatException]::new('Malformed DNS response: truncated label.')
            }
            $labels.Add([System.Text.Encoding]::ASCII.GetString($Bytes, $position + 1, $length))
            if ($depth -eq 0) { $consumed += 1 + $length }
            $position += 1 + $length
        }
        [pscustomobject]@{ Name = ($labels -join '.'); Consumed = $consumed }
    }

    $cursor = 12
    try {
        for ($i = 0; $i -lt $questionCount; $i++) {
            $questionName = & $readName $Response $cursor
            $cursor += $questionName.Consumed + 4 # QTYPE + QCLASS
        }
        $records = [System.Collections.Generic.List[object]]::new()
        for ($i = 0; $i -lt $answerCount; $i++) {
            if ($cursor + 10 -gt $Response.Count) {
                throw [System.FormatException]::new('Malformed DNS response: truncated answer record.')
            }
            $answerName = & $readName $Response $cursor
            $cursor += $answerName.Consumed
            if ($cursor + 10 -gt $Response.Count) {
                throw [System.FormatException]::new('Malformed DNS response: truncated answer fixed fields.')
            }
            $type = ([int]$Response[$cursor] -shl 8) -bor [int]$Response[$cursor + 1]
            $cursor += 2
            $cursor += 2 # CLASS
            $cursor += 4 # TTL
            $dataLength = ([int]$Response[$cursor] -shl 8) -bor [int]$Response[$cursor + 1]
            $cursor += 2
            if ($cursor + $dataLength -gt $Response.Count) {
                throw [System.FormatException]::new('Malformed DNS response: RDATA runs past the end of the message.')
            }
            if ($type -eq 33 -and $dataLength -ge 8) { # SRV
                $priority = ([int]$Response[$cursor] -shl 8) -bor [int]$Response[$cursor + 1]
                $weight = ([int]$Response[$cursor + 2] -shl 8) -bor [int]$Response[$cursor + 3]
                $port = ([int]$Response[$cursor + 4] -shl 8) -bor [int]$Response[$cursor + 5]
                $target = & $readName $Response ($cursor + 6)
                $records.Add([pscustomobject]@{
                    Priority = $priority
                    Weight = $weight
                    Port = $port
                    Target = $target.Name.TrimEnd('.')
                })
            }
            $cursor += $dataLength
        }
    }
    catch [System.FormatException] {
        throw (ConvertTo-IdEntityErrorRecord -Message $_.Exception.Message -ErrorId 'IdEntityInvalidDnsResponse' -Category InvalidData -TargetObject $Response)
    }
    $sorted = @($records | Sort-Object -Property @{ Expression = 'Priority'; Ascending = $true }, @{ Expression = 'Weight'; Descending = $true })
    Write-Output -NoEnumerate $sorted
}
