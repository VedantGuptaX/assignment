-- Content fingerprint of the database, one line per object:
--   <object>|<row count>|<md5 of every row, in a stable order>
--
-- scripts/backup.sh stores this next to each dump (<dump>.manifest) and
-- scripts/restore.sh recomputes it on the restored database. Identical output
-- means every row of every table, the migration history and the index
-- definitions came back exactly.
SET TimeZone = 'UTC';

SELECT 'table:hotel_bookings', count(*), md5(coalesce(string_agg(t::TEXT, E'\n' ORDER BY t.id), ''))
FROM hotel_bookings t
UNION ALL
SELECT 'table:booking_events', count(*), md5(coalesce(string_agg(t::TEXT, E'\n' ORDER BY t.id), ''))
FROM booking_events t
UNION ALL
SELECT 'table:schema_migrations', count(*), md5(coalesce(string_agg(t.version || ':' || t.checksum, E'\n' ORDER BY t.version), ''))
FROM schema_migrations t
UNION ALL
SELECT 'indexes:public', count(*), md5(coalesce(string_agg(indexdef, E'\n' ORDER BY indexname), ''))
FROM pg_indexes
WHERE schemaname = 'public'
UNION ALL
SELECT 'constraints:public', count(*), md5(coalesce(string_agg(conname || ' ' || pg_get_constraintdef(c.oid), E'\n' ORDER BY conname), ''))
FROM pg_constraint c
JOIN pg_namespace n ON n.oid = c.connamespace
WHERE n.nspname = 'public'
UNION ALL
SELECT 'sequence:booking_events_id_seq', last_value, md5(last_value::TEXT)
FROM booking_events_id_seq;
