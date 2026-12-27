# Verification contract — binding on all three SOURCE streams

Source of truth: section 1 ("VERIFICATION CONTRACT — NON-NEGOTIABLE") of
`~/dev/_shared/docs/plans/PLAN-IdEntity-SOURCE-AD.md` (V1-V10),
`PLAN-IdEntity-SOURCE-STYLE.md` (V11-V12 extra), and
`PLAN-IdEntity-SOURCE-ENTRA.md` (V13-V14 extra). This file condenses them for
shared use; the plan file for your stream remains the governing spec — read it
in full before your first action.

## Rules

V1  A URL may appear in your output ONLY if your own tool call fetched it and
    got HTTP 200 (or a recorded redirect you followed). Record: status, final
    URL, fetch time (UTC, ISO-8601), page title. Log every fetch with
    `research/_tools/cache_page.py` (see below).
V2  Never cite a search-result snippet as evidence. Open the page and quote it.
V3  Every factual claim carries: URL + verbatim quote (<= 60 words) + the page's
    own "last updated" date if it displays one. Claims without all three are not
    admissible. Set `last_updated` to `unknown` only when the page shows none.
V4  Unconfirmed items go ONLY in `unverified_claims[]` (or
    `unverified_claims.md`) with a reason and confidence. Never in the corpus.
V5  Dead link: attempt `https://web.archive.org/web/2026/<url>`. Emit status
    "archived-only" plus the snapshot URL. Keep the original dead URL in
    `dead_links.md` (and `dead_links[]`).
V6  Authority tiers:
      tier1 microsoft-official (learn.microsoft.com, MS product team blogs)
      tier2 microsoft-archived (devblogs.microsoft.com/scripting etc. — explicitly archived)
      tier3 community-maintained (repos, maintainer blogs, PowerShell Gallery descriptions)
      tier4 third-party blog/forum
    Semantics (what LDAP/AD/Graph actually does) may rest only on tier1/tier2.
    Tier3/4 may inform style, idiom and UX only, and must be labelled as such.
V7  Record repo licence and commit SHA for anything you quote from source.
    Never propose copying code without its licence named.
V8  Do not invent cmdlet names, parameter names, LDAP attribute names, OIDs, or
    error codes. ENUMERATE them from a live index: module cmdlet TOC pages, the
    repo's docs/Rules directory listing, `Get-Command` output you pasted, or the
    LDAP RFC/MS-AD schema docs. State how you enumerated.
V9  If two live sources disagree, record both verbatim and flag `conflict: true`.
    Never silently resolve.
V10 Output must be simultaneously machine-readable (corpus.json) and
    human-auditable (sources.md) with the same rows, sorted tier then topic.
    Generate sources.md with `research/_tools/render_sources.py` — never
    hand-edit the table.
V11 (STYLE) Rule names, parameter names and manifest keys must be enumerated
    from the live artefact that owns them — the PSScriptAnalyzer docs/Rules
    directory listing, the cmdlet reference page's parameter table, or a
    module's published manifest — never recalled.
V12 (STYLE) When you read a repo's practice, record whether it is *documented as
    a standard* or merely *observable in the code*. Observable != prescribed.
V13 (ENTRA) Permission names, scope names, Graph endpoint paths, API versions
    and cmdlet names must come from a live Graph permission reference, Graph API
    reference, or the module's own cmdlet TOC. Never inferred from a cmdlet
    name. Note explicitly that `Mg` (SDK) and `Entra` (Entra module) surfaces
    differ.
V14 (ENTRA) Every permission row states delegated-vs-application, least-privileged
    vs least-privileged-AND-privileged names where two exist, and whether admin
    consent is required — each its own field, per the live reference.

## corpus.json row schema

{"url":"","final_url":"","title":"","publisher":"","tier":"1..4","topic":"",
 "last_updated":"","fetched_utc":"","http_status":200,"status":"ok|archived-only|dead",
 "quotes":[{"text":"","context":""}],"relevance":"high|med|low","notes":"","conflict":false}

ENTRA adds `"api_version"` where relevant. Keep one object per distinct URL;
a later fetch of the same URL replaces the earlier object (dedupe).

## Logging a fetch (every fetched URL, every leg)

1. Save the page text returned by your extraction tool to a scratch file.
2. Run:

   python3 research/_tools/cache_page.py --stream <ad|style|entra> \
       --url <requested url> --final-url <final url> --status <200|...> \
       --title "<page title>" --file <scratch text file> [--note "<what it is>"]

   It writes `research/_cache/pages/<sha1>.txt` and appends one JSON line to
   `research/_cache/fetch-log.jsonl`.
3. For a dead link, log the original with `--status 404` (or the observed code)
   and the archive.org snapshot as its own row with `--status 200`.

The cache is verifier evidence and must NOT be cited as if you fetched it: V1
requires YOUR OWN tool call to have fetched each URL in your corpus.

## Leg protocol (parent loop)

- One leg per invocation; leg budget <= 60 tool calls or <= 15 fresh fetches,
  whichever comes first.
- After every leg: write `research/STATE/<stream>.md` with:
  status line, `LEG: <id> (DONE|PARTIAL)`, what was fetched (counts), which
  deliverables exist and their row counts, open items, and the exact next leg.
- Return a short summary (<= 200 words) + the structured leg report:
  stream, leg, status (`leg_done|partial|blocked`), artifacts, url_count_tier12,
  corpus_rows, blockers, next_leg.
- If your web toolset is missing or unusable, return immediately with
  status `blocked` and note `no web access`; contribute nothing else.
- Never write code for the implementation, never edit the repo outside your
  stream dir, `research/STATE/<stream>.md`, and `research/_cache/`.
- Never ask a question: record ambiguity in STATE and choose the conservative
  reading.
