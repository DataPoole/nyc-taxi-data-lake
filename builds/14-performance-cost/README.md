# Build 14: Performance and Cost Tuning (Athena + Iceberg + Budgets)

Measured what actually makes Athena cheaper on this lake, fixed the small-file problem from streaming,
maintained the Iceberg table, and put a budget and cost view in place.

```mermaid
flowchart LR
  E[(trips_enriched<br/>Parquet)] -->|fewer columns<br/>min/max stats| ATH[Athena]
  ST[(stream_trips<br/>16 small files)] -->|CTAS Parquet/Snappy| SC[(stream_trips_compact<br/>1 file)]
  IC[(zones_current Iceberg)] -->|OPTIMIZE BIN_PACK| IC2[(1 data file)]
  IC2 -->|VACUUM| IC3[(1 snapshot)]
  ATH -->|result reuse| R[0 bytes rescanned]
  B[Budget dea-monthly $20] --> EM[Email alerts]
  CE[Cost Explorer by service]
```

## What I built

| Item | Setting |
|---|---|
| Measurements | Three Athena queries on `trips_enriched` in `dea-wg` ([queries.sql](queries.sql)) |
| Compaction | CTAS `stream_trips_compact`: Parquet, Snappy, `curated/stream_compact/` |
| Iceberg | `OPTIMIZE ... REWRITE DATA USING BIN_PACK` then `VACUUM` on `zones_current` |
| Result reuse | Athena "Reuse query results" (up to 60 minutes) |
| Budget | `dea-monthly`: $20 monthly cost template with email alerts |
| Cost view | Cost Explorer, month to date, grouped by service |
| Commands | [cost.sh](cost.sh) |

## Results

| Test | Before | After |
|---|---|---|
| 1 column, all rows (Q1) | 1.21 MB | baseline |
| 1 column, April filter (Q2) | 1.21 MB | **337 KB** (Parquet min/max stats; table isn't partitioned) |
| 6 columns, all rows (Q3) | 1.21 MB | **5.15 MB** (about 4x more bytes for more columns) |
| `stream_trips` files | 16 files, 9,000 rows | **1 file**, 9,000 rows |
| `zones_current` Iceberg | 2 snapshots, 2 files listed (530 records) | **1 snapshot, 1 file, 265 rows** |
| Repeat query | about 600 ms, bytes scanned | **151 ms, 0 bytes** (reused results) |
| Cost Explorer | | $0.00 month to date across 13 services |

![Pruning](screenshots/b14-01-pruning.png)
![Compaction](screenshots/b14-02-compaction.png)
![Iceberg maintenance](screenshots/b14-03-iceberg-maintenance.png)
![Cost Explorer](screenshots/b14-04-cost-explorer.png)

## Design decisions

| Decision | Why |
|---|---|
| Select only needed columns | Parquet is columnar; bytes scanned (and cost) grow with each column read |
| Compact streaming output with CTAS | Fewer, larger files mean fewer S3 requests and less per-file overhead |
| OPTIMIZE then VACUUM for Iceberg | OPTIMIZE rewrites small files; VACUUM expires old snapshots and deletes unreferenced files |
| Result reuse for repeated dashboards | Identical queries inside the window cost nothing |
| Budget with forecast alert | Warns before the month ends, not after |

## What broke and how I fixed it

- **Expected partition pruning, got statistics:** `trips_enriched` has `year`/`month` as ordinary columns (`DESCRIBE` shows no partition section). The 72% saving came from Parquet row-group statistics. A partitioned table would skip whole S3 prefixes instead. **Fixed in [Build 15](../15-end-to-end/):** the Glue job now writes `year=/month=` partitions.
- **`$files` showed 530 records for a 265-row table:** a stale file was still listed; OPTIMIZE and VACUUM left exactly 1 file of 265 rows.
- **`count(*)` scanned nothing:** Athena answers it from Parquet metadata, so reuse was tested with a query that reads data.
- **Cost allocation tag activation denied:** the account is a linked (member) account; only the management account can activate tags, so I activated `project` there as root of the management account.

## Cost

Well under $0.01 in Athena scans (10 MB minimum billed per query). Budgets without actions and the Cost Explorer console are free.
