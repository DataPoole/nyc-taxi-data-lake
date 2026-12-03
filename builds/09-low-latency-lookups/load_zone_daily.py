"""Build 9: aggregate April trips per pickup zone per day and load them into DynamoDB."""
import time
from decimal import Decimal

import boto3
import pandas as pd

TABLE = "dea-zone-daily"
trips = pd.read_csv("data/trips_2024_04.csv", parse_dates=["tpep_pickup_datetime"])
zones = pd.read_csv("data/taxi_zone_lookup.csv")

trips = trips[(trips["fare_amount"] >= 0) & (trips["trip_distance"] > 0)]
trips = trips[trips["tpep_pickup_datetime"].dt.strftime("%Y-%m") == "2024-04"]
trips["trip_date"] = trips["tpep_pickup_datetime"].dt.strftime("%Y-%m-%d")

daily = (trips.groupby(["PULocationID", "trip_date"])
         .agg(trips=("fare_amount", "size"), total_fare=("fare_amount", "sum"))
         .reset_index()
         .merge(zones, left_on="PULocationID", right_on="LocationID", how="left"))

expires = int(time.time()) + 30 * 24 * 3600  # TTL: 30 days from now
table = boto3.resource("dynamodb", region_name="us-east-1").Table(TABLE)
with table.batch_writer() as batch:
    for r in daily.itertuples(index=False):
        batch.put_item(Item={
            "zone_id": int(r.PULocationID),
            "trip_date": r.trip_date,
            "borough": str(r.Borough),
            "zone": str(r.Zone),
            "trips": int(r.trips),
            "avg_fare": Decimal(str(round(r.total_fare / r.trips, 2))),
            "expires_at": expires,
        })
print(f"Loaded {len(daily):,} items into {TABLE}")
