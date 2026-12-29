-- Seed: 1000 bookings over the last 90 days (8 cities, 5 orgs, 40 hotels,
-- 5 statuses) and lifecycle events for roughly 70% of them.
-- Values are derived from hashing the row number instead of random(), so the
-- data is the same every time. Safe to re-run.

-- deterministic "random" number for a key
CREATE FUNCTION pg_temp.h(key TEXT) RETURNS BIGINT
LANGUAGE sql IMMUTABLE AS $$ SELECT abs(hashtext(key)::BIGINT) $$;

-- bookings
WITH
orgs AS (
  SELECT ARRAY[
    'a1b2c3d4-0001-4000-8000-000000000001',  -- Acme Travel
    'a1b2c3d4-0002-4000-8000-000000000002',  -- Globetrotter Corp
    'a1b2c3d4-0003-4000-8000-000000000003',  -- Northwind Holidays
    'a1b2c3d4-0004-4000-8000-000000000004',  -- Contoso Business Trips
    'a1b2c3d4-0005-4000-8000-000000000005'   -- Initech Offsites
  ]::UUID[] AS ids
),
cities AS (
  SELECT ARRAY['delhi', 'mumbai', 'bengaluru', 'chennai',
               'kolkata', 'hyderabad', 'jaipur', 'goa'] AS names
),
base AS (
  SELECT
    g,
    md5('booking-' || g)::UUID                                            AS id,
    date_trunc('minute', now())
      - make_interval(mins => (pg_temp.h('created-' || g) % (90 * 24 * 60))::INT)
                                                                          AS created_at,
    (pg_temp.h('lead-'   || g) % 45)::INT                                 AS lead_days,
    (pg_temp.h('nights-' || g) % 6 + 1)::INT                              AS nights,
    (2500 + pg_temp.h('rate-' || g) % 12500)::NUMERIC                     AS nightly_rate,
    pg_temp.h('status-' || g) % 100                                       AS status_roll
  FROM generate_series(1, 1000) AS g
)
INSERT INTO hotel_bookings
  (id, org_id, hotel_id, city, checkin_date, checkout_date, amount, status, created_at)
SELECT
  b.id,
  o.ids[1 + pg_temp.h('org-' || b.g) % array_length(o.ids, 1)],
  'HTL-' || lpad((1 + pg_temp.h('hotel-' || b.g) % 40)::TEXT, 3, '0'),
  c.names[1 + pg_temp.h('city-' || b.g) % array_length(c.names, 1)],
  (b.created_at::DATE + b.lead_days),
  (b.created_at::DATE + b.lead_days + b.nights),
  round(b.nights * b.nightly_rate * 1.12, 2),   -- incl. 12% tax
  CASE
    WHEN b.status_roll < 40 THEN 'confirmed'
    WHEN b.status_roll < 65 THEN 'completed'
    WHEN b.status_roll < 80 THEN 'pending'
    WHEN b.status_roll < 95 THEN 'cancelled'
    ELSE                         'refunded'
  END,
  b.created_at
FROM base b CROSS JOIN orgs o CROSS JOIN cities c
ON CONFLICT (id) DO NOTHING;

-- events, following each status' lifecycle
WITH
lifecycle (status, seq, event_type, offset_minutes) AS (
  VALUES
    ('pending',   1, 'booking.created',   0),
    ('pending',   2, 'payment.initiated', 2),

    ('confirmed', 1, 'booking.created',   0),
    ('confirmed', 2, 'payment.captured',  3),
    ('confirmed', 3, 'booking.confirmed', 4),

    ('completed', 1, 'booking.created',   0),
    ('completed', 2, 'payment.captured',  3),
    ('completed', 3, 'booking.confirmed', 4),
    ('completed', 4, 'guest.checked_in',  NULL),   -- at check-in date
    ('completed', 5, 'guest.checked_out', NULL),   -- at checkout date

    ('cancelled', 1, 'booking.created',   0),
    ('cancelled', 2, 'booking.cancelled', 720),

    ('refunded',  1, 'booking.created',   0),
    ('refunded',  2, 'payment.captured',  3),
    ('refunded',  3, 'booking.cancelled', 1440),
    ('refunded',  4, 'payment.refunded',  2880)
),
selected AS (
  SELECT *
  FROM hotel_bookings
  WHERE pg_temp.h('events-' || id::TEXT) % 10 < 7
)
INSERT INTO booking_events (booking_id, event_type, payload, created_at)
SELECT
  b.id,
  l.event_type,
  jsonb_strip_nulls(jsonb_build_object(
    'seq',         l.seq,
    'status',      b.status,
    'hotel_id',    b.hotel_id,
    'amount',      b.amount,
    'currency',    'INR',
    'channel',     (ARRAY['web', 'mobile', 'agent', 'api'])[1 + pg_temp.h('chan-' || b.id::TEXT) % 4],
    'payment_ref', CASE WHEN l.event_type LIKE 'payment.%'
                        THEN 'pay_' || left(md5(b.id::TEXT || l.event_type), 12) END
  )),
  CASE l.event_type
    WHEN 'guest.checked_in'  THEN b.checkin_date  + TIME '14:00'
    WHEN 'guest.checked_out' THEN b.checkout_date + TIME '11:00'
    ELSE b.created_at + make_interval(mins => l.offset_minutes)
  END
FROM selected b
JOIN lifecycle l ON l.status = b.status
WHERE NOT EXISTS (SELECT 1 FROM booking_events)
ORDER BY b.created_at, b.id, l.seq;

ANALYZE hotel_bookings;
ANALYZE booking_events;
