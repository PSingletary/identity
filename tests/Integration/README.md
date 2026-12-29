# Integration tests — Samba AD DC harness

The integration tests (`*.Integration.Tests.ps1`, tagged `Integration`) run
against a throwaway Samba AD DC container. They never run in the default
unit-test pass; they are gated behind environment variables and the
`-Integration` switch.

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
and cleans up after itself.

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
- CI runs these tests: the `integration-samba` job (ubuntu-latest) starts
  the compose stack, waits for the rootDSE, trusts
  `/var/lib/samba/private/tls/ca.pem`, maps `DC01.corp.example.com` to
  127.0.0.1 and runs `./tests/run-tests.ps1 -Integration` with
  `IDENTITY_TEST_DC=DC01.corp.example.com`,
  `IDENTITY_TEST_USER='CORP\Administrator'`,
  `IDENTITY_TEST_PASSWORD='P@ssw0rd-lab!'` and
  `IDENTITY_TEST_LDAPS_TRUSTED=1`. On Linux without that last variable the
  LDAPS/password tests skip themselves (the .NET LDAP stack validates Unix
  LDAPS against the system trust store, not the IdEntity callback).

## Bringing it down

```bash
docker compose -f docker-compose.integration.yml down -v
```
