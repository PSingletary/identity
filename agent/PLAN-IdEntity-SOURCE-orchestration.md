# PLAN — Orchestrating the three SOURCE research streams (IdEntity)

Status: ACTIVE — written 2026-12-27. Parent session drives this file; children read
`research/CONTRACT.md` and their plan file only.

Plan sources (inbox, untouched):
- `~/dev/_shared/docs/plans/PLAN-IdEntity-SOURCE-AD.md`      (prompt 01)
- `~/dev/_shared/docs/plans/PLAN-IdEntity-SOURCE-STYLE.md`   (prompt 02)
- `~/dev/_shared/docs/plans/PLAN-IdEntity-SOURCE-ENTRA.md`   (prompt 03)

Working tree: `~/dev/identity` — clone of https://github.com/PSingletary/identity
@ `6f02f60` (MIT, default branch `main`). Local only: nothing is pushed.

Goal: produce the verified, cited evidence base for all three streams under
`~/dev/identity/research/`, using exactly three long-lived Hermes subagents
(one per stream), kept productive across the turn boundary, with a parent-owned
gate that rejects unverifiable output.

## 1. Runtime facts that decide the shape

- A `delegate_task` child is a one-shot turn: it runs until it returns, then
  stops. It cannot spawn children, clarify, or schedule. Its conversation
  persists: `delegate_task(action='continue', subagent_id=...)` resumes the
  SAME child with its full context (sources already fetched, queries already
  tried), and `action='steer'` injects a correction into a running child.
- Background child results only arrive between parent turns, one message per
  spawn/continue call. The parent loop is therefore turn-driven, not a poll.
  The parent always ends its turn after dispatching continues.
- Session end (`/new`, `/stop`, process exit) kills children. Nothing durable
  lives inside a child: every leg must leave its state on disk
  (`research/STATE/<stream>.md`, `research/_cache/`, stream deliverables).
- Concurrency cap is `delegation.max_concurrent_children` (default 10). We use 3.
- Children inherit the parent model (deepseek/deepseek-v4.1-flash-1214; no
  `delegation` block in `~/.hermes/config.yaml`). Accepted default: inherit.
  If the gate shows contract failures that are model-driven, pin
  `delegation.model` to a stronger model in config and respawn from STATE.

## 2. Stream ↔ child map (1:1, child owns only its own directory)

| Stream | Plan | Output dir | Legs (in order) |
|---|---|---|---|
| AD | PLAN-IdEntity-SOURCE-AD.md | research/01-source-ad/ | SA-1 LDAP-Sharp-Edges -> SA-2 RSAT-Parity -> SA-3 ADSI-Archaeology -> SA-4 Existing-Artifact-Audit -> MERGE |
| STYLE | PLAN-IdEntity-SOURCE-STYLE.md | research/02-source-style/ | SA-1 Style-And-Help -> SA-2 Analyzer-And-Gate -> SA-3 Test-Strategy -> SA-4 Publishing-Gate -> SA-5 Architecture-And-Audit -> MERGE |
| ENTRA | PLAN-IdEntity-SOURCE-ENTRA.md | research/03-source-entra/ | SA-1 Module-Landscape (+auth) -> SA-2 Permissions (+scopes audit) -> SA-3 Graph-Semantics -> SA-4 Portal-Parity-And-Hybrid -> MERGE |

Each plan's "SUB-AGENT SPLIT" is executed as sequential LEGS inside the one
child for that stream (a child cannot delegate). SA-5/SA-4 audits that the plan
says "run last" stay last; MERGE is always the final leg.

`SA-k Web-Collector` is not a real unit of work: the contract's rule is that a
sub-agent without a working web tool returns `{"blocked":"no web access"}` and
contributes nothing. Each child runs a one-call web preflight at leg 0 and
returns blocked immediately if the tool is missing.

## 3. Shared scaffolding (parent-owned, written before spawn)

```
research/
  CONTRACT.md                  V1-V14 condensed, binding for all 3 streams
  _tools/cache_page.py         append one fetch record + store raw page text
  _tools/render_sources.py     build sources.md from corpus.json (no hand tables)
  _tools/verify.py             parent gate: schema, DoD, quote-verbatim check
  _cache/pages/<sha1(url)>.txt raw fetched text per URL (verifier + reuse)
  _cache/fetch-log.jsonl       append-only fetch log, one JSON line per fetch
  STATE/<stream>.md            child-written checkpoint after every leg
  01-source-ad/  02-source-style/  03-source-entra/   deliverables per plan §4
```

