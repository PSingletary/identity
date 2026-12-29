# macOS Kerberos setup for `Connect-AdDirectory -AuthType Negotiate`

Negotiate authentication on macOS goes through .NET's system-GSSAPI path:
PowerShell does not implement Kerberos itself, it asks the OS Kerberos
stack. Two stacks are available and which one is in play matters.

## Which Kerberos do you have?

| Stack | Where it comes from | Config file |
|---|---|---|
| **Heimdal** | built into macOS (`/usr/bin/kinit` is Heimdal) | `/etc/krb5.conf` (macOS keeps it in sync with directory utility settings) |
| **MIT krb5** | `brew install krb5` (keg-only) | `/opt/homebrew/etc/krb5.conf` |

Only one of them services the GSSAPI calls .NET makes. The system Heimdal
works out of the box for basic setups; a Homebrew krb5 only takes effect
if the environment consistently points at it (e.g. OpenLDAP tooling built
against Homebrew libraries), so unless you have a reason, stay on Heimdal.

## Configure the realm

`/etc/krb5.conf` (system-wide) — for realm CORP.EXAMPLE.COM:

```ini
[libdefaults]
    default_realm = CORP.EXAMPLE.COM
    rdns = false
    udp_preference_limit = 1

[realms]
    CORP.EXAMPLE.COM = {
        kdc = dc01.corp.example.com
        admin_server = dc01.corp.example.com
    }

[domain_realm]
    .corp.example.com = CORP.EXAMPLE.COM
    corp.example.com = CORP.EXAMPLE.COM
```

DNS SRV discovery (`_kerberos._udp.CORP.EXAMPLE.COM`) also works if you
skip the `[realms]` section and your DNS hosts the records.

## Get a ticket, connect

```bash
kinit patrick@CORP.EXAMPLE.COM    # realm is UPPERCASE; it is the UPN suffix
klist                              # verify TGT exists
```

```powershell
Connect-AdDirectory -Server dc01.corp.example.com -AuthType Negotiate
# or with DNS SRV discovery:
Connect-AdDirectory -Domain corp.example.com -AuthType Negotiate
```

The bind reuses the existing ticket cache — **no password is passed to or
stored by the module**. `KRB5CCNAME` controls which cache is read; leave it
alone unless you manage multiple principals, in which point `KRB5CCNAME=FILE:/tmp/krb5cc_admin klist` selects a specific cache per invocation.

## When Negotiate fails on macOS

- **wire code 7 (AuthMethodNotSupported)**: the DC or the Unix SASL path
  did not accept GSSAPI. Fallback: `Connect-AdDirectory -AuthType Basic
  -TlsMode Ldaps -Credential (Get-Credential)` — functionally equivalent
  for every operation in this module.
- **"unable to reach realm"** at `kinit`: check `/etc/krb5.conf`, KDC DNS,
  and that the realm is UPPERCASE.
- **clock skew**: Kerberos is strict about time; ensure NTP.

The AD half of IdEntity never *requires* Kerberos — LDAPS + simple bind is
always available. Kerberos adds SSO (no password prompt) and a
self-sealing channel that satisfies the password-operation confidentiality
requirement without TLS.

## Certificate validation on macOS

A custom directory CA cannot be supplied through the LDAP certificate
callback on macOS: .NET cannot set `VerifyServerCertificate` before the
connection exists. On Windows `-SessionOption @{ CertificateAuthorityPath =
... }` installs `New-IdEntityCertificateValidator`'s callback, which checks
the chain against the CA file and the server hostname (SAN DNS/IP, wildcard,
CN fallback; fail-closed). On macOS/Linux trust the CA in the system trust
store instead (see docs/AUTH-MATRIX.md note C).
