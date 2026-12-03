# Build 11: Encryption and Secrets (KMS + Secrets Manager)

The lake moves from default S3 encryption to a customer managed KMS key, enforced by default for every new
object. Then the realistic part: the existing pipeline breaks because its roles can't use the key, gets fixed
with a least-privilege policy, and every key use shows up in CloudTrail. Plus TLS-only access, a tighter Glue
role, and credentials read from Secrets Manager instead of code.

```mermaid
flowchart LR
  K[KMS key alias/dea-lake-key<br/>yearly rotation] --> B[(S3 dea-lake<br/>default SSE-KMS + Bucket Key<br/>TLS-only policy)]
  L[Lambda role] -->|kms:Decrypt / GenerateDataKey| K
  G[Glue role] -->|kms:Decrypt / GenerateDataKey| K
  SF[Step Functions role] -->|kms:Decrypt / GenerateDataKey| K
  SM[Secrets Manager dea/demo/api] -->|encrypted with| K
  K -.->|every call logged| CT[CloudTrail event history]
```

## What I built

| Item | Setting |
|---|---|
| Key | Customer managed, alias `alias/dea-lake-key`, automatic rotation every 365 days |
| Bucket encryption | [`bucket-encryption.json`](bucket-encryption.json): SSE-KMS default with the key, S3 Bucket Key enabled (SSE-C blocked) |
| Role access | [`kms-use-policy.json`](kms-use-policy.json): `kms:Decrypt` + `kms:GenerateDataKey` on this key only, for the Lambda, Glue and Step Functions roles |
| In transit | [`deny-insecure-transport.json`](deny-insecure-transport.json): Deny all S3 actions when `aws:SecureTransport` is false |
| Least privilege | Removed `AWSGlueConsoleFullAccess` from the Glue job role |
| Secrets | `dea/demo/api` encrypted with the key, read by [`get_secret.py`](get_secret.py), then deleted |

## Results

- **New vs old objects:** a new file was `aws:kms` with the Bucket Key; the April file from Build 7 stayed `AES256`.
  Default encryption only applies to new writes.
- **Break it:** a trips file uploaded to `raw/` made the validation Lambda fail with
  `not authorized to perform: kms:Decrypt ... because no identity-based policy allows the kms:Decrypt action`.
- **Fix:** one scoped IAM policy on three roles. The next upload landed in `clean/`, encrypted with the key, and
  the **failed event succeeded on Lambda's automatic retry**, with nothing lost.
- **TLS:** listing the bucket over HTTP returned AccessDenied ("explicit deny in a resource-based policy"); HTTPS worked.
- **Audit:** CloudTrail shows CreateKey, every Decrypt and GenerateDataKey by role, and the denied Decrypt with `errorCode: AccessDenied`.
- **Cleanup:** test files and the secret deleted, so nothing duplicate reaches Glue.

![Default encryption](screenshots/b11-01-default-encryption.png)
![KMS events in CloudTrail](screenshots/b11-02-cloudtrail-kms-events.png)
![Denied decrypt in CloudTrail](screenshots/b11-03-kms-access-denied.png)

## Design decisions

| Decision | Why |
|---|---|
| Customer managed key over SSE-S3 | Control who can decrypt, rotation, and a CloudTrail record of every use |
| S3 Bucket Key | Cuts KMS requests (and cost) for SSE-KMS |
| Key access through IAM, scoped to one key | The key policy delegates to IAM; each role gets only Decrypt + GenerateDataKey on this key |
| Explicit Deny for non-TLS | A Deny overrides any Allow, so in-transit encryption applies to everyone |
| Secrets Manager for credentials | No secrets in code or config; rotation available for database credentials |
| Keep the key | Objects written since today need it; deleting it would make them unreadable |

## Cost

About $1/month for the key, plus fractions of a cent in KMS requests. The secret was deleted the same day.
