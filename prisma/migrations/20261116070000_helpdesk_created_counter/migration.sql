-- The Overview's "Hand-offs this week" reads the `created:YYYY-MM-DD` counter (tickets created in
-- that UTC week: every ticket is a chat hand-off), kept on write by src/server/helpdesk/state.ts and
-- recounted nightly by the `helpdesk-counters` job. Data only: this week's row, counted once from
-- tickets(created_at) so the tile is right from the first day. Safe for the previous code (it never
-- reads the row); a ticket the previous code creates meanwhile is added by the nightly recount.
BEGIN;

INSERT INTO "helpdesk_counters" ("name", "value", "updated_at")
SELECT 'created:' || to_char(date_trunc('week', now() AT TIME ZONE 'UTC'), 'YYYY-MM-DD'),
  (SELECT count(*) FROM "tickets"
   WHERE "created_at" >= (date_trunc('week', now() AT TIME ZONE 'UTC') AT TIME ZONE 'UTC'))::int,
  now()
ON CONFLICT ("name") DO UPDATE SET "value" = EXCLUDED."value", "updated_at" = now();

COMMIT;
