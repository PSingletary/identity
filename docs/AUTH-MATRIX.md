# AUTH-MATRIX.md — Authentication × TLS × Platform

Every combination of authentication type and TLS mode on each supported
platform, with what works, what fails, and why. Grounded in verification
against .NET 10 / PowerShell 7.5 on macOS (the Unix
`System.DirectoryServices.Protocols` implementation) and the Windows
implementation shipped with PowerShell 7.

Platforms: **macOS**, **Linux**, **Windows**. TLS modes: **Ldaps** (port 636
+ `SessionOptions.SecureSocketLayer`), **StartTls** (port 389 +
`StartTransportLayerSecurity()`), **None** (plaintext port 389). Auth types:
**Basic** (simple bind), **Negotiate** (Kerberos via GSSAPI on Unix, SSPI on
Windows), **Anonymous**, **Cert** (SASL EXTERNAL with a TLS client
certificate).

## Matrix

| Auth \ TLS | Ldaps (636) | StartTls (389+TLS) | None (389) |
|---|---|---|---|
| **Basic** | ✅ macOS / Linux / Windows | ✅ Windows only | ⚠️ refused without `-AllowUnencrypted` (all platforms) |
| **Negotiate** | ✅ Windows; ⚠️ macOS/Linux (see note K) | ✅ Windows only | ✅ Windows; ⚠️ macOS/Linux (see note K) |
| **Anonymous** | ✅ macOS / Linux / Windows | ✅ Windows only | ✅ macOS / Linux / Windows (if the DC allows) |
| **Cert (SASL EXTERNAL)** | ✅ Windows only | ✅ Windows only | n/a (no TLS channel) |

## Notes

**Note K (Negotiate on macOS/Linux).** .NET's Unix implementation performs
SASL through the system GSSAPI library (Heimdal on macOS; MIT krb5 on most
Linux distributions). Requirements: `kinit user@REALM` before connecting
(realm UPPERCASE), a valid `/etc/krb5.conf` pointing at the AD KDC, and a
DC that permits SASL GSSAPI. If the server rejects the mechanism (wire
code 7, "authentication method not supported") or the bind fails, use
`-AuthType Basic -TlsMode Ldaps` — functionally equivalent for
administration. See docs/macOS-kerberos-setup.md. Negotiate binds without
TLS are acceptable because Kerberos signs/seals the channel itself.

**Note C (certificate validation).**

- Windows: full control — `-SessionOption @{ CertificateAuthorityPath = ... }`
  installs a real `VerifyServerCertificateCallback` (built by
  `New-IdEntityCertificateValidator`) on the connection, and
  `SkipCertificateValidation` works. The callback:
  - **Chain**: builds an `X509Chain` with `CustomRootTrust` from the CA file —
    a PEM file (all certificates in it are trusted as roots) or a single DER
    certificate. A missing, unreadable, or empty CA file throws
    `IdEntityCaCertificateNotFound` when the option is created.
  - **Hostname**: matches the connection's server name against the certificate's
    Subject Alternative Names — DNS SANs case-insensitively, a wildcard
    `*.example.com` covering exactly one left-most label (`dc.example.com`, not
    `a.b.example.com`), IP SANs when the server name is an IP literal. If the
    certificate has no SAN extension at all, the Subject CN is used.
  - **Fail-closed**: returns `$true` only when both the chain and the hostname
    pass; any failure or exception returns `$false`.
  - `SkipCertificateValidation` (without a CA path) returns a delegate that
    accepts any certificate and writes a warning — labs only.
  - Neither option set: the platform default (system trust store) applies.
- macOS/Linux: **.NET does not allow setting the certificate-validation
  callback or `TrustedCertificatesDirectory` before the connection exists**
  (the property setters fail with LDAP 0x51). Consequences:
  - `CertificateAuthorityPath` cannot be installed (a warning explains this) —
    the chain + hostname validator above is honoured on **Windows only**.
    Trust the CA in the **system trust store** instead, e.g. on macOS:
    `sudo security add-trusted-cert -d -r trustRoot -k /Library/Keychains/System.keychain ca.pem`
    (Linux: add to the system CA bundle and run `update-ca-trust` /
    `update-ca-certificates`).
  - `SkipCertificateValidation` is ignored (warning) — there is no way to
    disable validation on Unix; an untrusted server cert fails the
    connection. This is intentional on .NET's side.

