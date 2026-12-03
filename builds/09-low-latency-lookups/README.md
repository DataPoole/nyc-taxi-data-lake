# Build 9: Low-Latency Trip Lookups (DynamoDB)

A DynamoDB table that serves "how busy was this zone on this day?" in milliseconds, designed from its
access patterns. Daily per-zone totals for April 2024 are loaded with boto3, queried by key and by a
global secondary index, protected with conditional writes, and exported back to the lake for analytics.

```mermaid
flowchart LR
  CSV[(April trips CSV)] --> P[load_zone_daily.py<br/>pandas rollup + batch_writer]
  P --> T[(dea-zone-daily<br/>PK zone_id · SK trip_date)]
  T --> GSI[GSI borough-date-index<br/>PK borough · SK trip_date]
  T -->|PITR export| S3[(S3 raw/dynamodb/<br/>DynamoDB JSON)]
```

## What I built

| Item | Setting |
|---|---|
| Table | `dea-zone-daily`, on-demand; partition key `zone_id` (N), sort key `trip_date` (S, YYYY-MM-DD) |
| Index | GSI `borough-date-index` (borough + trip_date), projection ALL |
| Load | [`load_zone_daily.py`](load_zone_daily.py): filters bad trips, rolls up per zone per day, writes with `batch_writer` (Decimal numbers, TTL attribute) |
| Protection | TTL on `expires_at`, point-in-time recovery |
| Export | Full export from PITR to `s3://dea-lake-…/raw/dynamodb/` (DynamoDB JSON) |

## Results

| Access pattern | Operation | Read cost |
|---|---|---|
| JFK on April 15 | `get-item` (full key) | 1 item: 345 trips, $64.55 avg fare |
| JFK, April 1–7 | `query` with `BETWEEN` on the sort key | 7 items, **0.5** RCU |
| All Manhattan zones on April 15 | `query` on the GSI | 61 items, **1.0** RCU |
| Same question by Scan + filter | `scan` | read 4,187 items, **50.5** RCU (50x) |

- **Conditional write:** inserting an existing key with `attribute_not_exists(zone_id)` was rejected
  (`ConditionalCheckFailedException`), so the item was not overwritten.
- **Atomic counter:** `ADD trips :one` went 345 → 346 without a read.
- **Export:** 4,187 items in the manifest, matching the load; no table capacity used.

![Query zone 132 in the console](screenshots/b9-01-explore-zone-132.png)
![Export completed](screenshots/b9-02-export-completed.png)

## Design decisions

| Decision | Why |
|---|---|
| Partition key zone, sort key date | Main pattern is one zone over a date range: one partition, sorted |
| GSI on borough + date | Second pattern without scans; borough is a poor base-table key (few values, hot partitions) but fine for an index |
| On-demand capacity | Spiky, unknown traffic for a lab; no capacity planning |
| Conditional writes and atomic counters | Retries and concurrent writers can't overwrite or lose updates |
| Export from PITR for analytics | Athena/Glue work on S3 copies; the table's read capacity is untouched |

## Cost

Pennies: about 4,200 on-demand writes, a few reads, a short PITR window and a 47 KB export. Table deleted after the build.
