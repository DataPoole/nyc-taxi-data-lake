#!/usr/bin/env bash
# Build 15: end-to-end run and fixes. Run step by step, not as one script.
export AWS_PROFILE=dea
B=dea-lake-124118675794

# Pre-flight
aws sts get-caller-identity --query Arn --output text
aws events describe-rule --name dea-new-clean-file --query State --output text
aws glue get-job --job-name dea-enrich-trips --query 'Job.Name' --output text

# New month in
curl -o data/yellow_tripdata_2024-05.parquet https://d37ci6vzurychx.cloudfront.net/trip-data/yellow_tripdata_2024-05.parquet
python scripts/make_csv_sample.py 2024-05
aws events enable-rule --name dea-new-clean-file
aws s3 cp data/trips_2024_05.csv s3://$B/raw/trips/year=2024/month=05/trips_2024_05.csv
SM=$(aws stepfunctions list-state-machines --query "stateMachines[?name=='dea-nightly-pipeline'].stateMachineArn | [0]" --output text)
aws stepfunctions list-executions --state-machine-arn $SM --max-results 1 --query 'executions[0].[name,status,startDate]' --output text

# Controls
aws s3api head-object --bucket $B --key curated/trips_enriched/<file>.parquet \
  --query '[ServerSideEncryption,BucketKeyEnabled,SSEKMSKeyId]' --output text
python builds/12-governed-access/run_as_analyst.py "SELECT count(*) FROM riders"
aws cloudwatch describe-alarms --query 'MetricAlarms[].[AlarmName,StateValue]' --output table
aws events disable-rule --name dea-new-clean-file

# Fix 1: partition the curated table (backfill)
LOC=$(aws glue get-job --job-name dea-enrich-trips --query 'Job.Command.ScriptLocation' --output text)
aws s3 cp $LOC builds/15-end-to-end/dea-enrich-trips-original.py
aws s3 cp builds/15-end-to-end/dea-enrich-trips.py $LOC
aws s3 mv s3://$B/curated/trips_enriched/ s3://$B/archive/trips_enriched_flat/ --recursive
aws glue get-table --database-name dea_db --name trips_enriched > builds/15-end-to-end/trips_enriched-table-before.json
aws glue delete-table --database-name dea_db --name trips_enriched
aws glue reset-job-bookmark --job-name dea-enrich-trips
RUN=$(aws glue start-job-run --job-name dea-enrich-trips --query JobRunId --output text)
aws glue get-job-run --job-name dea-enrich-trips --run-id $RUN --query 'JobRun.[JobRunState,ExecutionTime,ErrorMessage]' --output text
aws s3 ls s3://$B/curated/trips_enriched/year=2024/
aws glue get-table --database-name dea_db --name trips_enriched --query 'Table.PartitionKeys[].Name' --output text

# Fix 2: count the uploaded file's month
aws stepfunctions describe-state-machine --state-machine-arn $SM --query definition --output text > builds/15-end-to-end/sfn-definition-original.json
aws stepfunctions test-state --definition file://builds/15-end-to-end/test-get-file-month.json \
  --input file://builds/15-end-to-end/test-input.json --query '[status,output]' --output text
aws stepfunctions update-state-machine --state-machine-arn $SM --definition file://builds/15-end-to-end/sfn-definition.json

# Live proof with June
curl -o data/yellow_tripdata_2024-06.parquet https://d37ci6vzurychx.cloudfront.net/trip-data/yellow_tripdata_2024-06.parquet
python scripts/make_csv_sample.py 2024-06
aws events enable-rule --name dea-new-clean-file
aws s3 cp data/trips_2024_06.csv s3://$B/raw/trips/year=2024/month=06/trips_2024_06.csv
aws events disable-rule --name dea-new-clean-file
