# Teardown (after the exam)

Keep everything until the exam is done: the lake is the study lab. Then tear down in this order.
Ongoing cost while idle is small (the KMS key about $1/month, secrets $0.40 each per month, a custom metric about $0.30/month, S3 storage), but it isn't zero.

Use the lab login (`export AWS_PROFILE=dea`). Names below are the ones used in these builds; confirm with the inventory command first.

## 0. Inventory

```
aws resourcegroupstaggingapi get-resources --tag-filters Key=project,Values=dea \
  --query 'ResourceTagMappingList[].ResourceARN' --output text | tr '\t' '\n'
```

## 1. Stop triggers and pipelines

- [ ] `aws events delete-rule` for `dea-new-clean-file` and `dea-glue-job-failed` (remove targets first: `aws events remove-targets`)
- [ ] Delete state machine `dea-nightly-pipeline`
- [ ] Delete Glue job `dea-enrich-trips` and any crawlers (`aws glue get-crawlers`)
- [ ] Delete Lambda functions (validation, stream consumer) and their SQS queues
- [ ] Delete the Build 10 SAM / CloudFormation stack (`aws cloudformation list-stacks`, then `delete-stack`)
- [ ] Confirm no Kinesis streams, Firehose streams, DMS tasks/instances, RDS instances or Redshift Serverless workgroups remain (all were torn down per build; check anyway)

## 2. Data services

- [ ] Delete DynamoDB table `dea-zone-daily`
- [ ] Delete Athena workgroups `dea-wg` and `dea-etl-wg` (`--recursive-delete-option`)
- [ ] Delete Glue database `dea_db` (drops all table definitions)
- [ ] Lake Formation: revoke the analyst grants and data cell filter, deregister the S3 location, remove yourself as data lake admin

## 3. Monitoring and audit

- [ ] Delete alarms `dea-kms-access-denied`, `dea-pipeline-failed`, `dea-validate-errors`
- [ ] Delete dashboard `dea-pipeline`, the metric filter and the lab log groups
- [ ] Delete trail `dea-trail` (then its log bucket)
- [ ] Delete SNS topic `dea-alerts`
- [ ] Delete budget `dea-monthly`

## 4. Storage and keys (last)

- [ ] Empty and delete bucket `dea-lake-124118675794`. It is versioned: use the console's **Empty** (deletes all versions and delete markers) before **Delete**
- [ ] Delete Secrets Manager secrets (`--force-delete-without-recovery` or accept the recovery window)
- [ ] Schedule deletion of KMS key `alias/dea-lake-key` (7–30 day waiting period) only after the bucket is gone; data encrypted with it becomes unreadable
- [ ] Delete lab IAM roles and policies (pipeline roles, analyst role)

## 5. Keep

- The GitHub repo, screenshots and study docs
- The management account's root MFA (passkey plus authenticator backup)
