#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
<#
    Unit tests for the pure-managed DNS SRV wire format: query builder and
    response parser (RFC 1035), using canned byte arrays - no network access.
#>
BeforeAll {
    $moduleManifest = Join-Path -Path (Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent) -ChildPath 'src/IdEntity.psd1'
    Import-Module $moduleManifest -Force -ErrorAction Stop

    # Helper: encode a dotted name into DNS wire labels (no compression).
    function ConvertTo-TestDnsName {
        param([string]$Name)
        $bytes = [System.Collections.Generic.List[byte]]::new()
        foreach ($label in ($Name -split '\.')) {
            $bytes.Add([byte]$label.Length)
            $bytes.AddRange([System.Text.Encoding]::ASCII.GetBytes($label))
        }
        $bytes.Add(0)
        $bytes.ToArray()
    }

    # Helper: encode a uint16 as two big-endian bytes.
    function ConvertTo-TestUInt16Bytes {
        param([int]$Value)
        [byte[]]((($Value -shr 8) -band 0xFF), ($Value -band 0xFF))
    }

    # Helper: build a canned DNS response with a question for $QuestionName
    # and the answers described by $Answers (hashtables: Type, Priority,
    # Weight, Port, Target, TargetPointer - a compression offset).
    function New-TestDnsResponse {
        param(
            [string]$QuestionName,
            [array]$Answers,
            [int]$ResponseCode = 0,
            [byte]$FlagsHigh = 0x81,
            [byte]$FlagsLow = 0x80
        )
        $bytes = [System.Collections.Generic.List[byte]]::new()
        $bytes.AddRange([byte[]](0x12, 0x34))      # id
        $bytes.AddRange([byte[]]($FlagsHigh, $FlagsLow))  # flags (response, RD, rcode)
        $bytes.AddRange([byte[]](0, 1))             # QDCOUNT
        $bytes.AddRange([byte[]](0, $Answers.Count)) # ANCOUNT
        $bytes.AddRange([byte[]](0, 0))             # NSCOUNT
        $bytes.AddRange([byte[]](0, 0))             # ARCOUNT
        $questionOffset = $bytes.Count              # offset of the question name (for compression)
        $bytes.AddRange([byte[]](ConvertTo-TestDnsName $QuestionName))
        $bytes.AddRange([byte[]](0, 0x21, 0, 1))   # QTYPE SRV, QCLASS IN

        foreach ($answer in $Answers) {
            # NAME: compression pointer back to the question name.
            $bytes.AddRange([byte[]](0xC0, $questionOffset))
            if ($answer.Type -eq 'SRV') {
                $bytes.AddRange([byte[]](0, 0x21)) # type SRV
                $bytes.AddRange([byte[]](0, 1))     # class IN
                $bytes.AddRange([byte[]](0, 0, 0, 60)) # TTL
                if ($answer.ContainsKey('TargetPointer')) {
                    $targetBytes = [byte[]](0xC0, [int]$answer['TargetPointer'])
                }
                else {
                    $targetBytes = [byte[]](ConvertTo-TestDnsName $answer.Target)
                }
                $rdLength = 6 + $targetBytes.Count
                $bytes.AddRange([byte[]](0, $rdLength))
                $bytes.AddRange([byte[]](ConvertTo-TestUInt16Bytes -Value $answer.Priority))
                $bytes.AddRange([byte[]](ConvertTo-TestUInt16Bytes -Value $answer.Weight))
                $bytes.AddRange([byte[]](ConvertTo-TestUInt16Bytes -Value $answer.Port))
                $bytes.AddRange($targetBytes)
            }
            elseif ($answer.Type -eq 'A') {
                $bytes.AddRange([byte[]](0, 1))     # type A
                $bytes.AddRange([byte[]](0, 1))     # class IN
                $bytes.AddRange([byte[]](0, 0, 0, 60))
                $bytes.AddRange([byte[]](0, 4))
                $bytes.AddRange([byte[]](10, 0, 0, 1))
            }
        }
        $bytes.ToArray()
    }
}
AfterAll {
    Remove-Module -Name IdEntity -Force -ErrorAction SilentlyContinue
}

Describe 'New-IdEntityDnsSrvQuery' {
    It 'builds a well-formed SRV query packet' {
        $query = InModuleScope -ModuleName IdEntity { New-IdEntityDnsSrvQuery -RecordName '_ldap._tcp.dc._msdcs.corp.example.com' }
        $query[2] | Should -Be 1  # recursion desired (high flags byte)
        $query[3] | Should -Be 0
        $query[5] | Should -Be 1  # QDCOUNT
        $query[12] | Should -Be 5  # first label length: '_ldap'
        [System.Text.Encoding]::ASCII.GetString($query[13..17]) | Should -Be '_ldap'
        # QTYPE (SRV=33) + QCLASS (IN) are the last 4 bytes, preceded by the root label.
        $query[-4..-1] | Should -Be @(0, 0x21, 0, 1)
        $query[-5] | Should -Be 0  # root label terminator
    }

    It 'rejects labels over 63 bytes' {
        { InModuleScope -ModuleName IdEntity { New-IdEntityDnsSrvQuery -RecordName ("{0}.example.com" -f ('a' * 64)) } } | Should -Throw
    }
}

