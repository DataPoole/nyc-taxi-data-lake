# NYC Taxi Data Lake on AWS

A serverless data pipeline on AWS that ingests, validates, catalogs and serves NYC taxi trip data.
Built hands-on, one layer at a time, while preparing for the AWS Certified Data Engineer – Associate (DEA-C01) exam.

**Status:** complete · 16 of 16 builds · Region `us-east-1`

## Architecture

```mermaid
flowchart LR
  U[CSV upload] --> R[(S3 raw/)]
  R -->|S3 event| L[Lambda: validate]
  L -->|valid| C[(S3 clean/)]
  L -->|invalid| Q[(S3 quarantine/)]
  L -.->|failed after retries| D[SQS failure queue]
  L -.->|errors| A[CloudWatch alarm] --> S[SNS email]
  C --> K[Glue crawler] --> G[Glue Data Catalog]
  G --> AT[Athena workgroups]
  AT -->|CTAS| P[(S3 curated/ Parquet)]
  PR[Trip event producer] --> KS[Kinesis Data Streams]
  KS --> LB[Lambda: real-time alerts]
  KS --> FH[Firehose: JSON to Parquet] --> RS[(S3 raw/stream/)]
  RS --> AT
  DB[(RDS MySQL)] -->|DMS full load + CDC| DM[(S3 raw/dms/)]
  DM --> AT
  C -.->|S3 event| EB[EventBridge rule] --> SF[Step Functions<br/>retry + catch + SNS]
  SF --> GJ
  C --> GJ[Glue ETL job<br/>join + DQ gate] --> E[(S3 curated/trips_enriched<br/>Parquet, partitioned)]
  E --> AT
  DM --> MG[Athena MERGE INTO] --> IC[(Iceberg zones_current)]
  E --> RW[Redshift Serverless<br/>Spectrum + star schema]
  RW -->|UNLOAD Parquet| U[(S3 curated/rs_unload/)]
  APP[Lookup API / app] <-->|ms reads| DDB[(DynamoDB dea-zone-daily<br/>zone + date, GSI borough)]
  DDB -->|export from PITR| X[(S3 raw/dynamodb/)]
```

## Builds

| # | Build | Services | Result |
|---|---|---|---|
| 1 | [Data Lake Zones and Tiering](builds/01-data-lake-zones/) | S3 | Zoned, partitioned, versioned lake with lifecycle tiering |
| 2 | [Event-Driven File Validation](builds/02-event-driven-validation/) | S3, Lambda, SQS, CloudWatch, SNS | Files validated on arrival; failures captured and alerted |
| 3 | [Schema Catalog and SQL Analytics](builds/03-schema-catalog-sql/) | Glue, Athena | Cataloged lake; Parquet cut data scanned up to 100x; partition projection |
| 4 | [Real-Time Trip Streaming](builds/04-real-time-streaming/) | Kinesis, Firehose, Lambda | Events queryable as Parquet within a minute; bad records isolated |
| 5 | [Database Change Capture](builds/05-database-cdc/) | RDS MySQL, DMS, VPC endpoint | Inserts, updates and deletes replicated to S3; survived a paused task |
| 6 | [ETL with Data Quality Gates](builds/06-etl-data-quality/) | Glue ETL, Glue Data Quality, Athena, Iceberg | 578,642 trips cleaned and enriched behind a DQ gate; CDC merged into a current-state Iceberg table |
| 7 | [Pipeline Orchestration](builds/07-pipeline-orchestration/) | Step Functions, EventBridge, Glue, Athena, SNS | One upload runs validate → ETL → row-count check → email, hands-free; failures retried, caught and alerted |
| 8 | [Serverless Data Warehouse](builds/08-data-warehouse/) | Redshift Serverless, Spectrum, Glue Catalog | Lake queried in place; 773k-row star schema with zero-movement joins; ANALYZE cut plan cost 16x; UNLOAD/COPY round trip |
| 9 | [Low-Latency Trip Lookups](builds/09-low-latency-lookups/) | DynamoDB, S3 | Key design for zone/date lookups; GSI query 50x cheaper than a scan; conditional writes, TTL, PITR export to the lake |
| 10 | [Pipeline as Code](builds/10-pipeline-as-code/) | AWS SAM, CloudFormation, Lambda, SQS, CloudWatch, SNS | Build 2 pipeline rebuilt from one template; change sets reviewed; console drift detected and fixed; one-command teardown |
| 11 | [Encryption and Secrets](builds/11-encryption-secrets/) | KMS, S3, IAM, Secrets Manager, CloudTrail | Lake encrypted with a customer managed key; pipeline roles granted least-privilege key use; TLS-only bucket; secrets read at runtime; every key use audited |
| 12 | [Governed Access and PII Masking](builds/12-governed-access/) | Lake Formation, KMS, Athena, IAM | Analyst sees 4 of 8 riders and no email/phone through a data cell filter; credentials vended by Lake Formation with no S3 access of its own |
| 13 | [Observability and Alerting](builds/13-observability-alerting/) | CloudWatch, EventBridge, SNS, CloudTrail, Athena | One deliberate failure raised Glue event emails, a Step Functions alert and an alarm that self-recovered; month of audit logs queried in seconds; log integrity validated |
| 14 | [Performance and Cost Tuning](builds/14-performance-cost/) | Athena, Iceberg, Budgets, Cost Explorer | Column reads cut bytes 4x and Parquet stats skipped 72%; 16 streaming files compacted to 1; Iceberg OPTIMIZE + VACUUM to 1 file and 1 snapshot; reused results scanned 0 bytes; $20 budget |
| 15 | [End-to-End Run and Fixes](builds/15-end-to-end/) | S3, Lambda, EventBridge, Step Functions, Glue, Athena, KMS, Lake Formation, CloudWatch | May and June ran hands-free (194,415 and 193,594 trips); curated table re-partitioned by year/month with a full backfill; email check rewritten to count the uploaded file's month; encryption, governance and alarms re-verified |

