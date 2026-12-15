# Build 15: End-to-End Run and Fixes

The whole pipeline run hands-free on new data, every control re-checked, and the two gaps the run exposed fixed properly:
the curated table was never actually partitioned, and the success email counted the wrong month.

```mermaid
flowchart LR
  U[Upload May / June CSV] --> R[(S3 raw/)] -->|S3 event| L[Lambda validate] --> C[(S3 clean/)]
  C -->|EventBridge dea-new-clean-file| P[GetFileMonth<br/>parse key → year, month]
  P --> G[Glue dea-enrich-trips<br/>DQ gate, partitionKeys year/month]
  G --> E[(curated/trips_enriched/<br/>year=2024/month=N/)]
  G --> CNT[CountFileMonth<br/>Athena]
  CNT --> SNS[Email: rows loaded for 2024-MM]
```

## What I ran

| Step | Result |
|---|---|
| Pre-flight | Lab role in 124118675794 · rule DISABLED · job present |
| May upload → pipeline | Execution started 7 s after upload; SUCCEEDED in under 7 minutes |
| Rows by month | 193,626 · 193,018 · 191,998 · 194,520 · **194,415 (May)** · plus 1 trip in June |
| Encryption | New curated files: `aws:kms`, Bucket Key on, customer managed key `4aff2578…` |
| Governance | Analyst through Lake Formation still sees 4 of 8 riders |
| Alarms | `dea-kms-access-denied`, `dea-pipeline-failed`, `dea-validate-errors` all OK |
| June upload (after fixes) | Email: **"Rows loaded for 2024-06: 193594"** |

## What the run exposed and how I fixed it

**1. The curated table was not partitioned.** The Glue job wrote every run flat into `curated/trips_enriched/` (`partitionKeys=[]`),
with `year`/`month` as ordinary columns. Build 14's "pruning" was really Parquet min/max statistics.

Fix (one line in [`dea-enrich-trips.py`](dea-enrich-trips.py), original kept as [`dea-enrich-trips-original.py`](dea-enrich-trips-original.py)):
`partitionKeys=["year", "month"]`, then a full backfill:

1. Moved the 12 flat files to `archive/trips_enriched_flat/` (nothing deleted).
2. Saved and deleted the old table definition ([`trips_enriched-table-before.json`](trips_enriched-table-before.json)): Glue requires the script's partition keys to match the table's, in the same order.
3. Reset the job bookmark and reran the job (133 s). The job recreated the table with partition keys `year, month` and registered 6 partitions itself (`enableUpdateCatalog`), no crawler.
4. Verified identical row counts per month before and after.

| Query (fresh run, reuse off) | Scanned |
|---|---|
| All months, 1 column | 1.54 MB |
| April only, 1 column | 337 KB: only `month=4/` is listed and opened |

Same bytes as the statistics-based result on this small, time-ordered sample; the difference is that partitions skip whole prefixes regardless of how rows are ordered inside files.

**2. The email counted the "newest month".** One May-file trip picked up at 00:15 on June 1 (late-arriving data) created a June partition,
so `max(month)` pointed at June and the email said **"Rows in newest month: 1"**.

Fix ([`sfn-definition.json`](sfn-definition.json), original kept as [`sfn-definition-original.json`](sfn-definition-original.json)):
- New first state **GetFileMonth** (Pass) parses the EventBridge event's `detail.object.key` with `States.StringSplit` / `States.ArrayGetItem` into `year` and `month`.
- **CountFileMonth** builds the query with `States.Format`: `... WHERE year = 2024 AND month = 05`.
- Tested the new state with the TestState API against the real May event ([`test-get-file-month.json`](test-get-file-month.json), [`test-input.json`](test-input.json)) before deploying.
- Proved live with June data: "Rows loaded for 2024-06: 193594".

![First email](screenshots/b15-01-first-email.png)
![Rows by month](screenshots/b15-02-month-counts.png)
![Alarms OK](screenshots/b15-03-alarms.png)
![Partitioned query](screenshots/b15-04-partition-pruning.png)
![Fixed email](screenshots/b15-05-fixed-email.png)

## Design decisions

| Decision | Why |
|---|---|
| Partition by event time (pickup) | Each trip lands in the month it happened, even when delivered late |
| Backfill by archiving + bookmark reset | Rewrites history safely; the old files stay recoverable |
| Let the job manage the catalog | Partitions appear the moment data lands, no crawler to schedule |
| Count the uploaded file's month | The check verifies what this run loaded, not whatever month is "newest" |
| Test with TestState first | Validates a state change against real input without running the pipeline |

## What broke and how I fixed it

- **Guide assumed partition folders:** `head-object` on `year=2024/month=5/` returned 404; listing the prefix showed flat files (fixed above).
- **Stale reused results:** with Athena result reuse on, the post-fix count came back "using reused query results" from before the rebuild; turned reuse off and reran.
- **New terminal, no profile:** commands silently used the wrong credentials until `export AWS_PROFILE=dea`.
- **Manual runs now need input:** `GetFileMonth` expects an S3 event; a manual `start-execution` must pass a `detail.object.key`.

## Commands

[`run.sh`](run.sh) · [`queries.sql`](queries.sql) · after the exam: [`TEARDOWN.md`](TEARDOWN.md)

## Cost

About $0.30: three Glue runs (about 2 minutes each), Step Functions transitions, and Athena scans under the 10 MB minimum.
