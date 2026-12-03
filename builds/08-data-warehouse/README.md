# Build 8: Serverless Data Warehouse (Redshift Serverless)

A Redshift Serverless warehouse on top of the lake: query S3 in place with Spectrum, load a star schema,
tune it with distribution keys and statistics, precompute a materialized view, and share results back
to the lake with UNLOAD. Built from the CLI and Query editor v2, then torn down.

```mermaid
flowchart LR
  L[(S3 curated/trips_enriched<br/>Parquet)] --> G[Glue Data Catalog]
  G --> SP[Spectrum schema lake]
  SP -->|INSERT ... SELECT| F[fact_trips<br/>DISTKEY pu_location_id<br/>SORTKEY pickup_ts]
  SP --> D[dim_zone<br/>DISTSTYLE ALL]
  F --> MV[mv_borough_month<br/>AUTO REFRESH]
  D --> MV
  MV -->|UNLOAD Parquet| U[(S3 curated/rs_unload/)]
  U -->|COPY| C[borough_month_copy]
```

## What I built

| Item | Setting |
|---|---|
| Warehouse | Namespace `dea-ns` (admin password managed in Secrets Manager), workgroup `dea-rs-wg` at **4 RPU** base capacity, created with the CLI |
| IAM | `dea-redshift-role` ([trust](redshift-trust.json)): `AmazonRedshiftAllCommandsFullAccess` + inline [lake and catalog access](redshift-lake-policy.json), set as the namespace default role |
| Spectrum | `CREATE EXTERNAL SCHEMA lake FROM DATA CATALOG DATABASE 'dea_db' IAM_ROLE default` |
| Tables | `fact_trips` (DISTKEY pu_location_id, SORTKEY pickup_ts), `dim_zone` (DISTSTYLE ALL) |
| SQL | [`warehouse.sql`](warehouse.sql) |

## Results

- **Spectrum:** all four months queried straight from S3 (193,626 · 193,018 · 191,998 · 194,520).
- **Star schema:** 773,162 trips, 247 zones with pickups.
- **Distribution:** the join plan shows `DS_DIST_ALL_NONE`: no data moved, because the dimension is on every node.
- **Statistics:** `ANALYZE` cut the estimated plan cost from 217,281 to 13,716 (16x) and fixed the row estimates (8 boroughs instead of 200).
- **Materialized view:** 32 rows (8 boroughs × 4 months) replace a 773k-row scan for dashboards.
- **UNLOAD → COPY:** the view went to S3 as Parquet and back into a new table (32 rows).
- **Break it:** COPYing the 5-column files into the 13-column fact table failed with
  "Unmatched number of columns between table and file". Columnar COPY maps by position, and the whole load fails.

![Borough results](screenshots/b8-01-borough-results.png)
![Join plan with DS_DIST_ALL_NONE](screenshots/b8-02-explain-plan.png)

## Design decisions

| Decision | Why |
|---|---|
| 4 RPU base capacity | Smallest setting; this data is under 1 GB |
| Spectrum for the lake, local tables for hot data | Query cold data in place; load what is joined and aggregated often |
| DISTSTYLE ALL for the dimension | Small table copied to every node, so joins don't redistribute |
| DISTKEY on the join key, SORTKEY on time | Co-located joins; time filters skip blocks |
| Materialized view with AUTO REFRESH | Precomputed aggregates stay current; not allowed over external schemas, so built on local tables |
| UNLOAD to Parquet | Results shared back to the lake for Athena and Glue |

## What broke and how I fixed it

- **Session expired:** CLI calls failed overnight; `aws login` again.
- **Query editor session limit:** "limit of 3 sessions reached" with isolated sessions; closed finished tabs.
- **New console option:** skipped "Serverless with express configuration" in favor of a workgroup I could size and delete.

## Cost

Well under $1: queries ran for seconds at 4 RPU, billed per second, with no charge while idle. Workgroup and namespace deleted, no final snapshot.
