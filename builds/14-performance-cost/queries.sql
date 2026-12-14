-- Build 14: Performance and cost tuning (Athena engine v3)

-- 1. Pruning measurements (workgroup dea-wg, database dea_db)
-- Q1: one column, all rows (baseline)
SELECT avg(fare_amount) FROM trips_enriched;
-- Q2: one column, April only (trips_enriched is not partitioned; Parquet min/max stats skip row groups)
SELECT avg(fare_amount) FROM trips_enriched WHERE year = 2024 AND month = 4;
-- Confirm the table definition (no "# Partition Information" section = not partitioned)
DESCRIBE trips_enriched;
-- Q3: six columns, all rows
SELECT avg(fare_amount), avg(tip_amount), avg(total_amount),
       avg(trip_distance), avg(passenger_count), count(DISTINCT pickup_zone)
FROM trips_enriched;

-- 2. Small-file compaction (workgroup dea-etl-wg)
SELECT count(DISTINCT "$path") AS files, count(*) AS row_count FROM stream_trips;

CREATE TABLE dea_db.stream_trips_compact
WITH (
  format = 'PARQUET',
  write_compression = 'SNAPPY',
  external_location = 's3://dea-lake-124118675794/curated/stream_compact/'
) AS
SELECT * FROM dea_db.stream_trips;

SELECT count(DISTINCT "$path") AS files, count(*) AS row_count FROM stream_trips_compact;

-- 3. Iceberg maintenance on zones_current
SELECT committed_at, snapshot_id, operation
FROM "dea_db"."zones_current$snapshots"
ORDER BY committed_at;

SELECT content, count(*) AS files, sum(record_count) AS records
FROM "dea_db"."zones_current$files"
GROUP BY content;

SELECT count(*) AS row_count FROM zones_current;

OPTIMIZE dea_db.zones_current REWRITE DATA USING BIN_PACK;
VACUUM dea_db.zones_current;

SELECT
  (SELECT count(*) FROM "dea_db"."zones_current$snapshots") AS snapshots,
  (SELECT count(*) FROM "dea_db"."zones_current$files") AS files,
  (SELECT sum(record_count) FROM "dea_db"."zones_current$files") AS file_records,
  (SELECT count(*) FROM dea_db.zones_current) AS row_count;

-- 4. Query result reuse (toggle "Reuse query results" on, run twice)
SELECT avg(fare_amount), avg(tip_amount) FROM trips_enriched;
