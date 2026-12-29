-- Core tables. Based on the suggested schema, with a few changes (see README):
-- created_at is timestamptz, some CHECK constraints, and a real FK on booking_events.

CREATE TABLE hotel_bookings (
  id            UUID          PRIMARY KEY DEFAULT gen_random_uuid(),
  org_id        UUID          NOT NULL,
  hotel_id      VARCHAR(100)  NOT NULL,
  city          VARCHAR(100)  NOT NULL,
  checkin_date  DATE          NOT NULL,
  checkout_date DATE          NOT NULL,
  amount        NUMERIC(12,2) NOT NULL,
  status        VARCHAR(50)   NOT NULL,
  created_at    TIMESTAMPTZ   NOT NULL DEFAULT now(),

  CONSTRAINT hotel_bookings_stay_dates_chk CHECK (checkout_date > checkin_date),
  CONSTRAINT hotel_bookings_amount_chk     CHECK (amount >= 0),
  CONSTRAINT hotel_bookings_city_lower_chk CHECK (city = lower(city)),
  -- not `status IN (...)`: on a varchar column that form comes back slightly
  -- different after pg_dump/pg_restore and breaks the restore fingerprint check
  CONSTRAINT hotel_bookings_status_chk     CHECK (
    status::TEXT = ANY (ARRAY['pending', 'confirmed', 'completed', 'cancelled', 'refunded']::TEXT[])
  )
);

CREATE TABLE booking_events (
  id         BIGSERIAL     PRIMARY KEY,
  booking_id UUID          NOT NULL REFERENCES hotel_bookings (id) ON DELETE CASCADE,
  event_type VARCHAR(100)  NOT NULL,
  payload    JSONB,
  created_at TIMESTAMPTZ   NOT NULL DEFAULT now()
);

-- FK index + "events of a booking in order"
CREATE INDEX booking_events_booking_id_created_at_idx
  ON booking_events (booking_id, created_at);
