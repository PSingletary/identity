# Agent guardrails — IdEntity

Rules learned the hard way during the 2026-12 review of this repo. Follow them for any change here.

1. **Verify every SDK name against the installed module first.** Cmdlet names, parameter names and error types come from the real Microsoft.Graph / Microsoft.Entra module (`Get-Command`, `Get-Help`, `(Get-Command X).Parameters`), never from memory or docs alone. `Get-Command -Module Microsoft.Graph` misses submodule cmdlets, so resolve by module-name prefix (`Microsoft.Graph*`, `Microsoft.Entra*`).

2. **Never select the first of several matches.** A lookup that feeds an action must require exactly one match; ambiguity is an error that lists the candidates. Getting the first row out of an LDAP search and deleting it is how the wrong account gets destroyed.

3. **An audit check that doesn't run in CI will rot.** A test that only runs when someone remembers, or that silently skips when a module is missing, is not a check. Wire it into a job (unit, sdk-contract, integration) or it will stop being true.

4. **Fakes must be as strict as the real thing.** A test fake that accepts parameters the real cmdlet lacks hides dropped-parameter bugs. Keep a conformance test that diffs fake parameter surfaces against the installed cmdlets.

5. **Destructive cmdlets validate the target object's type before acting** — including when the identity is a bare distinguished name. A DN bypasses a class filter if you let it.

6. **Never turn a parameter into a silent drop.** If a requested switch or parameter cannot bind, fail loudly (`IdEntityEntraParameterUnsupported`); only cosmetic parameters may fall back to a warning.

Code rules that came out of the same review:

- Escape Graph OData string literals by doubling the apostrophe (`'` → `''`) before interpolating them into a filter.
- Never set `SearchRequest.SizeLimit` for a client-side cap: the server answers LDAP result 4 (sizeLimitExceeded) instead of truncating. Enforce the cap locally and warn once when results are truncated.

## Gates (run before every commit)

```powershell
./tests/run-tests.ps1                                                # exit code 0
Invoke-ScriptAnalyzer -Path ./src -Recurse -Severity Information     # 0 findings
./build.ps1                                                          # builds clean; built module imports in < 3 s
```
