import {Prisma, type PrismaClient} from '../../generated/prisma/client';
import type {KbSearchHit} from '../../lib/kb-types';

/**
 * Full-text search over `kb_chunks` (published articles split by heading, plus snippets).
 *
 * The vector is STORED in `kb_chunks.search_vec` (migration 20261112121731): a trigger sets it
 * to `setweight(to_tsvector('simple', heading), 'A') || setweight(to_tsvector('simple', text), 'B')`
 * on every insert and on updates of heading/text, and the GIN index `kb_chunks_search_vec_idx`
 * is on it. Matching and ranking read the column (no to_tsvector per row); the chunk table is
 * aliased `c` in every query that uses this.
 */
export const KB_SEARCH_VECTOR = Prisma.sql`c."search_vec"`;

/**
 * An article's summary (`excerpt`), STORED in `kb_articles.summary_vec` (migration
 * 20261116063316): a trigger sets it to `setweight(to_tsvector('simple', excerpt), 'B')` on insert
 * and on updates of the excerpt; GIN index `kb_articles_summary_vec_idx`. The summary belongs with
 * the article's FIRST chunk (`position = 0`, its heading is the title): search and the assistant
 * match that chunk on `chunk vector || summary vector`, so "bag split" finds an article whose
 * summary says "A bag arrived split". The article table is aliased `a`.
 */
export const KB_SUMMARY_VECTOR = Prisma.sql`a."summary_vec"`;

const MAX_PREFIX_WORDS = 8;

/** Words this long or longer match as prefixes; shorter ones ("uk", "eu", "tea") only exactly. */
export const PREFIX_MIN_LENGTH = 4;

/** A tsquery term for one word (letters/digits only): `word:*` from PREFIX_MIN_LENGTH up, else `word`. */
export function tsTerm(word: string): string {
  return word.length >= PREFIX_MIN_LENGTH ? `${word}:*` : word;
}

/**
 * The 'simple' configuration doesn't stem ("grinders" never matches "grinder"), so a search also
 * matches word prefixes: `prefixQuery('Burr grinders in the UK?')` → `'burr:* & grinders:* & in & the & uk'`,
 * or `null` when no word of 2+ letters or digits is left. Words under PREFIX_MIN_LENGTH match
 * exactly ("uk:*" would also match "ukulele"). Only letters and digits survive, so the result is
 * always valid `to_tsquery` syntax; it is still sent as a bound parameter, never SQL text.
 */
export function prefixQuery(q: string): string | null {
  const words = [
    ...new Set(
      q
        .toLowerCase()
        .split(/[^\p{L}\p{N}]+/u)
        .filter(word => word.length >= 2)
    ),
  ].slice(0, MAX_PREFIX_WORDS);
  return words.length ? words.map(tsTerm).join(' & ') : null;
}

/**
 * The words of `q` OR-ed (`'bag | split:*'`), for the fallback when no article has them all, or
 * `null` when no word of 2+ letters or digits is left. Same words and prefixes as `prefixQuery`.
 */
export function anyWordQuery(q: string): string | null {
  const all = prefixQuery(q);
  return all ? all.split(' & ').join(' | ') : null;
}

/** The tsquery for a visitor's search: their words as typed (websearch syntax) OR as prefixes. */
export function kbTsQuery(q: string): Prisma.Sql {
  const prefix = prefixQuery(q);
  return prefix
    ? Prisma.sql`(websearch_to_tsquery('simple', ${q}) || to_tsquery('simple', ${prefix}))`
    : Prisma.sql`websearch_to_tsquery('simple', ${q})`;
}

/**
 * Any of the visitor's words in the 'simple' configuration: which summaries are worth checking
 * against the full query (the GIN index finds them). `NULL` (matches nothing) with no word.
 */
function kbAnyWordTsQuery(q: string): Prisma.Sql {
  const any = anyWordQuery(q);
  return any ? Prisma.sql`to_tsquery('simple', ${any})` : Prisma.sql`NULL::tsquery`;
}