**Note S (StartTls).** The Unix implementation of
`System.DirectoryServices.Protocols` has **no public
`StartTransportLayerSecurity()` method** (verified by reflection), so
`-TlsMode StartTls` is a `PlatformNotSupported` error on macOS/Linux.
`-TlsMode Auto` handles this: on Windows it tries LDAPS then StartTLS; on
macOS/Linux it is LDAPS-only (mirroring Maester's AD connector behavior).

**Note E (SASL EXTERNAL / client certificate).** SASL EXTERNAL requires the
TLS client certificate to be offered through `SessionOptions.QueryClientCertificate`,
which (like the validation callback) is not usable pre-connect on Unix.
`Connect-AdDirectory -ClientCertificate` therefore errors with guidance on
macOS/Linux. Windows supports it fully.

**Note P (password operations).** AD itself requires a confidential channel
for `unicodePwd`: `Set-AdAccountPassword` refuses a cleartext simple-bind
session (Basic auth + TlsMode None) up front. Kerberos-sealed (Negotiate)
sessions and TLS sessions are both accepted by AD.

**Note R (plaintext refusal).** `-AuthType Basic` with no TLS on any
platform is refused by the module itself (`IdEntityPlaintextBindRefused`)
unless you pass `-AllowUnencrypted` — a simple bind without TLS sends the
password in cleartext, and Windows Server 2025+ DCs reject it by default.
Negotiate and Anonymous are never refused on channel-security grounds
(Kerberos protects itself; anonymous carries no secret).

## PowerShell-command cheat sheet

```powershell
# macOS/Linux, safest and most common: LDAPS + simple bind
Connect-AdDirectory -Server dc01.corp.example.com -TlsMode Ldaps `
    -AuthType Basic -Credential (Get-Credential)

# macOS with a Kerberos ticket (see docs/macOS-kerberos-setup.md)
kinit patrick@CORP.EXAMPLE.COM
Connect-AdDirectory -Server dc01.corp.example.com -AuthType Negotiate

# Windows, client certificate (SASL EXTERNAL)
$cert = [System.Security.Cryptography.X509Certificates.X509Certificate2]::CreateFromPemFile('user.pem')
Connect-AdDirectory -Server dc01 -AuthType Basic -ClientCertificate $cert -TlsMode Ldaps

# Discovery via DNS SRV + Auto TLS
Connect-AdDirectory -Domain corp.example.com
```

## Credential retention in sessions (security note)

Pooled AD sessions keep the caller's PSCredential so they can transparently
reconnect after a server failure (LDAP 0x51). Two properties of this design:

- **Session objects never expose the credential.** The objects returned by
  `Connect-AdDirectory` and `Get-AdDirectorySession` are views without the
  Credential property; the credential lives only on the module-internal
  pool record for the rebind path.
- **On macOS/Linux, .NET SecureString is plaintext in process memory.**
  This is a .NET-on-Unix platform property (there is no DPAPI), not an
  IdEntity behavior; anything running in the same PowerShell process can
  read process memory. Keep long-lived sessions short on shared hosts and
  run `Disconnect-AdDirectory` when done — it disposes the connection and
  drops the retained credential.

Negotiate/Kerberos sessions store no credential at all (the GSSAPI ticket
cache is used).

## Entra ID authentication notes

`Connect-IdEntityEntra` signs in through `Connect-MgGraph` (Microsoft.Graph,
primary) or `Connect-Entra` (`-UseEntraModule`, Microsoft.Entra). Both work
with submodule-only installs (`Microsoft.Graph.*` / `Microsoft.Entra.*`):
availability is probed by module-name prefix and the connect cmdlet is
resolved without `-Module` (`Get-Command -Module Microsoft.Graph` returns
nothing when only submodules are installed).

- **Interactive delegated (default)**: browser sign-in with `-Scopes`.
- **Device code**: `-UseDeviceCode` passes `UseDeviceCode` to the backend
  connect cmdlet (the Graph parameter name; `UseDeviceAuthentication` is
  only an alias). It requires a backend whose connect cmdlet accepts
  `UseDeviceCode` or an alias — Microsoft.Graph 2.42.0 and
  Microsoft.Entra 1.3.0 both do. If the loaded SDK does not accept it (or
  any other parameter that defines the auth flow: `ClientSecretCredential`,
  `CertificateThumbprint`, `ClientId`, `TenantId`, `Environment`, `Scopes`,
  `NoWelcome`), the call fails with `IdEntityEntraParameterUnsupported`
  instead of dropping the parameter.
- **App-only**: `-AppOnly -TenantId -ClientId -CertificateThumbprint` or
  `-ClientSecret` (passed as the SDK's `-ClientSecretCredential`) —
  unchanged. Permissions and directory roles per cmdlet are in
  `docs/entra-scopes.md`.
