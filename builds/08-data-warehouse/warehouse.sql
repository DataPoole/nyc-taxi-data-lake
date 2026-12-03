-- Build 8: Redshift Serverless (Query editor v2, workgroup dea-rs-wg, database dev)

-- 1. Spectrum: query the lake in place through the Glue catalog
CREATE EXTERNAL SCHEMA lake
FROM DATA CATALOG DATABASE 'dea_db'
IAM_ROLE default;

SELECT year, month, count(*) AS trips
FROM lake.trips_enriched
GROUP BY year, month
ORDER BY year, month;

-- 2. Local star schema: small dimension copied to every node, fact distributed by join key
CREATE TABLE dim_zone (
  location_id INT,
  borough     VARCHAR(32),
  zone        VARCHAR(64)
) DISTSTYLE ALL;

INSERT INTO dim_zone
SELECT DISTINCT pu_location_id, pickup_borough, pickup_zone
FROM lake.trips_enriched;

CREATE TABLE fact_trips (
  vendor_id       INT,
  pickup_ts       TIMESTAMP,
  dropoff_ts      TIMESTAMP,
  passenger_count DOUBLE PRECISION,
  trip_distance   DOUBLE PRECISION,
  pu_location_id  INT,
  do_location_id  INT,
  payment_type    INT,
  fare_amount     DOUBLE PRECISION,
  tip_amount      DOUBLE PRECISION,
  total_amount    DOUBLE PRECISION,
  year            INT,
  month           INT
) DISTKEY (pu_location_id) SORTKEY (pickup_ts);

INSERT INTO fact_trips
SELECT vendor_id, pickup_ts, dropoff_ts, passenger_count, trip_distance,
       pu_location_id, do_location_id, payment_type, fare_amount, tip_amount, total_amount,
       CAST(year AS INT), CAST(month AS INT)
FROM lake.trips_enriched;

SELECT count(*) FROM fact_trips;
SELECT count(*) FROM dim_zone;

-- 3. Join and plan
SELECT d.borough, count(*) AS trips, round(avg(f.fare_amount), 2) AS avg_fare
FROM fact_trips f
JOIN dim_zone d ON f.pu_location_id = d.location_id
GROUP BY d.borough
ORDER BY trips DESC;

EXPLAIN
SELECT d.borough, count(*)
FROM fact_trips f
JOIN dim_zone d ON f.pu_location_id = d.location_id
GROUP BY d.borough;

-- 4. Materialized view with auto refresh (local tables only)
CREATE MATERIALIZED VIEW mv_borough_month
AUTO REFRESH YES
AS
SELECT d.borough, f.year, f.month, count(*) AS trips, sum(f.fare_amount) AS total_fare
FROM fact_trips f
JOIN dim_zone d ON f.pu_location_id = d.location_id
GROUP BY d.borough, f.year, f.month;

SELECT * FROM mv_borough_month ORDER BY year, month, trips DESC;

-- 5. UNLOAD to the lake as Parquet, then COPY it back
UNLOAD ('SELECT borough, year, month, trips, total_fare FROM mv_borough_month')
TO 's3://dea-lake-124118675794/curated/rs_unload/borough_month_'
IAM_ROLE default
FORMAT AS PARQUET;

CREATE TABLE borough_month_copy (
  borough    VARCHAR(32),
  year       INT,
  month      INT,
  trips      BIGINT,
  total_fare DOUBLE PRECISION
);

COPY borough_month_copy
FROM 's3://dea-lake-124118675794/curated/rs_unload/borough_month_'
IAM_ROLE default
FORMAT AS PARQUET;

SELECT count(*) FROM borough_month_copy;

-- 6. Break it: COPY into a table whose columns don't match the files
COPY fact_trips
FROM 's3://dea-lake-124118675794/curated/rs_unload/borough_month_'
IAM_ROLE default
FORMAT AS PARQUET;