/**
 * The fallback's tsquery: any of the words, through the 'english' configuration, so stop words
 * ("how", "the", "my") are dropped and the rest are stemmed, as prefixes ("splitting" →
 * `'split':*`, "grinders" → `'grinder':*`, matching the stored 'simple' words "split", "grinder").
 * `NULL` (matches nothing) with no word.
 */
function kbLooseTsQuery(q: string): Prisma.Sql {
  const any = anyWordQuery(q);
  return any ? Prisma.sql`to_tsquery('english', ${any})` : Prisma.sql`NULL::tsquery`;
}

/** Match markers ts_headline puts around hits: private-use characters no article contains; stripped. */
const MARK_START = '\uE000';
const MARK_STOP = '\uE001';
/** ts_headline options: one short fragment around the best match, marked with MARK_START/STOP. */
const HEADLINE = `StartSel=${MARK_START}, StopSel=${MARK_STOP}, MaxWords=30, MinWords=12, ShortWord=2, MaxFragments=1`;
/** Characters of the chunk's start and end sent back to tell whether the fragment reaches them. */
const EDGE = 80;
/** A snippet's length, "…" included. */
const SNIPPET_MAX = 200;
/**
 * Matching chunks kept before grouping per article: the best-ranked ones (bounded work on a big
 * knowledge base). The GIN index still finds the matches (bitmap scan); ranking them is a top-N sort.
 */
const CANDIDATES = 1000;

type Row = {
  title: string;
  slug: string;
  category_name: string;
  category_slug: string;
  snippet: string | null;
  text_start: string | null;
  text_end: string | null;
};

