-- Build 15 (workgroup dea-wg, database dea_db; turn "Reuse query results" off)

-- Rows by month
SELECT year, month, count(*) AS trips
FROM trips_enriched
GROUP BY year, month
ORDER BY year, month;

-- The late-arriving trip
SELECT pickup_ts, dropoff_ts, trip_distance, fare_amount
FROM trips_enriched
WHERE year = 2024 AND month = 6;

-- Leading-zero month literal used by the state machine
SELECT count(*) FROM trips_enriched WHERE year = 2024 AND month = 05;

-- Partition pruning after the fix
SELECT avg(fare_amount) FROM trips_enriched;
SELECT avg(fare_amount) FROM trips_enriched WHERE year = 2024 AND month = 4;
