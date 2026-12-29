# Integration tests — Samba AD DC harness

**Disposable lab credentials.** Integration tests and CI use a throwaway
lab-only password. CI generates a fresh random value per run, masks it, and
exports `IDENTITY_TEST_PASSWORD` to the Samba container and the test step.
The fallback in `docker-compose.integration.yml` and the local example
environment below are disposable lab credentials: never reuse them for a
real directory.

The integration tests (`*.Integration.Tests.ps1`, tagged `Integration`) run
against a throwaway Samba AD DC container. They never run in the default
unit-test pass; they are gated behind environment variables and the
`-Integration` switch. When `-Integration` is used, missing harness
variables (or a Linux run without `IDENTITY_TEST_LDAPS_TRUSTED=1`) fail the
run loudly instead of skipping the suite.

## The harness

`docker-compose.integration.yml` at the repo root brings up a Samba 4 domain
controller (realm `corp.example.com`, admin `CORP\Administrator`):

```bash
docker compose -f docker-compose.integration.yml up -d
# wait ~15s for the DC to publish; then check:
docker compose -f docker-compose.integration.yml exec samba-dc \
    smbclient -L localhost -U 'CORP\Administrator%P@ssw0rd-lab!'
```

Environment for the test run:

```bash
# add the DC certificate name to /etc/hosts (127.0.0.1 DC01.corp.example.com) and trust
# the Samba CA (see caveats); on Linux also export IDENTITY_TEST_LDAPS_TRUSTED=1 so the
# LDAPS/password tests run against the trusted CA instead of skipping.
export IDENTITY_TEST_DC=DC01.corp.example.com
export IDENTITY_TEST_USER='CORP\Administrator'
export IDENTITY_TEST_PASSWORD='P@ssw0rd-lab!'
export IDENTITY_TEST_LDAPS_TRUSTED=1
```

```powershell
./tests/run-tests.ps1 -Integration
```

The integration suite: connects (LDAPS and StartTLS-excluded on Unix),
reads rootDSE, creates an OU / user / group / computer, sets a password
over a secure channel, enables/disables/unlocks, adds and removes group
members (including a group with more than the 1500-value range limit),
moves and renames objects, removes the OU with the tree-delete control,
and cleans up after itself. It also exercises the GEN-1/2/3 filter and
result-limit behavior and the AD-1/AD-2 targeting safety rules against the
real Samba DC (computer exclusion, strict comparisons, client-side
truncation, ambiguous-name rejection, DN/name type checks).

## Which platform is covered by which test

- `tests/Unit/AdSafety.Review.Tests.ps1` (AD-3) runs on macOS, Ubuntu, and
  Windows, including the `windows-latest` CI job. It generates a CA and leaves
  in-process with .NET `CertificateRequest` and invokes the
  `VerifyServerCertificateCallback` delegate directly: signature, chain to the
  configured CA, hostname mismatch, SAN match, wildcard/IP SAN, CN fallback,
  and fail-closed behavior. It does not open a live Windows LDAPS connection.
- `integration-samba` (Ubuntu) covers the Linux trust path only: the Samba CA
  is trusted in `/usr/local/share/ca-certificates`, and
  `DC01.corp.example.com` is mapped to `127.0.0.1` in `/etc/hosts`. It does
  not exercise the Windows callback.

## Samba caveats (honesty section)

- Samba autogenerates a self-signed LDAPS certificate with no SAN extension:
  CN `DC01.corp.example.com`, signed by the local CA at
  `/var/lib/samba/private/tls/ca.pem` in the container. Trust that CA in the
  system store and connect with `-Server DC01.corp.example.com` (add it to
  `/etc/hosts` as 127.0.0.1) so the hostname check passes. The compose file
  publishes its ports on 127.0.0.1 only, so a host DNS stub on another
  loopback address (systemd-resolved on 127.0.0.53 / 127.0.0.100) cannot
  collide with the Samba DNS port.
- The ranged-retrieval test needs the Samba "max range" default (1500);
  the suite creates 1501+ member groups to exercise `member;range=`.
- CI runs these tests: the `integration-samba` job (ubuntu-latest) generates a
  random per-run password (masked, not a literal in `ci.yml`), starts the
  compose stack with `IDENTITY_TEST_PASSWORD` (the compose file interpolates
  `DOMAINPASS`), waits for the rootDSE, trusts
  `/var/lib/samba/private/tls/ca.pem`, maps `DC01.corp.example.com` to
  127.0.0.1 and runs `./tests/run-tests.ps1 -Integration` with
  `IDENTITY_TEST_DC=DC01.corp.example.com`,
  `IDENTITY_TEST_USER='CORP\Administrator'` and
  `IDENTITY_TEST_LDAPS_TRUSTED=1`. On Linux without that last variable the
  runner fails loudly for `-Integration` instead of skipping the LDAPS tests
  (the .NET LDAP stack validates Unix LDAPS against the system trust store,
  not the IdEntity callback).

## Bringing it down

```bash
docker compose -f docker-compose.integration.yml down -v
```