Write-safety: a child writes only its own stream dir, its own STATE file, its
own rows in corpus.json (the whole corpus.json is owned by one child, so
rewrites are safe), and appends to the shared fetch log via `cache_page.py`
(single O_APPEND line write). No child edits another stream's files or tools.

Fetch logging contract (per child, per fetched URL):

```
python3 research/_tools/cache_page.py --stream ad --url <url> --final-url <final_url> \
    --status 200 --title "<page title>" --file /path/to/saved_page_text.txt
```
The helper sha1s the URL, writes `_cache/pages/<sha1>.txt`, and appends
`{url, final_url, http_status, title, fetched_utc, text_file, bytes, sha256, stream}`
to `_cache/fetch-log.jsonl`. V1 still requires the child's OWN tool call to
have fetched the URL — the cache is verifier evidence, never a substitute fetch.

## 4. Keeping the children running — the parent loop

0. Preflight (parent): clone, scaffold, `verify.py` runs against empty dirs
   (must FAIL cleanly).
1. Spawn 3 background children in ONE `delegate_task` call. Each task carries:
   plan path, contract path, its output dir, leg list, leg budget, STATE format,
   return schema, blocked rule. Children read the plan file themselves (full).
2. Child leg budget: one leg per invocation, bounded at <= 60 tool calls or
   <= 15 fresh fetches, whichever comes first. At the budget: checkpoint to
   STATE, return `status: partial`, `next_leg` = same leg. Do not exceed.
3. On a child result message (between turns): run
   `python3 research/_tools/verify.py --stream <s>`.
   - FAIL on artifacts -> `continue` the SAME child with the exact failing
     checks and the instruction to repair and re-run them.
   - leg_done/partial with clean checks -> `continue` the SAME child with the
     next leg instruction (or, after MERGE, the stream's plan §5 DoD checklist).
4. Never respawn a stream while its child is alive; `continue` preserves the
   fetched-sources context and avoids re-fetching. Respawn a fresh child ONLY
   after session death or repeated blocked returns, seeding it with the path to
   `research/STATE/<stream>.md` and the failing gate output.
5. Anti-idle: a `partial` result is immediately followed by a `continue`
   ("resume from your STATE; remaining budget N"), not by a question to the user.
6. When a stream finishes MERGE + DoD and the gate passes, mark it DONE in this
   file and leave the child idle (keep the id; `continue` may still be needed
   for parent-found defects).

## 5. Parent gate (`research/_tools/verify.py`)

Per stream, exit 1 on any FAIL:
- every deliverable in that plan's §4 exists and is non-empty;
- `corpus.json` is valid JSON list; rows carry url, final_url, title, publisher,
  tier, topic, last_updated, fetched_utc, http_status, status, quotes,
  relevance, notes, conflict; `status` in ok|archived-only|dead; ok rows have
  http_status 200;
- every corpus url has a matching line in `_cache/fetch-log.jsonl` whose
  http_status is 200 or whose status is archived-only, and the row's
  `fetched_utc` is non-empty ISO-8601;
- every `quotes[].text` is <= 60 words and appears verbatim in the cached page
  text for that url (whitespace-normalized, markdown-emphasis-stripped);
- tier 1/2 counts: AD >= 40 distinct; STYLE and ENTRA >= 25 distinct (plan DoD
  names 40 for AD only; the others are floors, not the target);
- `unverified_claims.md` and `dead_links.md` exist (unverified may say "none");
- `findings.md` has >= 15 numbered items (AD, STYLE);
- `sources.md` matches `render_sources.py` output (no hand-edited table drift);
- STYLE: `PSScriptAnalyzerSettings.proposed.psd1` parses under `pwsh` if present.

## 6. Done (whole job)

All three streams: gate PASS, then the plans' own §5 checklists answered line by
line in each stream's STATE. Parent commits `research/` deliverables (not
`_cache/pages/`) locally — push is deferred to an owner ruling (DP-1).

## 7. Failure modes and the answer

| Failure | Answer |
|---|---|
| child has no web tool | returns `{"blocked":"no web access"}`; respawn once; if blocked again, stop and report — do not fabricate |
| child hits turn/time limit mid-leg | `partial` + STATE; parent continues same child from STATE |
| quote-verbatim gate fails repeatedly | steer the child: re-fetch, re-copy the quote from the fetched text, never paraphrase |
| child invents a URL | fetch-log lookup fails -> gate FAIL -> continue with "URL not in fetch-log; fetch or drop the row" |
| session dies | new session reads this file + STATE files, spawns 3 children seeded with STATE and the gate output |
| child drifts from plan (writes code, skips a deliverable) | steer with the plan's anti-goals and the missing deliverable list |

## 7a. Progress log (parent-maintained; verified by `verify.py --stream all`)

