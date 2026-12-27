# dead_links.md — requested URLs that did not return HTTP 200

Fetched 2026-12-27 (UTC), logged in `research/_cache/fetch-log.jsonl` with the observed status.
Live replacements were fetched for the first two (no archive.org snapshot needed).

| Requested URL | Observed status | What the brief expected | Live substitute used instead |
|---|---|---|---|
| https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_functions_cmdletbinding | 404 | about_Functions_CmdletBinding | https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_functions_cmdletbindingattribute (HTTP 200; its Keywords section lists about_Functions_CmdletBinding_Attribute) |
| https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_shouldprocess | 404 | about_ShouldProcess | No about_ShouldProcess page exists at that URL; ShouldProcess semantics cited from about_Functions_Advanced_Methods (200) and https://learn.microsoft.com/en-us/powershell/scripting/developer/cmdlet/requesting-confirmation (200) |
| https://www.powershellgallery.com/packages/IdEntity | 404 | name-availability probe for IdEntity | Page Not Found: no package named IdEntity at fetch time. FAQ says an unlisted package still resolves at `/packages/<name>`, so a 404 indicates the name is unused |
| https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_psanalyzer | 404 | about_PSScriptAnalyzer (include only if it exists) | Probe result: does not exist as an about_ topic; no substitute cited. PSScriptAnalyzer rules live in its GitHub docs (SA-2 leg) |

Notes:
- The 404 for `about_shouldprocess` was returned both times it was tested (first batch and via the
  search-results fallback on the 404 page); the page title logged was "404 - Content not found".
- The `about_psanalyzer` probe was logged with status 404 and title "404 - Content not found".
- No other requested URL failed. All 15 PoshCode sections on the landing TOC plus
  `Best-Practices/Writing-Parameter-Blocks.md` (listed only in the Best-Practices TOC) were fetched
  at pinned SHA d1c6ae146b1060ec4844afc393161c6237bd85a7 and returned HTTP 200.
