#!/usr/bin/env python3
"""Render sources.md from corpus.json (dedupe by URL, keep most recent fetch).

Usage:
  python3 render_sources.py --stream ad|style|entra [--check]

--check: exit 1 instead of writing when sources.md differs from the render.
"""
import argparse
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
STREAM_DIR = {
    "ad": "01-source-ad",
    "style": "02-source-style",
    "entra": "03-source-entra",
}
HEADER = [
    "# Sources",
    "",
    "Generated from `corpus.json` by `research/_tools/render_sources.py`. "
    "Do not hand-edit.",
    "",
    "| Topic | Title | Publisher | Tier | LastUpdated | Fetched(UTC) | Status | URL |",
    "|---|---|---|---|---|---|---|---|",
]


def cell(v) -> str:
    s = "" if v is None else str(v)
    s = s.replace("|", "\\|").replace("\n", " ").strip()
    return s


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--stream", required=True, choices=sorted(STREAM_DIR))
    ap.add_argument("--check", action="store_true")
    a = ap.parse_args()
    d = os.path.join(ROOT, STREAM_DIR[a.stream])
    cpath = os.path.join(d, "corpus.json")
    if not os.path.exists(cpath):
        print(f"FAIL: missing {cpath}")
        return 1
    rows = json.load(open(cpath, encoding="utf-8"))
    if isinstance(rows, dict) and "rows" in rows:
        rows = rows["rows"]
    best = {}
    for r in rows:
        u = r.get("url", "")
        if not u:
            continue
        prev = best.get(u)
        if prev is None or str(r.get("fetched_utc", "")) > str(prev.get("fetched_utc", "")):
            best[u] = r
    ordered = sorted(
        best.values(),
        key=lambda r: (
            str(r.get("tier", "9")),
            str(r.get("topic", "")).lower(),
            str(r.get("title", "")).lower(),
        ),
    )
    lines = list(HEADER)
    for r in ordered:
        lines.append(
            "| "
            + " | ".join(
                cell(r.get(k))
                for k in (
                    "topic", "title", "publisher", "tier", "last_updated",
                    "fetched_utc", "status", "url",
                )
            )
            + " |"
        )
    lines.append("")
    lines.append(f"Total distinct URLs: {len(ordered)}")
    out = "\n".join(lines) + "\n"
    opath = os.path.join(d, "sources.md")
    if a.check:
        cur = open(opath, encoding="utf-8").read() if os.path.exists(opath) else ""
        if cur != out:
            print(f"FAIL: {opath} differs from render (run render_sources.py --stream {a.stream})")
            return 1
        print(f"ok: {opath} matches render ({len(ordered)} rows)")
        return 0
    with open(opath, "w", encoding="utf-8") as fh:
        fh.write(out)
    print(f"wrote {opath} ({len(ordered)} rows)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
