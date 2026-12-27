#!/usr/bin/env python3
"""Parent gate for the three SOURCE research streams.

Usage:
  python3 research/_tools/verify.py --stream ad|style|entra|all [--json] [--quiet]

Exit 0 only when every hard check passes. Prints PASS/FAIL per check.
"""
import argparse
import json
import os
import re
import shutil
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))  # research/
STREAM_DIR = {"ad": "01-source-ad", "style": "02-source-style", "entra": "03-source-entra"}

DELIVERABLES = {
    "ad": [
        "sources.md", "corpus.json", "ad-attributes.md", "rsat-parity.md",
        "adsi-archaeology.md", "discrepancies.md", "unverified_claims.md",
        "dead_links.md", "findings.md",
    ],
    "style": [
        "sources.md", "corpus.json", "style-rules.md", "help-standards.md",
        "analyzer-rules.md", "PSScriptAnalyzerSettings.proposed.psd1",
        "pester/README-notes.md", "publishing-checklist.md", "manifest-keys.md",
        "gap-analysis.md", "unverified_claims.md", "dead_links.md", "findings.md",
    ],
    "entra": [
        "sources.md", "corpus.json", "module-landscape.md", "auth-flows.md",
        "permissions-matrix.md", "scopes-audit.md", "graph-semantics.md",
        "portal-parity.md", "hybrid-join.md", "discrepancies.md",
        "unverified_claims.md", "dead_links.md", "findings.md",
    ],
}

TIER12_FLOOR = {"ad": 40, "style": 25, "entra": 25}
FINDINGS_FLOOR = {"ad": 15, "style": 15, "entra": 10}

CORPUS_FIELDS = [
    "url", "final_url", "title", "publisher", "tier", "topic", "last_updated",
    "fetched_utc", "http_status", "status", "quotes", "relevance", "notes", "conflict",
]

REQUIRED_STREAM_FIELDS = {"entra": ["api_version"]}


def norm_text(s: str) -> str:
    s = s.replace("\u2019", "'").replace("\u2018", "'")
    s = s.replace("\u201c", '"').replace("\u201d", '"')
    s = s.replace("\u2014", "-").replace("\u2013", "-").replace("\u00a0", " ")
    s = re.sub(r"[*_`#>~]+", "", s)
    s = re.sub(r"\s+", " ", s)
    return s.strip().lower()


def norm_url(u: str) -> str:
    u = (u or "").strip().split("#", 1)[0]
    m = re.match(r"^([A-Za-z][A-Za-z0-9+.-]*)://([^/]+)(.*)$", u)
    if m:
        u = f"{m.group(1).lower()}://{m.group(2).lower()}{m.group(3)}"
    return u


def load_log():
    p = os.path.join(ROOT, "_cache", "fetch-log.jsonl")
    recs = []
    if os.path.exists(p):
        for line in open(p, encoding="utf-8", errors="replace"):
            line = line.strip()
            if not line:
                continue
            try:
                recs.append(json.loads(line))
            except Exception:
                pass
    return recs


