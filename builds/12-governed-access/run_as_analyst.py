"""Build 12: run one Athena query as the dea-analyst role and print the result."""
import sys
import time

import boto3

ROLE = "arn:aws:iam::124118675794:role/dea-analyst"
sql = sys.argv[1]

creds = boto3.client("sts").assume_role(RoleArn=ROLE, RoleSessionName="analyst")["Credentials"]
athena = boto3.client(
    "athena", region_name="us-east-1",
    aws_access_key_id=creds["AccessKeyId"],
    aws_secret_access_key=creds["SecretAccessKey"],
    aws_session_token=creds["SessionToken"],
)
qid = athena.start_query_execution(
    QueryString=sql, WorkGroup="dea-wg", QueryExecutionContext={"Database": "dea_db"}
)["QueryExecutionId"]

while True:
    status = athena.get_query_execution(QueryExecutionId=qid)["QueryExecution"]["Status"]
    if status["State"] in ("SUCCEEDED", "FAILED", "CANCELLED"):
        break
    time.sleep(1)

if status["State"] != "SUCCEEDED":
    print(status["State"], "-", status.get("StateChangeReason", ""))
    sys.exit(1)

for row in athena.get_query_results(QueryExecutionId=qid)["ResultSet"]["Rows"]:
    print(" | ".join(c.get("VarCharValue", "") for c in row["Data"]))
