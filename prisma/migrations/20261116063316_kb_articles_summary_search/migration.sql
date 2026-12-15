-- Help-center search and the assistant's sources also match an article's summary (`excerpt`):
-- "bag split" finds "Damaged or missing items", whose summary says "A bag arrived split". A stored
-- vector kept by a trigger (as kb_chunks.search_vec), read with the article's first chunk
-- (KB_SUMMARY_VECTOR in src/server/kb/search.ts).
-- Expand only: a new nullable column the previous code never reads, its trigger, a backfill of the
-- rows already there (one row per article: a small table) and its GIN index. Safe for the old code.
BEGIN;

-- AlterTable
ALTER TABLE "kb_articles" ADD COLUMN     "summary_vec" tsvector;

-- The one place the vector is computed.
CREATE FUNCTION "kb_articles_summary_vec_fn"() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  NEW."summary_vec" := setweight(to_tsvector('simple', NEW."excerpt"), 'B');
  RETURN NEW;
END
$$;

CREATE TRIGGER "kb_articles_summary_vec_trg"
  BEFORE INSERT OR UPDATE OF "excerpt" ON "kb_articles"
  FOR EACH ROW EXECUTE FUNCTION "kb_articles_summary_vec_fn"();

-- Backfill the rows already there.
UPDATE "kb_articles" SET "summary_vec" = setweight(to_tsvector('simple', "excerpt"), 'B');

-- CreateIndex
CREATE INDEX "kb_articles_summary_vec_idx" ON "kb_articles" USING GIN ("summary_vec");

COMMIT;
