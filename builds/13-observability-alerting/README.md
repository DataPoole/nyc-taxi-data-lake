# Build 13: Observability and Alerting (CloudWatch + EventBridge + CloudTrail)

The pipeline gets eyes and alarms: a dashboard defined as code, metric and state-change alerts to email,
a log-based metric, and an audit trail that can be queried with SQL and proven untampered.
Then one deliberate failure to prove every alert path fires and recovers on its own.

```mermaid
flowchart LR
  SF[Step Functions run] -->|ExecutionsFailed| AL[Alarm dea-pipeline-failed]
  G[Glue job] -->|Job State Change FAILED| EB[EventBridge rule dea-glue-job-failed]
  L[Lambda logs] -->|metric filter AccessDenied| AD[Alarm dea-kms-access-denied]
  AL --> SNS[SNS dea-alerts → email]
  EB --> SNS
  AD --> SNS
  SF -->|Catch| SNS
  CT[CloudTrail dea-trail<br/>file validation] --> S3[(Trail bucket)] --> ATH[Athena SQL]
  D[Dashboard dea-pipeline<br/>dashboard.json]
```

## What I built

| Item | Setting |
|---|---|
| Audit | `dea-trail` (multi-Region, from Build 0): log file validation turned on |
| Log metric | Metric filter `"AccessDenied"` on the validation Lambda's logs → `DEA/AccessDeniedCount`; log retention 30 days |
| Alarms | `dea-pipeline-failed` (AWS/States ExecutionsFailed ≥ 1) and `dea-kms-access-denied` → SNS, missing data = not breaching |
| Events | Rule `dea-glue-job-failed` ([pattern](glue-job-failed-pattern.json)) → SNS |
| Dashboard | [`dashboard.json`](dashboard.json): Lambda invocations/errors/duration, pipeline succeeded/failed, alarm status |
| Commands | [`observability.sh`](observability.sh), [`queries.sql`](queries.sql) |

## Results

- **Deliberate failure:** a manual run with no new files. Glue failed at 09:53 and again on retry at 09:56; the EventBridge rule emailed both; the Step Functions Catch emailed; the alarm went **OK → ALARM at 10:00** and **back to OK at 10:06** without intervention.
- **Logs Insights vs metric filter:** the Build 11 `AccessDenied` is still searchable in the logs, but the new metric filter didn't count it: filters only see events that arrive after they exist.
- **CloudTrail in Athena:** the Build 11 denied `Decrypt` by `dea-validate-trips-role` found in 2.7 seconds, scanning 10 MB of a month of logs. KMS `DryRunOperationException` rows are permission checks, not failures.
- **Integrity:** `validate-logs`: 1/1 digest files valid, 31/31 log files valid.

![Dashboard](screenshots/b13-01-dashboard.png)
![Alarm history](screenshots/b13-02-alarm-history.png)
![CloudTrail in Athena](screenshots/b13-03-cloudtrail-athena.png)
![Log file validation](screenshots/b13-04-validate-logs.png)

## Design decisions

| Decision | Why |
|---|---|
| EventBridge for Glue failures, alarms for counts | State changes arrive as events (no polling); thresholds on metrics belong to alarms |
| Treat missing data as not breaching | Quiet nights don't page anyone; the alarm recovers automatically |
| Metric filter on log text | Turns a known failure string into a number you can alarm on |
| Dashboard as JSON in the repo | Reproducible and reviewable like any other code |
| Athena over trail logs | Full SQL and retention beyond Event history's 90 days |
| Log file validation | Proves audit logs weren't altered after delivery |

## What broke and how I fixed it

- **Console moved again:** Rules are under Event buses → default; Logs Insights now sits under Logs → Log Analytics.
- **Logs Insights showed nothing at first:** default time range was too short; the events were from Dec 3 (confirmed with `filter-log-events`).
- **Athena TABLE_NOT_FOUND:** the CloudTrail table is in the `default` database; qualified it as `"default".table`.

## Cost

About $0.10 for two short Glue runs, plus about $0.30/month for the custom metric. Alarms and the dashboard are within the free tier.