class Gate:
    def __init__(self, stream):
        self.stream = stream
        self.dir = os.path.join(ROOT, STREAM_DIR[stream])
        self.fails = []
        self.warns = []
        self.info = {}

    def fail(self, msg):
        self.fails.append(msg)

    def warn(self, msg):
        self.warns.append(msg)

    def run(self):
        s = self.stream
        # 1. deliverables exist and non-empty
        for rel in DELIVERABLES[s]:
            p = os.path.join(self.dir, rel)
            if not os.path.exists(p):
                self.fail(f"missing deliverable {rel}")
            elif os.path.getsize(p) == 0:
                self.fail(f"empty deliverable {rel}")

        # 2. corpus.json valid JSON list with schema fields
        cpath = os.path.join(self.dir, "corpus.json")
        rows = []
        if not os.path.exists(cpath):
            self.fail("missing corpus.json")
        else:
            try:
                rows = json.load(open(cpath, encoding="utf-8"))
                if isinstance(rows, dict) and "rows" in rows:
                    rows = rows["rows"]
                if not isinstance(rows, list):
                    self.fail("corpus.json is not a list")
                    rows = []
            except Exception as e:
                self.fail(f"corpus.json unparseable: {e}")
                rows = []

        log = load_log()
        by_url = {}
        for r in log:
            for k in ("url", "final_url", "norm_url"):
                if r.get(k):
                    by_url.setdefault(norm_url(r[k]), []).append(r)

        seen_urls = {}
        tier12 = set()
        n_quotes = 0
        for i, row in enumerate(rows):
            if not isinstance(row, dict):
                self.fail(f"corpus row {i} is not an object")
                continue
            tag = str(row.get("url", ""))[:70] or f"row {i}"
            for f in CORPUS_FIELDS + REQUIRED_STREAM_FIELDS.get(s, []):
                if f not in row:
                    self.fail(f"{tag}: missing field '{f}'")
            url = row.get("url", "")
            nurl = norm_url(url)
            if nurl:
                seen_urls[nurl] = seen_urls.get(nurl, 0) + 1
            status = row.get("status", "")
            if status not in ("ok", "archived-only", "dead"):
                self.fail(f"{tag}: bad status '{status}'")
            if status == "ok" and row.get("http_status") != 200:
                self.fail(f"{tag}: status ok but http_status={row.get('http_status')}")
            fu = str(row.get("fetched_utc", ""))
            if not fu or not re.match(r"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(:\d{2})?(Z|[+-]\d{2}:\d{2})", fu):
                self.fail(f"{tag}: fetched_utc missing or not ISO-8601 ('{fu}')")
            if row.get("tier") not in (1, 2, 3, 4, "1", "2", "3", "4"):
                self.fail(f"{tag}: tier invalid ({row.get('tier')!r})")

            # fetch-log membership
            hits = by_url.get(nurl, []) if nurl else []
            ok_hit = any(h.get("http_status") == 200 for h in hits)
            if status == "archived-only":
                ok_hit = ok_hit or any("web.archive.org" in norm_url(str(h.get("final_url", "")) or str(h.get("url", ""))) for h in hits)
            if not hits:
                self.fail(f"{tag}: URL not in _cache/fetch-log.jsonl (V1: your own fetch must be logged)")
            elif not ok_hit:
                self.fail(f"{tag}: fetch-log has no 200/archived entry for this URL")

            if status in ("ok", "archived-only") and str(row.get("tier")) in ("1", "2"):
                tier12.add(nurl)

            # quotes
            quotes = row.get("quotes") or []
            if not isinstance(quotes, list):
                self.fail(f"{tag}: quotes is not a list")
                quotes = []
            if status == "ok" and not quotes:
                self.fail(f"{tag}: no quotes[] on an ok row (V3)")
            page_text = ""
            hfile = ""
            for h in hits:
                if h.get("text_file"):
                    cand = os.path.join(ROOT, h["text_file"])
                    if os.path.exists(cand):
                        hfile = cand
                        break
            if hfile:
                page_text = norm_text(open(hfile, encoding="utf-8", errors="replace").read())
            for q in quotes:
                qt = q.get("text", "") if isinstance(q, dict) else str(q)
                n_quotes += 1
                if not qt.strip():
                    self.fail(f"{tag}: empty quote text")
                    continue
                if len(qt.split()) > 60:
                    self.fail(f"{tag}: quote exceeds 60 words ({len(qt.split())})")
                if not page_text:
                    self.fail(f"{tag}: no cached page text to verify quote against")
                elif norm_text(qt) not in page_text:
                    self.fail(f"{tag}: quote not found verbatim in cached page text: {qt[:60]!r}")

        dupes = [u for u, n in seen_urls.items() if n > 1]
        if dupes:
            self.warn(f"{len(dupes)} duplicate URL row(s) in corpus.json (dedupe at MERGE)")
        if len(tier12) < TIER12_FLOOR[s]:
            self.fail(f"tier1/2 distinct URL count {len(tier12)} < floor {TIER12_FLOOR[s]}")
        self.info["corpus_rows"] = len(rows)
        self.info["tier12_urls"] = len(tier12)
        self.info["quotes_checked"] = n_quotes

        # 3. unverified_claims.md / dead_links.md exist and non-empty content beyond a heading
        for rel in ("unverified_claims.md", "dead_links.md"):
            p = os.path.join(self.dir, rel)
            if os.path.exists(p):
                body = [l.strip() for l in open(p, encoding="utf-8", errors="replace") if l.strip() and not l.strip().startswith("#")]
                if not body:
                    self.fail(f"{rel} has no content rows (write 'none' if empty)")

        # 4. findings.md numbered items
        fp = os.path.join(self.dir, "findings.md")
        if os.path.exists(fp):
            txt = open(fp, encoding="utf-8", errors="replace").read()
            items = re.findall(r"(?m)^\s*(?:\d+[.)]|##+\s*\d+[.)]?)\s+\S", txt)
            self.info["findings_items"] = len(items)
            if len(items) < FINDINGS_FLOOR[s]:
                self.fail(f"findings.md has {len(items)} numbered items (< {FINDINGS_FLOOR[s]})")

        # 5. sources.md matches render
        if os.path.exists(cpath) and shutil.which("python3"):
            r = subprocess.run(
                [sys.executable, os.path.join(ROOT, "_tools", "render_sources.py"),
                 "--stream", s, "--check"],
                capture_output=True, text=True,
            )
            if r.returncode != 0:
                self.fail(r.stdout.strip() or r.stderr.strip() or "sources.md out of sync")

        # 6. STYLE psd1 parses under pwsh
        if s == "style":
            psd = os.path.join(self.dir, "PSScriptAnalyzerSettings.proposed.psd1")
            if os.path.exists(psd) and shutil.which("pwsh"):
                r = subprocess.run(
                    ["pwsh", "-NoProfile", "-Command",
                     f"Import-PowerShellDataFile -LiteralPath '{psd}' | Out-Null; 'psd1-ok'"],
                    capture_output=True, text=True,
                )
                if r.returncode != 0:
                    self.fail(f"PSScriptAnalyzerSettings.proposed.psd1 does not parse: {(r.stderr or r.stdout).strip()[:300]}")

        return self


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--stream", required=True, choices=list(STREAM_DIR) + ["all"])
    ap.add_argument("--json", action="store_true")
    a = ap.parse_args()
    streams = list(STREAM_DIR) if a.stream == "all" else [a.stream]
    out = {}
    bad = False
    for s in streams:
        g = Gate(s).run()
        out[s] = {"pass": not g.fails, "fails": g.fails, "warns": g.warns, "info": g.info}
        if g.fails:
            bad = True
    if a.json:
        print(json.dumps(out, indent=2))
    else:
        for s, r in out.items():
            print(f"== {s}: {'PASS' if r['pass'] else 'FAIL'} "
                  f"rows={r['info'].get('corpus_rows', 0)} tier12={r['info'].get('tier12_urls', 0)} "
                  f"quotes={r['info'].get('quotes_checked', 0)} findings={r['info'].get('findings_items', 0)}")
            for w in r["warns"]:
                print(f"   WARN {w}")
            for f in r["fails"]:
                print(f"   FAIL {f}")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
