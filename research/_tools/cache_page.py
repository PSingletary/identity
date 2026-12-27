#!/usr/bin/env python3
"""Append one fetch record to research/_cache/fetch-log.jsonl and store page text.

Usage:
  python3 cache_page.py --stream ad --url URL [--final-url URL] --status 200 \
      --title "Page title" --file /path/to/page.txt [--fetched-utc ISO] [--note text]

Idempotent on URL: page text is stored at _cache/pages/<sha1(normalized url)>.txt
(rewritten only if content changes). The log line is always appended (single
O_APPEND write, safe for concurrent children).
"""
import argparse
import datetime as _dt
import hashlib
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CACHE = os.path.join(ROOT, "_cache")
PAGES = os.path.join(CACHE, "pages")
LOG = os.path.join(CACHE, "fetch-log.jsonl")


def norm_url(url: str) -> str:
    u = url.strip()
    u = u.split("#", 1)[0]
    m = re.match(r"^([A-Za-z][A-Za-z0-9+.-]*)://([^/]+)(.*)$", u)
    if m:
        u = f"{m.group(1).lower()}://{m.group(2).lower()}{m.group(3)}"
    return u


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--stream", required=True, choices=["ad", "style", "entra"])
    ap.add_argument("--url", required=True)
    ap.add_argument("--final-url", default="")
    ap.add_argument("--status", type=int, required=True)
    ap.add_argument("--title", default="")
    ap.add_argument("--file", default="")
    ap.add_argument("--fetched-utc", default="")
    ap.add_argument("--note", default="")
    a = ap.parse_args()

    os.makedirs(PAGES, exist_ok=True)
    nurl = norm_url(a.url)
    key = hashlib.sha1(nurl.encode("utf-8")).hexdigest()

    text = ""
    if a.file:
        with open(a.file, "r", encoding="utf-8", errors="replace") as fh:
            text = fh.read()
    page_path = os.path.join(PAGES, key + ".txt")
    if text:
        if not (os.path.exists(page_path) and open(page_path, encoding="utf-8", errors="replace").read() == text):
            tmp = page_path + ".tmp"
            with open(tmp, "w", encoding="utf-8") as fh:
                fh.write(text)
            os.replace(tmp, page_path)

    rec = {
        "url": a.url,
        "norm_url": nurl,
        "final_url": a.final_url or a.url,
        "http_status": a.status,
        "title": a.title,
        "fetched_utc": a.fetched_utc or _dt.datetime.now(_dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "text_file": os.path.relpath(page_path, ROOT) if text else "",
        "bytes": len(text.encode("utf-8")),
        "sha256": hashlib.sha256(text.encode("utf-8")).hexdigest() if text else "",
        "stream": a.stream,
        "fetcher": os.environ.get("BH_WORKER_NAME", ""),
        "note": a.note,
    }
    line = (json.dumps(rec, ensure_ascii=False) + "\n").encode("utf-8")
    fd = os.open(LOG, os.O_WRONLY | os.O_CREAT | os.O_APPEND, 0o644)
    try:
        os.write(fd, line)
    finally:
        os.close(fd)
    print(json.dumps({"stored": rec["text_file"], "sha1": key, "log": os.path.relpath(LOG, ROOT)}))
    return 0


if __name__ == "__main__":
    sys.exit(main())
