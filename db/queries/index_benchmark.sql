-- 1000 seed rows is too small to show the index properly, so this fills a
-- scratch copy of hotel_bookings with 500k rows and runs the report query with
-- and without the index. Only touches the "bench" schema, dropped at the end.
\set ON_ERROR_STOP on
\pset pager off
SET client_min_messages = warning;

DROP SCHEMA IF EXISTS bench CASCADE;
CREATE SCHEMA bench;

CREATE TABLE bench.hotel_bookings (LIKE public.hotel_bookings INCLUDING DEFAULTS INCLUDING CONSTRAINTS);
ALTER TABLE bench.hotel_bookings ADD PRIMARY KEY (id);

INSERT INTO bench.hotel_bookings
  (id, org_id, hotel_id, city, checkin_date, checkout_date, amount, status, created_at)
SELECT
  gen_random_uuid(),
  ('a1b2c3d4-000' || (1 + g % 5) || '-4000-8000-00000000000' || (1 + g % 5))::UUID,
  'HTL-' || lpad((1 + g % 40)::TEXT, 3, '0'),
  (ARRAY['delhi', 'mumbai', 'bengaluru', 'chennai', 'kolkata', 'hyderabad', 'jaipur', 'goa'])[1 + (g * 7) % 8],
  current_date + (g % 30),
  current_date + (g % 30) + 1 + (g % 5),
  round((2500 + (g * 37) % 12500)::NUMERIC, 2),
  (ARRAY['pending', 'confirmed', 'completed', 'cancelled', 'refunded'])[1 + (g / 5) % 5],
  now() - make_interval(secs => (g::BIGINT * 7919) % (730 * 86400))
FROM generate_series(1, 500000) AS g;

CREATE INDEX hotel_bookings_city_created_at_idx
  ON bench.hotel_bookings (city, created_at)
  INCLUDE (org_id, status, amount);

-- vacuum sets the visibility map, otherwise index-only scans still hit the heap
VACUUM (ANALYZE) bench.hotel_bookings;

\echo
\echo '--- with index (city, created_at) INCLUDE (org_id, status, amount)'
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT org_id, status, COUNT(*), SUM(amount)
FROM bench.hotel_bookings
WHERE city = 'delhi'
  AND created_at >= NOW() - INTERVAL '30 days'
GROUP BY org_id, status;

DROP INDEX bench.hotel_bookings_city_created_at_idx;

\echo
\echo '--- without index'
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT org_id, status, COUNT(*), SUM(amount)
FROM bench.hotel_bookings
WHERE city = 'delhi'
  AND created_at >= NOW() - INTERVAL '30 days'
GROUP BY org_id, status;

DROP SCHEMA bench CASCADE;