const collapse = (text: string) => text.replace(/\s+/g, ' ').trim();
/** A list number at the start, or after a sentence ends ("hopper. 2. Turn" → "hopper. Turn"). */
const LIST_NUMBER = /(^|[.!?:;]\s)\d{1,3}[.)]\s+/g;
const EDGE_QUOTES = /^["'“”‘’`]+|["'“”‘’`]+$/g;

/**
 * A search hit's snippet, plain text: the ts_headline fragment without its markers, whitespace
 * collapsed, list numbers dropped, stray quotes at its ends removed, "…" where it starts or ends
 * inside the chunk, at most SNIPPET_MAX characters. `textStart` / `textEnd` are the chunk's first
 * and last EDGE characters. Never HTML: the page shows it with textContent.
 */
export function cleanSnippet(headline: string, textStart: string, textEnd: string): string {
  const fragment = collapse(headline.replaceAll(MARK_START, '').replaceAll(MARK_STOP, ''));
  if (!fragment) return '';
  const head = collapse(textStart);
  const tail = collapse(textEnd);
  const probe = Math.min(24, fragment.length);
  const fromStart = head.startsWith(fragment.slice(0, probe));
  let toEnd = tail.endsWith(fragment.slice(-probe));
  let text = collapse(fragment.replace(LIST_NUMBER, '$1').replace(EDGE_QUOTES, ''));
  const room = SNIPPET_MAX - (fromStart ? 0 : 1) - 1;
  if (text.length > room + (toEnd ? 1 : 0)) {
    const at = text.lastIndexOf(' ', room);
    text = text.slice(0, at > room / 2 ? at : room).replace(/[\s,;:.-]+$/, '');
    toEnd = false;
  }
  return `${fromStart ? '' : '…'}${text}${toEnd ? '' : '…'}`;
}

/**
 * The public help-center search: PUBLISHED articles only (snippets are never shown publicly),
 * one hit per article (its best chunk, or its summary), best first. ONE query. `query` is what the
 * visitor typed (trimmed, 2–120 characters, checked by the route); `limit` 1–20.
 *
 * What matches, in the one statement:
 *   1. every word (`kbTsQuery`) in one chunk, or in an article's first chunk + its summary
 *      (`KB_SUMMARY_VECTOR`; the snippet is then made from the summary), ranked by `ts_rank_cd`;
 *   2. only when 1 found nothing: ANY of the words, stemmed (`kbLooseTsQuery`), in the same places,
 *      ranked by `ts_rank` (more of the words and title hits first). Its scans are skipped when 1
 *      found something (`NOT EXISTS`, worked out once).
 */
export async function searchKb(db: PrismaClient, query: string, limit: number): Promise<KbSearchHit[]> {
  const q = query.trim().slice(0, 120);
  if (q.length < 2) return [];
  const take = Math.min(20, Math.max(1, Math.floor(limit)));
  const tsq = kbTsQuery(q);
  const anyWord = kbAnyWordTsQuery(q);
  const loose = kbLooseTsQuery(q);
  // The first chunk with the summary: `f` is that chunk, `a` its (published) article.
  const withSummary = Prisma.sql`(f."search_vec" || ${KB_SUMMARY_VECTOR})`;
  const rows = await db.$queryRaw<Row[]>`
    WITH strict AS (
      (SELECT c."article_id", c."text", ts_rank_cd(${KB_SEARCH_VECTOR}, ${tsq}) AS rank
      FROM "kb_chunks" c
      WHERE c."article_id" IS NOT NULL AND ${KB_SEARCH_VECTOR} @@ ${tsq}
      ORDER BY rank DESC, c."id" DESC
      LIMIT ${CANDIDATES})
      UNION ALL
      (SELECT a."id", a."excerpt", ts_rank_cd(${withSummary}, ${tsq}) AS rank
      FROM "kb_articles" a
      JOIN "kb_chunks" f ON f."article_id" = a."id" AND f."position" = 0
      WHERE a."status" = 'published' AND ${KB_SUMMARY_VECTOR} @@ ${anyWord} AND ${withSummary} @@ ${tsq}
      ORDER BY rank DESC, a."id" DESC
      LIMIT ${CANDIDATES})
    ),
    loose AS (
      (SELECT c."article_id", c."text", ts_rank(${KB_SEARCH_VECTOR}, ${loose}) AS rank
      FROM "kb_chunks" c
      WHERE NOT EXISTS (SELECT 1 FROM strict) AND c."article_id" IS NOT NULL AND ${KB_SEARCH_VECTOR} @@ ${loose}
      ORDER BY rank DESC, c."id" DESC
      LIMIT ${CANDIDATES})
      UNION ALL
      (SELECT a."id", a."excerpt", ts_rank(${withSummary}, ${loose}) AS rank
      FROM "kb_articles" a
      JOIN "kb_chunks" f ON f."article_id" = a."id" AND f."position" = 0
      WHERE NOT EXISTS (SELECT 1 FROM strict) AND a."status" = 'published' AND ${KB_SUMMARY_VECTOR} @@ ${loose}
      ORDER BY rank DESC, a."id" DESC
      LIMIT ${CANDIDATES})
    ),
    matched AS (
      SELECT s."article_id", s."text", s.rank, false AS loose FROM strict s
      UNION ALL
      SELECT l."article_id", l."text", l.rank, true AS loose FROM loose l
    ),
    best AS (
      SELECT DISTINCT ON (m."article_id") m."article_id", m."text", m.rank, m.loose
      FROM matched m
      ORDER BY m."article_id", m.rank DESC
    ),
    top AS (
      SELECT a."id", a."title", a."slug", k."name" AS category_name, k."slug" AS category_slug, b."text", b.rank, b.loose
      FROM best b
      JOIN "kb_articles" a ON a."id" = b."article_id" AND a."status" = 'published'
      JOIN "kb_categories" k ON k."id" = a."category_id"
      ORDER BY b.rank DESC, a."id" DESC
      LIMIT ${take}
    )
    SELECT t."title", t."slug", t.category_name, t.category_slug,
      ts_headline('simple', t."text", CASE WHEN t.loose THEN ${loose} ELSE ${tsq} END, ${HEADLINE}) AS snippet,
      left(t."text", ${EDGE}) AS text_start, right(t."text", ${EDGE}) AS text_end
    FROM top t
    ORDER BY t.rank DESC, t."id" DESC`;
  return rows.map(row => ({
    title: row.title,
    slug: row.slug,
    category: {name: row.category_name, slug: row.category_slug},
    snippet: cleanSnippet(row.snippet ?? '', row.text_start ?? '', row.text_end ?? ''),
  }));
}
