#Requires -Version 7.4

function ConvertTo-AdUnicodePwd {
<#
.SYNOPSIS
    Encodes a password for the Active Directory unicodePwd attribute per
    KB269190: UTF-16LE bytes of the password SURROUNDED BY literal double
    quotes.

.DESCRIPTION
    The quotes are part of the attribute value, not PowerShell syntax:
    the bytes on the wire must be UTF-16LE of "P@ssw0rd!" - including the
    double quotes. AD only accepts this over a confidential channel (LDAPS /
    StartTLS / Kerberos-sealed), which Set-AdAccountPassword enforces.

    The plain text never leaves this function and is never logged.
#>
    [CmdletBinding()]
    # [object[]] listed because of the comma-wrap return (a bare byte[] return
    # would be enumerated by the output pipeline; see the note in process).
    [OutputType([byte[]], [object[]])]
    param(
        [Parameter(Mandatory)]
        [securestring]$Password
    )
    process {
        $networkCredential = [System.Net.NetworkCredential]::new([string]::Empty, $Password)
        $quoted = '"' + $networkCredential.Password + '"'
        $bytes = [System.Text.Encoding]::Unicode.GetBytes($quoted)
        # Comma-wrap: a bare byte[] return would be ENUMERATED by the output
        # pipeline, and the caller would receive loose bytes instead.
        return , $bytes
    }
}
