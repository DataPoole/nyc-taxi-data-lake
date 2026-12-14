# Build 12: Governed Access and PII Masking (Lake Formation)

A rider table with PII-style columns is put under Lake Formation control. An analyst role with **no S3
access at all** queries it through Athena and sees only Manhattan riders, without email or phone; Lake
Formation decides what each role sees at the column and row level and hands out the S3 credentials itself.
Every other table keeps working under plain IAM, so the existing pipelines are untouched.

```mermaid
flowchart LR
  AN[dea-analyst role<br/>Athena + catalog read<br/>no S3 on the lake] --> ATH[Athena dea-wg]
  ATH -->|GetDataAccess| LF[Lake Formation<br/>filter riders_manhattan_no_contact]
  LF -->|vended credentials| SLR[LF service-linked role]
  SLR -->|kms:Decrypt via key policy| K[KMS alias/dea-lake-key]
  SLR --> S3[(S3 curated/riders/<br/>registered location)]
  ATH -.->|trips_enriched: plain IAM| X[Access denied]
```

## What I built

| Item | Setting |
|---|---|
| Table | [`riders.sql`](riders.sql): 8 synthetic riders (example.com emails, 555-01xx phones), Parquet in `curated/riders/`, SSE-KMS |
| Admin | My role is the data lake administrator (us-east-1) |
| Registered location | `s3://dea-lake-…/curated/riders` with the Lake Formation service-linked role, Lake Formation permission mode |
| Key policy | [`key-policy.json`](key-policy.json): root statement kept, plus Decrypt/Encrypt/GenerateDataKey for the LF service-linked role |
| Analyst | `dea-analyst` ([trust](analyst-trust.json), [policy](analyst-policy.json)): Athena on dea-wg, results bucket, catalog reads, `lakeformation:GetDataAccess` |
| Permissions | [`lake-formation-grants.sh`](lake-formation-grants.sh): IAMAllowedPrincipals revoked on riders only; analyst gets SELECT through the data cell filter and DESCRIBE on the table |
| Data filter | `riders_manhattan_no_contact`: excludes `email`, `phone`; rows where `home_borough = 'Manhattan'` |
| Test | [`run_as_analyst.py`](run_as_analyst.py) assumes the analyst role and runs one Athena query |

## Results

| Query as the analyst | Result |
|---|---|
| `SELECT * FROM riders` | 4 rows (Manhattan), 3 columns: rider_id, full_name, home_borough |
| `SELECT email FROM riders` | `COLUMN_NOT_FOUND ... or requester is not authorized` |
| `SELECT count(*) FROM trips_enriched` | `PERMISSION_DENIED ... not authorized to perform: s3:ListBucket` (IAM-governed table, analyst has no S3 rights) |

As the admin, the same `SELECT *` returns all 8 rows and 5 columns.

![Data filter](screenshots/b12-01-data-filter.png)
![Analyst results](screenshots/b12-02-analyst-results.png)

## Design decisions

| Decision | Why |
|---|---|
| Govern one table, keep IAM for the rest | Hybrid adoption: the Glue job and Step Functions keep their IAM access; governance is added table by table |
| Analyst has no S3 permissions | Data access only through Lake Formation, so filters can't be bypassed by reading files directly |
| Data cell filter (column + row) | One object expresses both PII hiding and row scoping; `SELECT *` silently returns allowed columns |
| KMS key policy, not IAM, for the LF role | Service-linked roles can't take IAM policies; the key policy grants it directly |

## What broke and how I fixed it

- **Wrong Region:** first made myself data lake admin in us-east-2 (Ohio). Lake Formation settings are per Region; redid it in us-east-1.
- **Console didn't show the IAMAllowedPrincipals grant:** `list-permissions` did; revoked it with the CLI.
- **`list-permissions` with a principal needs a resource:** re-ran the check per resource (table, then data filter).

## Cost

Free: Lake Formation permissions have no charge; Athena queries scanned under 1 KB.
