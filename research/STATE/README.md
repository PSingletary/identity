# STATE format (written by each stream's child after every leg)

One file per stream: `research/STATE/{ad,style,entra}.md`. Overwrite it each leg
(it is a checkpoint, not a log). Exact shape:

```
# STATE — <stream>
LEG: <leg-id> (IN_PROGRESS|DONE|PARTIAL)
UPDATED: <UTC ISO-8601>
FETCHES: total=<n> fresh_this_leg=<n>
CORPUS: rows=<n> tier12=<n> quotes=<n>
DELIVERABLES: <file>=<row count or "present"> ...
OPEN: <bullet list of unfinished items for the current leg>
NEXT: <the exact next leg instruction, one line>
```

The parent reads this file to resume a dead session: a fresh child is seeded
with this file plus the `verify.py --stream <s>` output.
