# Build 13: alarms, metric filter, retention, trail validation (us-east-1)
TOPIC=arn:aws:sns:us-east-1:124118675794:dea-alerts
SM=arn:aws:states:us-east-1:124118675794:stateMachine:dea-nightly-pipeline
TRAIL=arn:aws:cloudtrail:us-east-1:124118675794:trail/dea-trail

aws cloudtrail update-trail --name $TRAIL --enable-log-file-validation --region us-east-1
aws logs put-metric-filter --log-group-name /aws/lambda/dea-validate-trips --filter-name dea-access-denied \
  --filter-pattern '"AccessDenied"' \
  --metric-transformations metricName=AccessDeniedCount,metricNamespace=DEA,metricValue=1,defaultValue=0 --region us-east-1
aws logs put-retention-policy --log-group-name /aws/lambda/dea-validate-trips --retention-in-days 30 --region us-east-1
aws cloudwatch put-metric-alarm --alarm-name dea-kms-access-denied --namespace DEA --metric-name AccessDeniedCount \
  --statistic Sum --period 60 --evaluation-periods 1 --threshold 1 --comparison-operator GreaterThanOrEqualToThreshold \
  --treat-missing-data notBreaching --alarm-actions $TOPIC --tags Key=project,Value=dea --region us-east-1
aws cloudwatch put-metric-alarm --alarm-name dea-pipeline-failed --namespace AWS/States --metric-name ExecutionsFailed \
  --dimensions Name=StateMachineArn,Value=$SM --statistic Sum --period 60 --evaluation-periods 1 --threshold 1 \
  --comparison-operator GreaterThanOrEqualToThreshold --treat-missing-data notBreaching \
  --alarm-actions $TOPIC --tags Key=project,Value=dea --region us-east-1
aws cloudwatch put-dashboard --dashboard-name dea-pipeline --dashboard-body file://dashboard.json --region us-east-1
