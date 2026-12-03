"""Build 10: validate a CSV dropped under raw/ and copy it to clean/ or quarantine/."""
import json
import urllib.parse

import boto3

s3 = boto3.client("s3")
REQUIRED = {"tpep_pickup_datetime", "PULocationID", "fare_amount", "trip_distance"}


def handler(event, context):
    for record in event["Records"]:
        bucket = record["s3"]["bucket"]["name"]
        key = urllib.parse.unquote_plus(record["s3"]["object"]["key"])
        body = s3.get_object(Bucket=bucket, Key=key)["Body"]
        lines = body.iter_lines()
        header = next(lines, b"").decode("utf-8-sig").strip().split(",")
        rows = sum(1 for _ in lines)
        valid = REQUIRED.issubset(header) and rows > 0
        dest = ("clean/" if valid else "quarantine/") + key.split("raw/", 1)[1]
        s3.copy_object(Bucket=bucket, Key=dest, CopySource={"Bucket": bucket, "Key": key})
        print(json.dumps({"key": key, "rows": rows, "valid": valid, "dest": dest}))
