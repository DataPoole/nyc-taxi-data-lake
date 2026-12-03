"""Build 11: read a secret at runtime instead of hard-coding it."""
import json

import boto3

client = boto3.client("secretsmanager", region_name="us-east-1")
resp = client.get_secret_value(SecretId="dea/demo/api")
secret = json.loads(resp["SecretString"])
print("user:", secret["api_user"])
print("key :", secret["api_key"][:3] + "***")
print("version:", resp["VersionId"])