Describe 'ConvertFrom-IdEntityDnsResponse' {
    It 'parses SRV answers and skips non-SRV records' {
        $response = New-TestDnsResponse -QuestionName '_ldap._tcp.dc._msdcs.corp.example.com' -Answers @(
            @{ Type = 'SRV'; Priority = 10; Weight = 50; Port = 389; Target = 'dc02.corp.example.com' },
            @{ Type = 'A' },
            @{ Type = 'SRV'; Priority = 0; Weight = 100; Port = 389; Target = 'dc01.corp.example.com' }
        )
        $records = InModuleScope -ModuleName IdEntity -Parameters @{ Response = $response } {
            param($Response)
            ConvertFrom-IdEntityDnsResponse -Response $Response
        }
        @($records).Count | Should -Be 2
        # Sorted: priority ascending (0 before 10), then weight descending.
        $records[0].Priority | Should -Be 0
        $records[0].Weight | Should -Be 100
        $records[0].Port | Should -Be 389
        $records[0].Target | Should -Be 'dc01.corp.example.com'
        $records[1].Priority | Should -Be 10
        $records[1].Target | Should -Be 'dc02.corp.example.com'
    }

    It 'reconstructs names from compression pointers' {
        $response = New-TestDnsResponse -QuestionName '_ldap._tcp.dc._msdcs.corp.example.com' -Answers @(
            @{ Type = 'SRV'; Priority = 0; Weight = 100; Port = 389; TargetPointer = 12 } # pointer to the question name
        )
        $records = InModuleScope -ModuleName IdEntity -Parameters @{ Response = $response } {
            param($Response)
            ConvertFrom-IdEntityDnsResponse -Response $Response
        }
        $records[0].Target | Should -Be '_ldap._tcp.dc._msdcs.corp.example.com'
    }

    It 'sorts equal-priority records by descending weight' {
        $response = New-TestDnsResponse -QuestionName '_ldap._tcp.dc._msdcs.corp.example.com' -Answers @(
            @{ Type = 'SRV'; Priority = 0; Weight = 20; Port = 389; Target = 'dc03.corp.example.com' },
            @{ Type = 'SRV'; Priority = 0; Weight = 80; Port = 389; Target = 'dc01.corp.example.com' }
        )
        $records = InModuleScope -ModuleName IdEntity -Parameters @{ Response = $response } {
            param($Response)
            ConvertFrom-IdEntityDnsResponse -Response $Response
        }
        $records[0].Target | Should -Be 'dc01.corp.example.com'
        $records[1].Target | Should -Be 'dc03.corp.example.com'
    }

    It 'rejects responses shorter than the header' {
        { InModuleScope -ModuleName IdEntity -Parameters @{ Response = [byte[]](1, 2, 3) } {
            param($Response)
            ConvertFrom-IdEntityDnsResponse -Response $Response
        } } | Should -Throw -ErrorId 'IdEntityInvalidDnsResponse'
    }

    It 'rejects a query (QR bit unset)' {
        $response = New-TestDnsResponse -QuestionName 'x.example.com' -Answers @() -FlagsHigh 0x01 -FlagsLow 0x00
        { InModuleScope -ModuleName IdEntity -Parameters @{ Response = $response } {
            param($Response)
            ConvertFrom-IdEntityDnsResponse -Response $Response
        } } | Should -Throw -ErrorId 'IdEntityInvalidDnsResponse'
    }

    It 'surfaces DNS error response codes (e.g. NXDOMAIN)' {
        $response = New-TestDnsResponse -QuestionName 'missing.example.com' -Answers @() -FlagsLow 0x83
        { InModuleScope -ModuleName IdEntity -Parameters @{ Response = $response } {
            param($Response)
            ConvertFrom-IdEntityDnsResponse -Response $Response
        } } | Should -Throw -ErrorId 'IdEntityDnsLookupFailed'
    }

    It 'rejects truncated answers' {
        $response = New-TestDnsResponse -QuestionName '_ldap._tcp.dc._msdcs.corp.example.com' -Answers @(
            @{ Type = 'SRV'; Priority = 0; Weight = 100; Port = 389; Target = 'dc01.corp.example.com' }
        )
        $truncated = $response[0..($response.Count - 5)]
        { InModuleScope -ModuleName IdEntity -Parameters @{ Response = $truncated } {
            param($Response)
            ConvertFrom-IdEntityDnsResponse -Response $Response
        } } | Should -Throw
    }
}

Describe 'ConvertFrom-IdEntityResolvConf' {
    It 'extracts nameservers and ignores comments and other directives' {
        $content = @(
            '# macOS resolver config',
            'nameserver 192.168.1.10',
            'nameserver 10.0.0.53',
            'search corp.example.com',
            'options timeout:2',
            '; comment',
            'nameserver not-an-ip'
        )
        $servers = InModuleScope -ModuleName IdEntity -Parameters @{ Content = $content } {
            param($Content)
            ConvertFrom-IdEntityResolvConf -Content $Content
        }
        @($servers) | Should -Be @('192.168.1.10', '10.0.0.53')
    }

    It 'returns nothing for content without nameserver entries' {
        $servers = InModuleScope -ModuleName IdEntity { ConvertFrom-IdEntityResolvConf -Content @('# nothing here', 'search example.com') }
        @($servers).Count | Should -Be 0
    }
}
