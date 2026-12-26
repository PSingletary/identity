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
export IDENTITY_TEST_DC=localhost
export IDENTITY_TEST_USER='CORP\Administrator'
export IDENTITY_TEST_PASSWORD='P@ssw0rd-lab!'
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

- Samba's self-signed LDAPS certificate will NOT validate against a system
  trust store. For the harness, import `./samba-certs` into your trust
  store, or on macOS use a plaintext session with `-AllowUnencrypted` for
  the non-password tests — the password tests then skip themselves
  (AD enforces confidentiality; Samba honors it).
- The ranged-retrieval test needs the Samba "max range" default (1500);
  the suite creates 1501+ member groups to exercise `member;range=`.
- CI does not run these tests (no AD container in the hosted runners);
  they exist for local verification and a self-hosted runner can run them
  with the compose file.

## Bringing it down

```bash
docker compose -f docker-compose.integration.yml down -v
```