**After the exam:** [teardown list](builds/15-end-to-end/TEARDOWN.md).

## Skills shown

- **Data lake design:** zones, Hive-style partitions, storage tiering based on access patterns
- **Event-driven pipelines:** S3 notifications, Lambda, async retries, failure destinations
- **Orchestration:** Step Functions (Glue and Athena `.sync`, SDK integrations, Retry/Catch, intrinsic functions to parse event keys, TestState), EventBridge S3 event rules
- **Streaming:** Kinesis Data Streams, Firehose format conversion, stream consumers, poison-record handling
- **Database replication:** DMS full load + CDC, MySQL binlog setup, private networking with VPC endpoints, Secrets Manager
- **ETL:** Glue Studio visual jobs, Spark SQL joins, job bookmarks (reset for a full backfill), partitioned writes with catalog updates from the job
- **Data quality:** schema and row-count checks with a quarantine path; Glue Data Quality (DQDL) gate that fails the job before loading
- **Lakehouse tables:** Apache Iceberg with idempotent `MERGE INTO` for CDC upserts and deletes; metadata tables, `OPTIMIZE` compaction, `VACUUM` snapshot expiry
- **Infrastructure as code:** AWS SAM / CloudFormation templates, change sets, drift detection, clean stack deletes
- **Governance:** Lake Formation registered locations, data cell filters (column + row), credential vending, hybrid IAM/LF operation
- **Security:** least-privilege IAM roles scoped to S3 prefixes; SSE-KMS with a customer managed key and S3 Bucket Key; TLS-only bucket policy; Secrets Manager; CloudTrail audit of key use; no access keys
- **Operations:** CloudWatch alarms, metric filters, dashboards as code, Logs Insights, EventBridge state-change alerts, SNS, CloudTrail with Athena and log file validation; debugging timeouts and memory starvation
- **NoSQL design:** DynamoDB partition/sort keys, GSIs, conditional writes, atomic counters, TTL, PITR, export to S3
- **Data warehousing:** Redshift Serverless, Spectrum external schemas, distribution and sort keys, materialized views, COPY/UNLOAD
- **Query optimization:** columnar formats, partitioning, partition projection, Parquet min/max skipping, small-file compaction with CTAS, query result reuse, workgroup scan limits
- **Cost control:** lifecycle rules, right-sized Lambda memory, AWS Budgets, Cost Explorer by service, cost allocation tags (activated from the management account), teardown after each build

## Repo layout

```
builds/     one folder per build: README, code, IAM policies, screenshots
scripts/    helpers (sample data generator)
```

## Reproduce

1. AWS account with an admin role, AWS CLI v2, Python 3.12 with `pandas` and `pyarrow`.
2. Download sample data from the [NYC TLC trip record page](https://www.nyc.gov/site/tlc/about/tlc-trip-record-data.page) into `data/`.
3. `python scripts/make_csv_sample.py 2024-01` makes a 200,000-row CSV sample.
4. Follow each build's README in order. Hourly resources are torn down at the end of each build.
