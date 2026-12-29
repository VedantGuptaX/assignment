-- Index for the "bookings per org/status in a city, last 30 days" report.
-- Equality column (city) first, range column (created_at) second, and the rest
-- of the selected columns in INCLUDE so the query can be an index-only scan.
-- Reasoning + benchmark in the README.
--
-- On a big live table this should be CREATE INDEX CONCURRENTLY (outside a txn).

CREATE INDEX hotel_bookings_city_created_at_idx
  ON hotel_bookings (city, created_at)
  INCLUDE (org_id, status, amount);
