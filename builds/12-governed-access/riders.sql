-- Build 12: synthetic rider table with PII-style columns (workgroup dea-etl-wg)
CREATE TABLE dea_db.riders
WITH (format = 'PARQUET', external_location = 's3://dea-lake-124118675794/curated/riders/')
AS SELECT * FROM (VALUES
  (1, 'Ana Diaz',     'ana.diaz@example.com',     '555-0101', 'Manhattan'),
  (2, 'Ben Okafor',   'ben.okafor@example.com',   '555-0102', 'Manhattan'),
  (3, 'Chloe Martin', 'chloe.martin@example.com', '555-0103', 'Brooklyn'),
  (4, 'Dev Patel',    'dev.patel@example.com',    '555-0104', 'Queens'),
  (5, 'Elena Rossi',  'elena.rossi@example.com',  '555-0105', 'Manhattan'),
  (6, 'Femi Adeyemi', 'femi.adeyemi@example.com', '555-0106', 'Brooklyn'),
  (7, 'Grace Kim',    'grace.kim@example.com',    '555-0107', 'Queens'),
  (8, 'Hugo Silva',   'hugo.silva@example.com',   '555-0108', 'Manhattan')
) AS t (rider_id, full_name, email, phone, home_borough);