| Time (UTC) | AD (sa-0-775fdafc) | STYLE (sa-1-85ad62e7) | ENTRA (sa-2-fe76a4c9) |
|---|---|---|---|
| 2026-12-27 ~17:40 | leg 1 partial: 15 rows / 96 quotes verified, SA-1 resumed for remaining attributes | leg 1 partial: 13 rows / 39 quotes verified, SA-1 resumed for PoshCode sections + help mechanics | leg 1 done: 13 rows / 62 quotes verified; now SA-2-Permissions |
| 2026-12-27 ~20:00 | SA-1 done: 30 rows / 202 quotes, tier12 30/40; SA-2-RSAT-Parity running | SA-1 done: 35 rows / 134 quotes, tier12 17/25; SA-2-Analyzer-And-Gate running | SA-2-Permissions running |
| 2026-12-27 ~20:30 | SA-2 leg 1: 151-cmdlet TOC enumerated, 13 contracts verified, 45 rows / 290 quotes, tier12 45/40; SA-2 resumed for the 15 IdEntity-covered cmdlet pages | SA-2 running | SA-2 leg 1: 27 rows / 117 quotes, 4 PENDING operations; SA-2 resumed |
| 2026-12-27 ~20:50 | SA-2 resumed | SA-2 done: 50 rows / 180 quotes, 79 rules, psd1 parses; SA-3 running | SA-2 done: 37 rows / 159 quotes, 0 PENDING, tier12 37/25; SA-3 running |
| 2026-12-27 ~21:15 | SA-3 done: 75 rows / 419 quotes, tier12 68/40; SA-4 running | SA-3 done: 65 rows / 231 quotes; SA-4 done: 79 rows / 300 quotes, tier12 36/25; SA-5 running | SA-3 done: 52 rows / 242 quotes, tier12 52/25; SA-4 running |
| 2026-12-27 ~21:30 | DONE: MERGE clean, gate PASS (81 rows, 72 tier12, 455 quotes, 22 findings), commit 020f7ee | DONE: MERGE clean, gate PASS (95 rows, 38 tier12, 344 quotes, 21 findings), commit 936b766 | SA-4 done: 67 rows / 312 quotes, tier12 67/25; MERGE running |
| 2026-12-27 ~21:45 | DONE | DONE | DONE: MERGE clean, gate PASS (67 rows, 67 tier12, 312 quotes, 19 findings), commit 81e566c |

Final gate: `python3 research/_tools/verify.py --stream all` exits 0 (ad PASS, style PASS, entra PASS).
All streams committed locally on branch research/source-evidence (DP-1 default: no push).
Committed: AD 020f7ee, STYLE 936b766, ENTRA 81e566c, scaffolding 7532992.

Scope ruling recorded (parent, 2026-12-27): rsat-parity.md keeps one row for all 151
enumerated ActiveDirectory cmdlets; the 15 IdEntity-covered cmdlets get
page-verified -Identity/-Properties/-Filter/-SearchBase cells, and the ~123
cmdlets IdEntity does not attempt keep the module-index synopsis plus an explicit
"parameter contract not individually verified" status (also in
unverified_claims.md). Rationale: each contract needs its own page fetch; the
parity baseline that matters is the covered set, and the limitation is disclosed.

Gate state at last run: all three streams PASS every per-row check (schema, fetch-log
membership, verbatim quote match, fetched_utc, tier validity); FAIL only on
deliverables belonging to later legs and the tier-1/2 floor (ad 15/40,
style 12/25, entra 13/25).

## 8. Open decisions (defaults chosen; one-line override accepted)

- DP-1 push: OWNER RULED 2026-12-27: a+b+c.
  (a) local commits — done (020f7ee, 936b766, 81e566c, 6d14080).
  (b) GitHub origin push — done 2026-12-27: branch research/source-evidence
  pushed @423ce4a using the live PAT in Bitwarden item "GitHub", field
  `BW hermes-cli` (repo+workflow scopes). The item's login password is the
  account password, not a PAT — fetch the field, not `.login.password`.
  (c) Tangled mirror — done: remote `tangled` = git@tangled.org:did:plc:twwaknc7dyrvj3fwzcmcmpra
  (repo psingletary.com/identity-mirror, main stayed at 6f02f60); branch
  research/source-evidence pushed at 6d14080.
- DP-2 model: (a) [rec] inherit the parent flash model, let the gate catch
  contract failures; (b) pin `delegation.model` to a stronger model first.
- DP-3 what is committed: (a) [rec] commit deliverables + corpus + tools,
  gitignore `research/_cache/pages/` (large raw text) and `.citations/`;
  (b) commit everything including cached pages.
