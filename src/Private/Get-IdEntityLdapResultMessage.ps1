#Requires -Version 7.4

function Get-IdEntityLdapResultMessage {
<#
.SYNOPSIS
    Maps an LDAP result code (RFC 4511 wire code, e.g. 49) to actionable,
    human-readable guidance.

.DESCRIPTION
    Takes the raw wire code from LdapException.ErrorCode. It deliberately does
    NOT use the .NET ResultCode enum: the Unix implementation of that enum
    carries sequential indices (e.g. Unavailable = 28), not the wire codes
    (Unavailable = 52).
#>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [int]$ResultCode
    )
    process {
        switch ([int]$ResultCode) {
            0 { 'The operation completed successfully.' }
            1 { 'The server reported an operations error (server-side misconfiguration or the request was malformed at the protocol level).' }
            2 { 'The server reported a protocol error - the LDAP request was malformed or the server expects a different protocol version.' }
            3 { 'The operation exceeded the server time limit. Narrow the search or raise the timeout via -SessionOption @{ OperationTimeoutSeconds = ... }.' }
            4 { 'The result set exceeded the size limit. The results returned are incomplete - narrow the filter or page the search.' }
            5 { 'The compare operation returned false.' }
            6 { 'The compare operation returned true.' }
            7 { 'The server does not support the requested authentication method. On macOS/Linux, Negotiate requires SASL GSSAPI (Kerberos) support - otherwise use -AuthType Basic over -TlsMode Ldaps.' }
            8 { 'The server requires a strong (TLS/SASL-protected) authentication method. Use -TlsMode Ldaps or StartTls.' }
            10 { 'The server returned a referral - the object lives in another naming context or on another server.' }
            11 { 'The server administrative limit was exceeded - narrow the search.' }
            12 { 'The server does not support a critical LDAP control this module requested.' }
            13 { 'The server requires confidentiality: the operation must run over TLS (use -TlsMode Ldaps).' }
            14 { 'The server requires the SASL bind to continue (multi-step authentication).' }
            16 { 'The attribute does not exist on the object or in the schema - check the attribute name.' }
            17 { 'The attribute type is undefined in the schema - check the attribute name.' }
            18 { 'The attribute is not indexed for the requested match type (e.g. substring search on a DN-only attribute).' }
            19 { 'The value violates the attribute or object constraint - check the value format (length, syntax, uniqueness) or the password policy.' }
            20 { 'The attribute or value already exists.' }
            21 { 'The attribute value has an invalid syntax for the schema definition.' }
            32 { 'The object was not found - check the identity (DN, GUID, SID, or name).' }
            36 { 'An alias could not be dereferenced while resolving the request.' }
            48 { 'The authentication method is inappropriate for this server (e.g. anonymous where credentials are required).' }
            49 { 'Authentication failed: invalid credentials. Check the username (DOMAIN\user or user@domain) and password, and confirm the account is not disabled or locked.' }
            50 { 'Insufficient access rights: the bound identity lacks permission for this operation. Delegate the required permission or bind with a more privileged account.' }
            51 { 'The server is busy - retry the operation.' }
            52 { 'The LDAP server is unavailable: wrong host/port, a firewall is blocking, or TLS is required on this port (try -TlsMode Ldaps or Auto).' }
            53 { 'The server is unwilling to perform the operation - often a password-policy violation, a simple bind over an unencrypted channel, or a DC-only operation sent to a non-DC.' }
            54 { 'A referral loop was detected.' }
            64 { 'The naming is invalid - check the distinguished name construction.' }
            65 { 'The operation violates the object class rules (e.g. a mandatory attribute is missing).' }
            66 { 'The operation is not allowed on a non-leaf object (children exist).' }
            67 { 'The operation is not allowed on the naming attribute (RDN).' }
            68 { 'The entry already exists.' }
            69 { 'Modifying the objectClass is prohibited.' }
            71 { 'The operation would affect multiple directory servers.' }
            80 { 'The server reported an unspecified error.' }
            default { ('The LDAP server reported result code {0} ({1}).' -f [int]$ResultCode, $ResultCode) }
        }
    }
}
