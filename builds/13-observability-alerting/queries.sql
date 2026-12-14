-- Logs Insights (log group /aws/lambda/dea-validate-trips)
-- fields @timestamp, @message | filter @message like /AccessDenied/ | sort @timestamp desc | limit 20

-- Athena (workgroup dea-wg): table created from CloudTrail Event history "Create Athena table"
SELECT eventtime, eventname, useridentity.arn AS who, errorcode
FROM "default".cloudtrail_logs_aws_cloudtrail_logs_124118675794_576583f8
WHERE eventsource = 'kms.amazonaws.com' AND errorcode = 'AccessDenied'
ORDER BY eventtime DESC;
