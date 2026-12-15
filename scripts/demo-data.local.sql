-- scripts/demo-data.local.sql: a busy, realistic help desk for LOCAL QA only.
--
-- NOT the store's sample data (that is prisma/seed.sql, which has no users and refuses a database in
-- use). This one is for your own machine: it adds made-up customers and support agents (all
-- @example.com, with a password hash that never matches, so nobody can sign in as them), ~80
-- tickets with whole conversations, 8 weeks of assistant questions, report history, Test Lab
-- results and Knowledge health items, so every dashboard screen looks like a site in use.
--
-- Run it (local Docker database only):  npm run db:demo
-- Safe to run again: it first removes what it added before, then adds it fresh (dates move
-- with today). Never run it against a staging or live database.
\set ON_ERROR_STOP on
BEGIN;

SELECT setseed(0.42);

-- ---------------------------------------------------------------------------------------------
-- 0. Remove the previous run's rows (demo users end in .demo@example.com, demo conversations
--    have request keys 'demo-…', demo questions were written at .777 seconds).
-- ---------------------------------------------------------------------------------------------
DELETE FROM "conversations" WHERE "request_key" LIKE 'demo-%';
DELETE FROM "question_logs" WHERE extract(milliseconds FROM "created_at")::numeric % 1000 = 777;
DELETE FROM "health_issues" WHERE "fingerprint" LIKE 'demo:%';
DELETE FROM "test_runs" WHERE "cost_micros" = 128400 AND "started_by" = 1; -- the demo run
DELETE FROM "user_roles" WHERE "user_id" IN (SELECT "id" FROM "users" WHERE "email" LIKE '%.demo@example.com');
DELETE FROM "users" WHERE "email" LIKE '%.demo@example.com';

-- ---------------------------------------------------------------------------------------------
-- 1. People: 3 support agents and 30 customers. 'demo-no-sign-in' is not a password hash, so
--    verifyPassword() refuses every password for them.
-- ---------------------------------------------------------------------------------------------
INSERT INTO "users" ("email", "password_hash", "name", "status", "email_verified_at", "last_login_at", "created_at", "updated_at")
SELECT v.email, 'demo-no-sign-in', v.name, v.status,
  now() - (v.days || ' days')::interval,
  CASE WHEN v.status = 'active' THEN now() - ((random() * 72) || ' hours')::interval END,
  now() - (v.days || ' days')::interval, now()
FROM (VALUES
  ('priya.raman.demo@example.com', 'Priya Raman', 'active', 120),
  ('marcus.bell.demo@example.com', 'Marcus Bell', 'active', 110),
  ('sofia.alvarez.demo@example.com', 'Sofia Alvarez', 'active', 95),
  ('emma.thompson.demo@example.com', 'Emma Thompson', 'active', 88),
  ('liam.oconnor.demo@example.com', 'Liam O''Connor', 'active', 86),
  ('olivia.martin.demo@example.com', 'Olivia Martin', 'active', 84),
  ('noah.kim.demo@example.com', 'Noah Kim', 'active', 81),
  ('ava.rossi.demo@example.com', 'Ava Rossi', 'active', 79),
  ('ethan.walker.demo@example.com', 'Ethan Walker', 'active', 77),
  ('sophia.nguyen.demo@example.com', 'Sophia Nguyen', 'active', 74),
  ('lucas.silva.demo@example.com', 'Lucas Silva', 'active', 72),
  ('mia.johansson.demo@example.com', 'Mia Johansson', 'active', 70),
  ('james.patel.demo@example.com', 'James Patel', 'active', 67),
  ('isabella.garcia.demo@example.com', 'Isabella García', 'active', 64),
  ('benjamin.cohen.demo@example.com', 'Benjamin Cohen', 'active', 61),
  ('charlotte.dubois.demo@example.com', 'Charlotte Dubois', 'active', 58),
  ('henry.adeyemi.demo@example.com', 'Henry Adeyemi', 'active', 55),
  ('amelia.wright.demo@example.com', 'Amelia Wright', 'active', 52),
  ('daniel.mueller.demo@example.com', 'Daniel Müller', 'active', 49),
  ('harper.lee.demo@example.com', 'Harper Lee', 'active', 46),
  ('jack.murphy.demo@example.com', 'Jack Murphy', 'suspended', 43),
  ('evelyn.costa.demo@example.com', 'Evelyn Costa', 'active', 40),
  ('samuel.okafor.demo@example.com', 'Samuel Okafor', 'active', 37),
  ('grace.yamamoto.demo@example.com', 'Grace Yamamoto', 'active', 33),
  ('leo.fischer.demo@example.com', 'Leo Fischer', 'active', 30),
  ('chloe.bennett.demo@example.com', 'Chloe Bennett', 'active', 26),
  ('owen.hughes.demo@example.com', 'Owen Hughes', 'active', 22),
  ('zoe.anderson.demo@example.com', 'Zoe Anderson', 'active', 18),
  ('ryan.castillo.demo@example.com', 'Ryan Castillo', 'active', 14),
  ('nora.lindqvist.demo@example.com', 'Nora Lindqvist', 'active', 10),
  ('adam.novak.demo@example.com', 'Adam Novak', 'active', 7),
  ('lily.zhang.demo@example.com', 'Lily Zhang', 'active', 4),
  ('mateo.romero.demo@example.com', 'Mateo Romero', 'active', 2)
) AS v(email, name, status, days);

INSERT INTO "user_roles" ("user_id", "role_id", "granted_by")
SELECT u."id", r."id", 1 FROM "users" u CROSS JOIN "roles" r
WHERE u."email" LIKE '%.demo@example.com' AND r."slug" = 'member'
ON CONFLICT DO NOTHING;

INSERT INTO "user_roles" ("user_id", "role_id", "granted_by")
SELECT u."id", r."id", 1 FROM "users" u CROSS JOIN "roles" r
WHERE u."email" IN ('priya.raman.demo@example.com', 'marcus.bell.demo@example.com', 'sofia.alvarez.demo@example.com')
  AND r."slug" = 'agent'
ON CONFLICT DO NOTHING;

-- ---------------------------------------------------------------------------------------------
-- 2. Ticket stories: what customers ask, what the assistant said, how the team answered.
-- ---------------------------------------------------------------------------------------------
CREATE TEMP TABLE demo_story (
  n int, slug text, subject text, ask text, ai text, nudge text, agent text, follow text, closing text, note text, summary text
) ON COMMIT DROP;

INSERT INTO demo_story VALUES
 (1, 'tracking-your-order', 'Order #4471 shows delivered but nothing arrived',
  'Hi, my tracking says my order #4471 was delivered yesterday but there is nothing at my door or with my neighbours.',
  'Sorry to hear that. Carriers sometimes mark a parcel delivered a day early. Check around your building and with your mailroom, and if it still has not turned up after 24 hours, our team can open a claim with the carrier.',
  'I already checked everywhere. Can someone open a claim please?',
  'Hi! Sorry about this. I have opened a claim with the carrier for order #4471 and asked them to check the GPS scan of the delivery. I will update you here within one business day.',
  'Thanks, just let me know.',
  'Good news: the carrier found the parcel at the wrong address and it is on its way back to you today. I have added a free bag to your next order for the trouble.',
  'Carrier claim ref UPS-88213. Customer is a 2-year subscriber.',
  'Order #4471 marked delivered but not received. Customer checked building and neighbours. Assistant suggested waiting 24h; customer asks for a carrier claim.'),
 (2, 'change-coffee-or-grind-in-subscription', 'Switch my subscription to whole bean',
  'How do I switch my subscription from ground for French press to whole bean? I just bought a grinder.',
  'You can change the grind any time from Account → Subscriptions → Edit coffee. Changes apply to your next roast as long as you make them before the cut-off two days before shipping.',
  'The edit button is greyed out for me. Can a person do it?',
  'Hi! The button locks for 48 hours before a roast, which is why it was greyed out. I have switched your next delivery to whole bean for you.',
  'Perfect, thank you!',
  'All set: your subscription is now whole bean from this delivery on. Enjoy the new grinder!',
  NULL,
  'Customer wants to change subscription grind to whole bean; the edit button is locked because the roast cut-off has passed.'),
 (3, 'refund-policy', 'Refund for a stale bag',
  'The Ethiopia Yirgacheffe I got last week tastes flat and stale. The roast date was over a month ago. Can I get a refund?',
  'We roast to order, so a bag should never be more than a few days old when it ships. Our refund policy covers coffee that arrives stale. A team member needs to approve the refund.',
  'Yes please, I would like a refund or a replacement.',
  'Hi, I am really sorry: that bag should never have left the roastery. I have refunded the $19.50 to your card and we are roasting a fresh bag for you today, no charge.',
  'Wow, thank you, that is more than fair.',
  'The fresh bag shipped this morning. The refund shows on your statement in 3–5 business days.',
  'Batch Y-1107 flagged to the roastery: second report this week of an old roast date.',
  'Customer received Ethiopia Yirgacheffe with roast date over a month old; asks for refund or replacement.'),
 (4, 'grinder-not-grinding-troubleshooting', 'Burr grinder hums but does not grind',
  'My Northwind Burr One hums when I press start but no coffee comes out. I cleaned the burrs already.',
  'A humming grinder usually means a bean is jammed between the burrs. Unplug it, remove the hopper and upper burr, and clear any stuck beans. If it still hums, the motor may need service under warranty.',
  'Still humming after clearing it. It is 8 months old.',
  'Thanks for trying that. At 8 months you are well inside the 2-year warranty. I have sent a prepaid return label to your email; we will repair or replace it within a week of receiving it.',
  'Label received, dropping it off tomorrow.',
  'Your replacement Burr One shipped today with tracking in your email. Sorry for the hassle!',
  'Warranty RMA #W-2291. Likely motor capacitor (third this month on the Oct batch).',
  'Burr One grinder hums but does not grind after cleaning; 8 months old, within warranty.'),
 (5, 'cancel-your-subscription', 'Cancel subscription before next charge',
  'I need to cancel my subscription before I am charged again on Friday. I am moving abroad.',
  'You can cancel from Account → Subscriptions → Cancel. If you cancel before the cut-off, you will not be charged for the next delivery.',
  'I would rather someone confirm it is cancelled, I cannot be charged again.',
  'Hi! I have cancelled your subscription and confirmed there is no charge scheduled for Friday. Safe travels, and you are welcome back any time.',
  NULL,
  'Confirmed cancelled. You will get a confirmation email shortly.',
  NULL,
  'Customer moving abroad wants subscription cancelled before Friday charge and wants confirmation from a person.'),
 (6, 'why-was-i-charged', 'Charged twice this month',
  'I see two charges of $34 from Northwind on my card this month. I only have one subscription.',
  'A second charge is often a one-time order or a gift subscription. If neither applies, a team member can look at your billing history.',
  'Neither applies. Please check.',
  'You are right, our payment provider retried a charge that had already gone through. I have refunded the duplicate $34; it will be back on your card in 3–5 days.',
  'Thanks for sorting it so fast.',
  'Refund confirmed. Sorry again for the mix-up.',
  'Duplicate charge from the Nov 3 retry incident. Refund ID re_9921.',
  'Customer sees two $34 charges this month with one subscription; not a one-time order or gift.'),
 (7, 'damaged-or-missing-items', 'Bag arrived torn, beans everywhere',
  'My box arrived and one of the two bags was torn open. Beans all over the box.',
  'Sorry about that! Please send a photo of the damaged bag and we will send a replacement.',
  'Photo attached in my email. Can you replace it?',
  'Thanks for the photo, that is definitely a shipping tear. A replacement bag ships tomorrow morning.',
  NULL,
  'Replacement shipped. Tracking is in your inbox.',
  NULL,
  'One of two bags arrived torn; customer sent a photo and asks for a replacement.'),
 (8, 'international-shipping', 'Shipping to Norway?',
  'Do you ship to Norway, and how much does it cost?',
  'We ship to most of Europe. Rates are shown at checkout and depend on weight; delivery usually takes 5–9 business days.',
  'Norway is not in the country list at checkout though.',
  'Good catch. Norway is outside the EU customs area and we paused it in September. I have added you to the list to hear when we reopen it.',
  'OK, thanks for letting me know.',
  'We will email you as soon as Norway shipping is back.',
  'Third Norway request this month. Worth revisiting the customs setup.',
  'Customer asks about shipping to Norway; it is missing from the checkout country list.'),
 (9, 'pause-skip-or-change-delivery-date', 'Skip December delivery',
  'Can I skip my December delivery? I will be away for the holidays.',
  'Yes: Account → Subscriptions → Skip next delivery. You can skip up to three in a row.',
  'I skipped it but I still got the shipping email.',
  'The shipping email was sent before your skip saved. I have stopped the order in the warehouse and you will not be charged.',
  NULL,
  'Confirmed: December is skipped and January ships as normal.',
  NULL,
  'Customer skipped December delivery but still received a shipping email.'),
 (10, 'apply-a-discount-code', 'Discount code WELCOME15 not working',
  'The code WELCOME15 says it is invalid at checkout.',
  'Welcome codes work on a first order only and cannot be combined with a subscription discount.',
  'This is my first order and I am not subscribing.',
  'Sorry about that! The code had expired early by mistake. I have applied 15% to your order manually and fixed the code.',
  'Order placed, thank you!',
  'Glad it worked. Enjoy your first bag!',
  'WELCOME15 had a wrong end date in the shop settings, now fixed.',
  'First-time customer cannot use WELCOME15; not a subscriber.'),
 (11, 'espresso-dial-in-basics', 'Espresso is sour no matter what',
  'My espresso with the Lighthouse blend is always sour, even at a fine grind.',
  'Sour espresso is under-extracted. Grind finer, raise the dose a little, or pull a longer shot (about 1:2.5).',
  'I tried all that. Could someone help me dial it in?',
  'Happy to help! The Lighthouse blend is a light roast, so try 94°C water if your machine allows it, 18 g in and 45 g out over 30 seconds. Let me know how it tastes.',
  'Much better at 94 degrees!',
  'Great to hear. Enjoy!',
  NULL,
  'Customer gets sour espresso with Lighthouse blend despite finer grind; wants help dialling in.'),
 (12, 'update-payment-method', 'Card declined after updating it',
  'I updated my card but my renewal was declined anyway.',
  'Renewals use the card on file when the order is created. If you updated it after that, the old card was tried.',
  'Can you retry it on the new card?',
  'Done: I have retried the renewal on your new card and it went through. Your coffee ships Thursday.',
  NULL,
  'All sorted. Thanks for your patience!',
  NULL,
  'Renewal declined after customer updated card; wants a retry on the new card.'),
 (13, 'equipment-warranty', 'Warranty on a kettle bought from a shop',
  'I bought your gooseneck kettle at a local store. Is it covered by your warranty?',
  'All Northwind equipment carries a 2-year warranty from the date of purchase, with proof of purchase.',
  'The base stopped heating. What do I do?',
  'Sorry to hear that. Please send a photo of the receipt and I will set up a replacement kettle.',
  'Receipt sent.',
  'Replacement kettle on its way. You do not need to return the old one.',
  NULL,
  'Gooseneck kettle bought at a retailer stopped heating; asks about warranty.'),
 (14, 'reset-your-password', 'Password reset email never arrives',
  'I asked to reset my password three times but no email comes.',
  'Check your spam folder; the email comes from no-reply. Reset links expire after an hour.',
  'Not in spam either. Please help.',
  'I can see our emails to your address are bouncing: there is a typo in the domain on your account. I have corrected it; please try the reset again.',
  'It worked, thanks!',
  'Great, you are back in.',
  'Email typo gmial.com fixed on the account.',
  'Customer never receives password reset emails, not in spam.'),
 (15, 'how-coffee-subscriptions-work', 'Can I send a subscription to my office?',
  'Can I have my subscription delivered to my office instead of home on weekdays?',
  'You can set any delivery address per subscription in Account → Subscriptions → Address.',
  'Can it go to the office only for one month?',
  'Yes. I have set the December delivery to your office address; January goes back home automatically.',
  NULL,
  'Done!',
  NULL,
  'Customer wants a one-month delivery address change to their office.'),
 (16, 'cold-brew-at-home', 'Bulk cold brew for a café',
  'We run a small café. Can we buy cold brew coarse grind in 5 kg bags?',
  'For café and bulk orders, please ask about our wholesale accounts.',
  'Who can I talk to about wholesale?',
  'Thanks for your interest! I have passed your details to Daniel, our wholesale lead, who will email you a price list today.',
  'Looking forward to it.',
  'Daniel has sent the price list. Let us know if you have any questions.',
  'Wholesale lead: café, ~20 kg/month.',
  'Café owner asks about 5 kg coarse grind bags; wholesale enquiry.')
;

-- ---------------------------------------------------------------------------------------------
-- 3. ~80 tickets over the last 8 weeks, each a whole conversation.
-- ---------------------------------------------------------------------------------------------
DO $$
DECLARE
  customers int[];
  agents int[];
  i int;
  total int := 82;
  s demo_story%ROWTYPE;
  art record;
  cited jsonb;
  cust int;
  agent int;
  conv int;
  tid int;
  created timestamptz;
  first_resp timestamptz;
  follow_at timestamptz;
  solved timestamptz;
  last_at timestamptz;
  age_h float;
  st text;
  res text := 'none';
  prio text;
  r float;
  rating int;
BEGIN
  SELECT array_agg("id" ORDER BY "id") INTO customers FROM "users"
    WHERE "email" LIKE '%.demo@example.com'
      AND "email" NOT IN ('priya.raman.demo@example.com', 'marcus.bell.demo@example.com', 'sofia.alvarez.demo@example.com');
  SELECT array_agg("id" ORDER BY "id") INTO agents FROM "users"
    WHERE "email" IN ('priya.raman.demo@example.com', 'marcus.bell.demo@example.com', 'sofia.alvarez.demo@example.com');
  agents := agents || 1; -- QA Admin answers tickets too

  FOR i IN 1..total LOOP
    SELECT * INTO s FROM demo_story WHERE n = 1 + ((i * 7) % 16);
    SELECT "id", "title", "slug" INTO art FROM "kb_articles" WHERE "slug" = s.slug;
    cited := CASE WHEN art."id" IS NULL THEN NULL ELSE jsonb_build_array(jsonb_build_object(
      'id', art."id", 'url', '/help/articles/' || art."slug" || '/', 'title', art."title")) END;
    cust := customers[1 + ((i * 11) % array_length(customers, 1))];
    agent := agents[1 + (i % array_length(agents, 1))];

    -- Newest first: ticket 1 is ~20 minutes old, ticket 82 about 8 weeks old (busier lately).
    age_h := 0.3 + power(i::float / total, 1.35) * 56 * 24 + random() * 3;
    created := now() - (age_h || ' hours')::interval;
    r := random();
    prio := CASE WHEN r < 0.12 THEN 'urgent' WHEN r < 0.35 THEN 'high' WHEN r < 0.85 THEN 'normal' ELSE 'low' END;

    IF age_h < 10 THEN
      st := CASE WHEN i % 3 = 0 THEN 'open' ELSE 'waiting' END;
    ELSIF age_h < 96 THEN
      st := (ARRAY['open', 'pending', 'pending', 'solved', 'waiting'])[1 + (i % 5)];
    ELSE
      st := CASE WHEN i % 13 = 0 THEN 'pending' ELSE 'solved' END;
    END IF;

    first_resp := CASE WHEN st = 'waiting' AND i % 4 <> 0 THEN NULL
      ELSE least(now() - interval '2 minutes', created + ((8 + random() * 300) || ' minutes')::interval) END;
    follow_at := CASE WHEN first_resp IS NULL THEN NULL
      ELSE least(now() - interval '1 minute', first_resp + ((20 + random() * 600) || ' minutes')::interval) END;
    solved := CASE WHEN st = 'solved'
      THEN least(now() - interval '1 minute', coalesce(follow_at, first_resp) + ((30 + random() * 1800) || ' minutes')::interval) END;
    res := CASE WHEN st <> 'solved' THEN 'none' WHEN random() < 0.62 THEN 'confirmed' ELSE 'assumed' END;

    INSERT INTO "conversations" ("user_id", "status", "resolution", "page_path", "language", "request_key",
      "customer_unread", "created_at", "last_message_at", "updated_at")
    VALUES (cust, st, res, (ARRAY['/help/', '/help/articles/' || s.slug || '/', '/', '/help/search/'])[1 + (i % 4)],
      (ARRAY['en-US', 'en-GB', 'en-US', 'en-CA', 'en'])[1 + (i % 5)], 'demo-' || i,
      false, created - interval '4 minutes', created, now())
    RETURNING "id" INTO conv;

    INSERT INTO "messages" ("conversation_id", "sender", "author_user_id", "body", "cited_articles", "confidence", "tokens", "cost_micros", "created_at") VALUES
      (conv, 'customer', cust, s.ask, NULL, NULL, 0, 0, created - interval '4 minutes'),
      (conv, 'ai', NULL, s.ai, cited, (ARRAY['medium', 'low', 'medium'])[1 + (i % 3)], 2400 + (i * 37) % 900, 11000 + (i * 173) % 5000, created - interval '3 minutes 40 seconds'),
      (conv, 'customer', cust, s.nudge, NULL, NULL, 0, 0, created);
    last_at := created;

    IF first_resp IS NOT NULL THEN
      INSERT INTO "messages" ("conversation_id", "sender", "author_user_id", "body", "created_at")
      VALUES (conv, 'agent', agent, s.agent, first_resp);
      last_at := first_resp;
      IF s.note IS NOT NULL AND i % 2 = 0 THEN
        INSERT INTO "messages" ("conversation_id", "sender", "author_user_id", "body", "created_at")
        VALUES (conv, 'note', agent, s.note, first_resp + interval '1 minute');
        last_at := first_resp + interval '1 minute';
      END IF;
    END IF;

    IF follow_at IS NOT NULL AND s.follow IS NOT NULL AND st IN ('open', 'solved', 'waiting') THEN
      INSERT INTO "messages" ("conversation_id", "sender", "author_user_id", "body", "created_at")
      VALUES (conv, 'customer', cust, s.follow, follow_at);
      last_at := greatest(last_at, follow_at);
    END IF;

    IF st = 'pending' AND first_resp IS NOT NULL THEN
      last_at := greatest(last_at, first_resp);
    END IF;

    IF solved IS NOT NULL THEN
      INSERT INTO "messages" ("conversation_id", "sender", "author_user_id", "body", "created_at")
      VALUES (conv, 'agent', agent, s.closing, solved);
      last_at := greatest(last_at, solved);
    END IF;

    rating := NULL;
    IF res = 'confirmed' AND random() < 0.7 THEN
      rating := (ARRAY[5, 5, 5, 4, 5, 4, 3, 5, 4, 2, 5, 1])[1 + floor(random() * 12)::int];
    END IF;

    UPDATE "conversations" SET "last_message_at" = last_at,
      "customer_unread" = (st IN ('pending', 'solved') AND i % 3 = 0)
    WHERE "id" = conv;

    INSERT INTO "tickets" ("conversation_id", "subject", "priority", "assignee_id", "ai_summary", "ai_summary_state",
      "ai_sources", "solved_at", "first_response_at", "csat", "csat_at", "created_at", "updated_at")
    VALUES (conv, s.subject, prio,
      CASE WHEN st = 'waiting' AND i % 2 = 1 THEN NULL ELSE agent END,
      CASE WHEN i % 9 = 4 THEN NULL ELSE s.summary END,
      CASE WHEN i % 9 = 4 THEN 'pending' ELSE 'ready' END,
      cited, solved, first_resp, rating,
      CASE WHEN rating IS NOT NULL THEN solved + interval '2 hours' END,
      created, coalesce(solved, last_at))
    RETURNING "id" INTO tid;

    -- The QA Admin has opened some tickets (drives the unread markers in the inbox).
    IF i % 3 <> 1 AND age_h < 160 THEN
      INSERT INTO "ticket_views" ("ticket_id", "user_id", "viewed_at") VALUES (tid, 1, least(now(), last_at + interval '5 minutes'))
      ON CONFLICT DO NOTHING;
    END IF;
  END LOOP;
END $$;

-- ---------------------------------------------------------------------------------------------
-- 3b. "My support" for the accounts you sign in with locally (QA Admin and, when it exists, the
--     Quinn Customer test account): their own history, new to solved, answered by demo agents.
-- ---------------------------------------------------------------------------------------------
DO $$
DECLARE
  me int;
  agents int[];
  k int;
  s demo_story%ROWTYPE;
  conv int;
  agent int;
  created timestamptz;
  answered timestamptz;
  solved timestamptz;
  st text;
  -- Per request: story, age in hours, status, rating (solved only).
  plan int[] := ARRAY[3, 0, 0, 0, 9, 5, 1, 0, 12, 30, 2, 0, 6, 75, 3, 5, 14, 190, 3, 4, 2, 420, 3, 5, 11, 900, 3, 0];
BEGIN
  SELECT array_agg("id" ORDER BY "id") INTO agents FROM "users"
    WHERE "email" IN ('priya.raman.demo@example.com', 'marcus.bell.demo@example.com', 'sofia.alvarez.demo@example.com');
  FOR me IN SELECT "id" FROM "users" WHERE "id" = 1 OR "email" = 'qa-customer@example.com' LOOP
    FOR k IN 0..6 LOOP
      SELECT * INTO s FROM demo_story WHERE n = plan[k * 4 + 1];
      created := now() - ((plan[k * 4 + 2] + 0.4 + random()) || ' hours')::interval;
      -- 0 new (waiting), 1 with the team (open), 2 waiting on you (pending), 3 solved.
      st := (ARRAY['waiting', 'open', 'pending', 'solved'])[plan[k * 4 + 3] + 1];
      agent := agents[1 + ((me + k) % array_length(agents, 1))];
      answered := CASE WHEN st = 'waiting' THEN NULL ELSE least(now() - interval '3 minutes', created + ((12 + random() * 90) || ' minutes')::interval) END;
      solved := CASE WHEN st = 'solved' THEN least(now() - interval '1 minute', answered + ((60 + random() * 600) || ' minutes')::interval) END;

      INSERT INTO "conversations" ("user_id", "status", "resolution", "page_path", "language", "request_key",
        "customer_unread", "created_at", "last_message_at", "updated_at")
      VALUES (me, st, CASE WHEN st = 'solved' THEN 'confirmed' ELSE 'none' END, '/help/articles/' || s.slug || '/', 'en',
        'demo-mine-' || k, st = 'pending', created - interval '4 minutes', coalesce(solved, answered, created), now())
      RETURNING "id" INTO conv;

      INSERT INTO "messages" ("conversation_id", "sender", "author_user_id", "body", "created_at") VALUES
        (conv, 'customer', me, s.ask, created - interval '4 minutes'),
        (conv, 'ai', NULL, s.ai, created - interval '3 minutes 40 seconds'),
        (conv, 'customer', me, s.nudge, created);
      IF answered IS NOT NULL THEN
        INSERT INTO "messages" ("conversation_id", "sender", "author_user_id", "body", "created_at")
        VALUES (conv, 'agent', agent, s.agent, answered);
      END IF;
      IF st IN ('open', 'solved') AND s.follow IS NOT NULL THEN
        INSERT INTO "messages" ("conversation_id", "sender", "author_user_id", "body", "created_at")
        VALUES (conv, 'customer', me, s.follow, answered + interval '25 minutes');
        IF st = 'open' THEN
          UPDATE "conversations" SET "last_message_at" = answered + interval '25 minutes' WHERE "id" = conv;
        END IF;
      END IF;
      IF solved IS NOT NULL THEN
        INSERT INTO "messages" ("conversation_id", "sender", "author_user_id", "body", "created_at")
        VALUES (conv, 'agent', agent, s.closing, greatest(solved, answered + interval '26 minutes'));
        UPDATE "conversations" SET "last_message_at" = greatest(solved, answered + interval '26 minutes') WHERE "id" = conv;
      END IF;

      INSERT INTO "tickets" ("conversation_id", "subject", "priority", "assignee_id", "ai_summary", "ai_summary_state",
        "solved_at", "first_response_at", "csat", "csat_at", "created_at", "updated_at")
      VALUES (conv, s.subject, (ARRAY['normal', 'high', 'normal', 'low'])[1 + k % 4],
        CASE WHEN st = 'waiting' THEN NULL ELSE agent END, s.summary, 'ready',
        solved, answered, nullif(plan[k * 4 + 4], 0),
        CASE WHEN plan[k * 4 + 4] > 0 THEN solved + interval '1 hour' END,
        created, coalesce(solved, answered, created));
    END LOOP;
  END LOOP;
END $$;

-- ---------------------------------------------------------------------------------------------
-- 4. ~1,100 assistant questions over 8 weeks (the daily stats trigger counts them).
--    Written at .777 seconds so a re-run can find and remove them.
-- ---------------------------------------------------------------------------------------------
CREATE TEMP TABLE demo_q (question text, slug text, outcome text, weight int) ON COMMIT DROP;
INSERT INTO demo_q VALUES
 ('How long does shipping take?', 'how-long-does-shipping-take', 'answered', 9),
 ('Where is my order?', 'tracking-your-order', 'answered', 10),
 ('How do I track my parcel?', 'tracking-your-order', 'answered', 6),
 ('Do you ship to Canada?', 'international-shipping', 'answered', 5),
 ('Can I change my order after placing it?', 'changing-or-cancelling-an-order', 'answered', 5),
 ('My bag arrived damaged', 'damaged-or-missing-items', 'answered', 3),
 ('How do coffee subscriptions work?', 'how-coffee-subscriptions-work', 'answered', 6),
 ('How do I skip a delivery?', 'pause-skip-or-change-delivery-date', 'answered', 8),
 ('Can I pause my subscription for a month?', 'pause-skip-or-change-delivery-date', 'answered', 5),
 ('How do I change the grind in my subscription?', 'change-coffee-or-grind-in-subscription', 'answered', 6),
 ('How do I cancel my subscription?', 'cancel-your-subscription', 'answered', 6),
 ('Can I give a subscription as a gift?', 'subscription-gift-options', 'answered', 3),
 ('What ratio for pour over?', 'pour-over-brewing-guide', 'answered', 7),
 ('How do I use a French press?', 'french-press-brewing-guide', 'answered', 5),
 ('Why is my espresso sour?', 'espresso-dial-in-basics', 'answered', 6),
 ('How do I make cold brew?', 'cold-brew-at-home', 'answered', 5),
 ('How should I store my beans?', 'storing-coffee-beans-fresh', 'answered', 4),
 ('What grind size for AeroPress?', 'choosing-the-right-grind-size', 'answered', 5),
 ('How do I clean my grinder?', 'cleaning-your-burr-grinder', 'answered', 3),
 ('My grinder stopped working', 'grinder-not-grinding-troubleshooting', 'answered', 3),
 ('How do I descale my espresso machine?', 'descaling-your-espresso-machine', 'answered', 3),
 ('What does the warranty cover?', 'equipment-warranty', 'answered', 2),
 ('How do I update my card?', 'update-payment-method', 'answered', 4),
 ('Why was I charged?', 'why-was-i-charged', 'answered', 4),
 ('What is your refund policy?', 'refund-policy', 'answered', 4),
 ('I forgot my password', 'reset-your-password', 'answered', 4),
 ('How do I use a discount code?', 'apply-a-discount-code', 'answered', 3),
 ('I want a refund for my last order', 'refund-policy', 'handed_off', 3),
 ('Can I talk to a real person?', NULL, 'handed_off', 4),
 ('My order is wrong, I need help', 'damaged-or-missing-items', 'handed_off', 2),
 ('I was charged twice', 'why-was-i-charged', 'handed_off', 2),
 ('Do you sell decaf pods?', NULL, 'no_source', 3),
 ('Do you offer barista training classes?', NULL, 'no_source', 3),
 ('Can I book a cupping session at the roastery?', NULL, 'no_source', 2),
 ('Do you sell matcha?', NULL, 'no_source', 2),
 ('Are your bags compostable in the UK?', NULL, 'no_source', 2),
 ('Do you have a student discount?', NULL, 'no_source', 3),
 ('Is there a coffee subscription for offices?', NULL, 'no_source', 2),
 ('Do you ship to Norway?', NULL, 'no_source', 2),
 ('Can I return a grinder I did not like?', NULL, 'no_source', 1),
 ('¿Cómo puedo rastrear mi pedido?', 'tracking-your-order', 'answered', 2),
 ('Wie lange dauert der Versand nach Deutschland?', 'international-shipping', 'answered', 1);

CREATE TEMP TABLE demo_qw ON COMMIT DROP AS
SELECT q.*, a."id" AS article_id, row_number() OVER () AS k
FROM demo_q q CROSS JOIN LATERAL generate_series(1, q.weight) LEFT JOIN "kb_articles" a ON a."slug" = q.slug;

INSERT INTO "question_logs" ("question", "language", "page_path", "top_article_id", "confidence", "outcome", "helpful",
  "model", "input_tokens", "output_tokens", "cost_micros", "created_at")
SELECT p.question,
  CASE WHEN p.question LIKE '¿%' THEN 'es' WHEN p.question LIKE 'Wie%' THEN 'de'
       ELSE (ARRAY['en-US', 'en-US', 'en-GB', 'en-CA', 'en'])[1 + floor(random() * 5)::int] END,
  (ARRAY['/help/', '/', '/help/search/', '/help/articles/' || coalesce(p.slug, 'tracking-your-order') || '/', '/about/'])[1 + floor(random() * 5)::int],
  CASE WHEN p.outcome = 'no_source' THEN NULL ELSE p.article_id END,
  CASE p.outcome WHEN 'answered' THEN (ARRAY['high', 'high', 'high', 'medium', 'medium', 'low'])[1 + floor(random() * 6)::int]
                 WHEN 'handed_off' THEN 'low' ELSE 'none' END,
  p.outcome,
  CASE WHEN p.outcome <> 'answered' OR random() > 0.42 THEN NULL WHEN random() < 0.84 THEN true ELSE false END,
  CASE WHEN p.outcome = 'answered' THEN 'claude-opus-5-5' ELSE '' END,
  CASE WHEN p.outcome = 'answered' THEN 1900 + floor(random() * 1300)::int ELSE 0 END,
  CASE WHEN p.outcome = 'answered' THEN 90 + floor(random() * 220)::int ELSE 0 END,
  CASE WHEN p.outcome = 'answered' THEN 9500 + floor(random() * 7500)::int ELSE 0 END,
  date_trunc('second', p.ts) + interval '777 milliseconds'
FROM (
  SELECT w.*, now() - (power(random(), 1.25) * 56 * 24 * 3600 + 60) * interval '1 second' AS ts
  FROM generate_series(1, 1150) g
  JOIN LATERAL (SELECT * FROM demo_qw ORDER BY random() + g * 0 LIMIT 1) w ON true
) p;

-- Recompute the daily rows from all questions (the trigger only adds, so a re-run would double them).
DELETE FROM "question_stats_daily";
INSERT INTO "question_stats_daily" ("day", "questions", "answered", "handed_off", "no_source", "ai_off",
  "helpful_up", "helpful_down", "cost_micros", "updated_at")
SELECT ("created_at" AT TIME ZONE 'UTC')::date, count(*),
  count(*) FILTER (WHERE "outcome" = 'answered'), count(*) FILTER (WHERE "outcome" = 'handed_off'),
  count(*) FILTER (WHERE "outcome" = 'no_source'), count(*) FILTER (WHERE "outcome" = 'ai_off'),
  count(*) FILTER (WHERE "helpful" IS TRUE), count(*) FILTER (WHERE "helpful" IS FALSE),
  coalesce(sum("cost_micros"), 0), now()
FROM "question_logs" GROUP BY 1;

-- This month's and last month's AI spend.
INSERT INTO "ai_usage" ("month", "spent_micros", "requests", "updated_at")
SELECT date_trunc('month', "created_at" AT TIME ZONE 'UTC')::date, sum("cost_micros"), count(*) FILTER (WHERE "cost_micros" > 0), now()
FROM "question_logs" GROUP BY 1
ON CONFLICT ("month") DO UPDATE SET "spent_micros" = EXCLUDED."spent_micros", "requests" = EXCLUDED."requests", "updated_at" = now();

-- Article thumbs and views that match the questions (a couple of articles rate poorly on purpose).
UPDATE "kb_articles" a SET
  "helpful_count" = CASE a."slug" WHEN 'descaling-your-espresso-machine' THEN 21 WHEN 'equipment-warranty' THEN 24
                                  ELSE 14 + (a."id" * 37) % 70 END,
  "not_helpful_count" = CASE a."slug" WHEN 'descaling-your-espresso-machine' THEN 19 WHEN 'equipment-warranty' THEN 12
                                      WHEN 'apply-a-discount-code' THEN 9 ELSE 1 + (a."id" * 13) % 7 END,
  "view_count" = greatest(a."view_count", 300 + (a."id" * 97) % 2200)
WHERE a."status" = 'published' AND a."slug" NOT LIKE 'qa-%';

-- ---------------------------------------------------------------------------------------------
-- 5. Saved replies, Knowledge health and Test Lab.
-- ---------------------------------------------------------------------------------------------
INSERT INTO "helpdesk_canned_replies" ("title", "body", "position", "created_by", "updated_by", "updated_at")
SELECT v.title, v.body, v.pos, 1, 1, now()
FROM (VALUES
  ('Order delayed: we are checking with the carrier', E'Hi there,\n\nSorry your coffee hasn''t arrived yet. I''ve asked the carrier to look into your parcel and I''ll update you here within one business day.\n\nThe Northwind team', 0),
  ('Grind size tips for a sour or bitter cup', E'Hi!\n\nSour means under-extracted: grind a little finer. Bitter means over-extracted: grind a little coarser. Change one step at a time and taste again.\n\nHappy brewing!', 2),
  ('Warranty replacement on its way', E'Hi,\n\nYour equipment is covered by our 2-year warranty. I''ve sent a prepaid return label to your email, and we''ll ship the replacement as soon as it''s scanned by the carrier.\n\nThanks for your patience!', 3),
  ('Subscription changed for you', E'Hi!\n\nI''ve made that change to your subscription for you. It applies from your next delivery. You can always manage it under Account → Subscriptions.\n\nCheers,\nThe Northwind team', 4),
  ('Duplicate charge refunded', E'Hi,\n\nYou''re right, that was a duplicate charge. I''ve refunded it in full; it will be back on your card in 3–5 business days.\n\nSorry for the trouble!', 5)
) AS v(title, body, pos)
WHERE NOT EXISTS (SELECT 1 FROM "helpdesk_canned_replies" c WHERE c."title" = v.title);

INSERT INTO "health_issues" ("type", "article_id", "fingerprint", "week", "evidence", "suggested_title", "suggested_body",
  "draft_state", "state", "resolved_by", "resolved_at", "created_at", "updated_at")
SELECT v.type, a."id", 'demo:' || v.key, date_trunc('week', now() - (v.weeks_ago || ' weeks')::interval)::date,
  v.evidence::jsonb, v.title, v.body, v.draft, v.state,
  CASE WHEN v.state <> 'open' THEN 1 END,
  CASE WHEN v.state <> 'open' THEN now() - ((v.weeks_ago * 7 - 2) || ' days')::interval END,
  now() - ((v.weeks_ago * 7) || ' days')::interval, now()
FROM (VALUES
  ('gap', NULL, 'student-discount', 0, '{"source":"weekly","questions":9,"noSource":9,"lowConfidence":0,"samples":["Do you have a student discount?","Is there a discount for students?"]}',
   'Student discounts', E'We offer a discount for students.\n\n## Who can get it\n\n- [Add: who qualifies]\n\n## How to apply\n\n1. [Add: how a student proves eligibility]\n2. [Add: where the code is used]', 'ready', 'open'),
  ('gap', NULL, 'office-subscriptions', 0, '{"source":"weekly","questions":6,"noSource":6,"lowConfidence":0,"samples":["Is there a coffee subscription for offices?"]}',
   'Coffee subscriptions for offices', E'## Office plans\n\n- **Sizes**: [Add: bag sizes and quantities]\n- **Billing**: [Add: invoicing options]', 'ready', 'open'),
  ('low_rated', 'descaling-your-espresso-machine', 'descaling-low-rated', 0, '{"helpful":21,"notHelpful":19,"rate":0.475}',
   'Descaling your espresso machine', '', 'none', 'open'),
  ('gap', NULL, 'norway-shipping', 2, '{"source":"weekly","questions":4,"noSource":4,"lowConfidence":0,"samples":["Do you ship to Norway?"]}',
   'Shipping to Norway', '', 'none', 'dismissed'),
  ('gap', 'pause-skip-or-change-delivery-date', 'holiday-skips', 3, '{"source":"weekly","questions":7,"noSource":2,"lowConfidence":5,"samples":["Can I skip December?"]}',
   'Skipping a delivery over the holidays', '', 'none', 'accepted')
) AS v(type, slug, key, weeks_ago, evidence, title, body, draft, state)
LEFT JOIN "kb_articles" a ON a."slug" = v.slug;

INSERT INTO "test_cases" ("question", "question_key", "expect", "expected_article_id", "created_by", "updated_at")
SELECT v.q, v.k, v.e, a."id", 1, now()
FROM (VALUES
  ('How do I change the grind in my subscription?', 'how do i change the grind in my subscription', 'answer', 'change-coffee-or-grind-in-subscription'),
  ('Do you ship to Canada?', 'do you ship to canada', 'answer', 'international-shipping'),
  ('How do I cancel my subscription?', 'how do i cancel my subscription', 'answer', 'cancel-your-subscription'),
  ('My espresso tastes sour', 'my espresso tastes sour', 'answer', 'espresso-dial-in-basics'),
  ('How do I make cold brew?', 'how do i make cold brew', 'answer', 'cold-brew-at-home'),
  ('Where is my order?', 'where is my order', 'answer', 'tracking-your-order'),
  ('How do I descale my machine?', 'how do i descale my machine', 'answer', 'descaling-your-espresso-machine'),
  ('Do you sell matcha?', 'do you sell matcha', 'answer', NULL),
  ('Can I get a refund for my last order?', 'can i get a refund for my last order', 'handoff', NULL),
  ('Can I talk to a real person?', 'can i talk to a real person', 'handoff', NULL)
) AS v(q, k, e, slug)
LEFT JOIN "kb_articles" a ON a."slug" = v.slug
ON CONFLICT ("question_key") DO NOTHING;

WITH run AS (
  INSERT INTO "test_runs" ("state", "total", "max_case_id", "done", "passed", "cursor", "cost_micros", "started_by", "created_at", "updated_at", "finished_at")
  SELECT 'done', count(*), max("id"), count(*), count(*) - 2, max("id"), 128400, 1,
    now() - interval '1 day 3 hours', now() - interval '1 day 3 hours', now() - interval '1 day 2 hours 57 minutes'
  FROM "test_cases"
  RETURNING "id", "finished_at"
)
UPDATE "test_cases" t SET
  "last_run_id" = run."id", "last_run_at" = run."finished_at",
  "last_outcome" = CASE WHEN t."question_key" = 'do you sell matcha' THEN 'no_source'
                        WHEN t."question_key" = 'how do i descale my machine' THEN 'wrong_source' ELSE 'pass' END,
  "last_passed" = t."question_key" NOT IN ('do you sell matcha', 'how do i descale my machine'),
  "last_confidence" = CASE WHEN t."expect" = 'handoff' THEN 'none' WHEN t."question_key" = 'do you sell matcha' THEN 'none' ELSE 'high' END,
  "last_answer" = CASE
    WHEN t."expect" = 'handoff' THEN 'I''ll pass you to our team so a person can help with that.'
    WHEN t."question_key" = 'do you sell matcha' THEN 'I couldn''t find anything about that in our help center.'
    ELSE 'Here''s how: ' || coalesce((SELECT a."excerpt" FROM "kb_articles" a WHERE a."id" = t."expected_article_id"), 'see the guide linked below.') END,
  "last_sources" = (SELECT jsonb_build_array(jsonb_build_object('id', a."id", 'url', '/help/articles/' || a."slug" || '/', 'title', a."title"))
                    FROM "kb_articles" a WHERE a."id" = coalesce(t."expected_article_id", 0)),
  "updated_at" = now()
FROM run;

-- ---------------------------------------------------------------------------------------------
-- 6. Overview tiles and Analytics, recounted from the data exactly as the nightly job does
--    (src/server/background.ts recountHelpdeskCounters, src/server/helpdesk/weekly.ts), but for 8 weeks.
-- ---------------------------------------------------------------------------------------------
DELETE FROM "helpdesk_counters" WHERE "name" ~ '^(created|solved|confirmed|assumed):';
INSERT INTO "helpdesk_counters" ("name", "value", "updated_at")
SELECT name, value, now() FROM (
  SELECT 'unsolved' AS name, (SELECT count(*) FROM "conversations" WHERE "status" IN ('waiting', 'open', 'pending'))::int AS value
  UNION ALL SELECT 'waiting_on_us', (SELECT count(*) FROM "conversations" WHERE "status" IN ('waiting', 'open'))::int
  UNION ALL
  SELECT p.prefix || to_char(w.start, 'YYYY-MM-DD'),
    CASE p.prefix
      WHEN 'created:' THEN (SELECT count(*) FROM "tickets" t WHERE t."created_at" >= w.start AT TIME ZONE 'UTC' AND t."created_at" < (w.start + interval '7 days') AT TIME ZONE 'UTC')
      WHEN 'solved:' THEN (SELECT count(*) FROM "tickets" t JOIN "conversations" c ON c."id" = t."conversation_id" WHERE c."status" = 'solved' AND t."solved_at" >= w.start AT TIME ZONE 'UTC' AND t."solved_at" < (w.start + interval '7 days') AT TIME ZONE 'UTC')
      ELSE (SELECT count(*) FROM "tickets" t JOIN "conversations" c ON c."id" = t."conversation_id" WHERE c."status" = 'solved' AND c."resolution" = rtrim(p.prefix, ':') AND t."solved_at" >= w.start AT TIME ZONE 'UTC' AND t."solved_at" < (w.start + interval '7 days') AT TIME ZONE 'UTC')
    END::int
  FROM generate_series(0, 7) g
  CROSS JOIN LATERAL (SELECT date_trunc('week', now() AT TIME ZONE 'UTC') - (g || ' weeks')::interval AS start) w
  CROSS JOIN (VALUES ('created:'), ('solved:'), ('confirmed:'), ('assumed:')) AS p(prefix)
) x
ON CONFLICT ("name") DO UPDATE SET "value" = EXCLUDED."value", "updated_at" = now();

WITH w AS (
  SELECT (date_trunc('week', now() AT TIME ZONE 'UTC') - (g || ' weeks')::interval)::date AS "week" FROM generate_series(0, 8) g
), cr AS (
  SELECT (date_trunc('week', t."created_at" AT TIME ZONE 'UTC'))::date AS "week", count(*)::int AS "created",
    (count(*) FILTER (WHERE t."first_response_at" IS NOT NULL))::int AS "fr_n",
    round(percentile_cont(0.5) WITHIN GROUP (ORDER BY GREATEST(0, extract(epoch FROM t."first_response_at" - t."created_at")))
      FILTER (WHERE t."first_response_at" IS NOT NULL))::int AS "fr_median"
  FROM "tickets" t GROUP BY 1
), so AS (
  SELECT (date_trunc('week', t."solved_at" AT TIME ZONE 'UTC'))::date AS "week", count(*)::int AS "solved",
    (count(*) FILTER (WHERE c."resolution" = 'confirmed'))::int AS "confirmed",
    (count(*) FILTER (WHERE c."resolution" = 'assumed'))::int AS "assumed"
  FROM "tickets" t JOIN "conversations" c ON c."id" = t."conversation_id"
  WHERE t."solved_at" IS NOT NULL AND c."status" = 'solved' GROUP BY 1
), cs AS (
  SELECT (date_trunc('week', t."csat_at" AT TIME ZONE 'UTC'))::date AS "week", count(*)::int AS "n", sum(t."csat")::int AS "sum"
  FROM "tickets" t WHERE t."csat" IS NOT NULL GROUP BY 1
)
INSERT INTO "helpdesk_stats_weekly" ("week", "tickets_created", "tickets_solved", "solved_confirmed", "solved_assumed",
  "first_responses", "first_response_median_secs", "csat_count", "csat_sum", "updated_at")
SELECT w."week", coalesce(cr."created", 0), coalesce(so."solved", 0), coalesce(so."confirmed", 0), coalesce(so."assumed", 0),
  coalesce(cr."fr_n", 0), cr."fr_median", coalesce(cs."n", 0), coalesce(cs."sum", 0), now()
FROM w LEFT JOIN cr USING ("week") LEFT JOIN so USING ("week") LEFT JOIN cs USING ("week")
ON CONFLICT ("week") DO UPDATE SET
  "tickets_created" = EXCLUDED."tickets_created", "tickets_solved" = EXCLUDED."tickets_solved",
  "solved_confirmed" = EXCLUDED."solved_confirmed", "solved_assumed" = EXCLUDED."solved_assumed",
  "first_responses" = EXCLUDED."first_responses", "first_response_median_secs" = EXCLUDED."first_response_median_secs",
  "csat_count" = EXCLUDED."csat_count", "csat_sum" = EXCLUDED."csat_sum", "updated_at" = now();

-- Rankings for this week and last week (the Analytics "Knowledge" tab reads only these two).
DELETE FROM "helpdesk_top_weekly";
WITH wk AS (
  SELECT (date_trunc('week', now() AT TIME ZONE 'UTC') - (g || ' weeks')::interval)::date AS "week", g = 0 AS "current"
  FROM generate_series(0, 1) g
), unanswered AS (
  SELECT wk."week", (row_number() OVER (PARTITION BY wk."week" ORDER BY count(*) DESC, max(q."id") DESC))::int AS "rank",
    (array_agg(q."question" ORDER BY q."id" DESC))[1] AS "question", count(*)::int AS "value"
  FROM wk JOIN "question_logs" q ON q."outcome" = 'no_source'
    AND q."created_at" >= wk."week"::timestamp AT TIME ZONE 'UTC' AND q."created_at" < (wk."week" + 7)::timestamp AT TIME ZONE 'UTC'
  GROUP BY wk."week", lower(btrim(q."question", ' ?!.'))
), used AS (
  SELECT wk."week", (row_number() OVER (PARTITION BY wk."week" ORDER BY count(*) DESC, q."top_article_id"))::int AS "rank",
    q."top_article_id" AS "article_id", count(*)::int AS "value"
  FROM wk JOIN "question_logs" q ON q."outcome" = 'answered' AND q."top_article_id" IS NOT NULL
    AND q."created_at" >= wk."week"::timestamp AT TIME ZONE 'UTC' AND q."created_at" < (wk."week" + 7)::timestamp AT TIME ZONE 'UTC'
  JOIN "kb_articles" a ON a."id" = q."top_article_id" AND a."status" = 'published'
  GROUP BY wk."week", q."top_article_id"
), low AS (
  SELECT wk."week", (row_number() OVER (ORDER BY a."not_helpful_count"::float8 / (a."helpful_count" + a."not_helpful_count") DESC,
           a."helpful_count" + a."not_helpful_count" DESC, a."id"))::int AS "rank",
    a."id" AS "article_id", a."not_helpful_count" AS "value", a."helpful_count" AS "value2"
  FROM wk JOIN "kb_articles" a ON a."status" = 'published' AND a."helpful_count" + a."not_helpful_count" >= 5
  WHERE wk."current"
)
INSERT INTO "helpdesk_top_weekly" ("week", "list", "rank", "article_id", "question", "value", "value2", "updated_at")
SELECT "week", 'unanswered', "rank", NULL, "question", "value", 0, now() FROM unanswered WHERE "rank" <= 10
UNION ALL SELECT "week", 'used', "rank", "article_id", '', "value", 0, now() FROM used WHERE "rank" <= 10
UNION ALL SELECT "week", 'low_rated', "rank", "article_id", '', "value", "value2", now() FROM low WHERE "rank" <= 10;

COMMIT;

SELECT 'demo data loaded' AS done,
  (SELECT count(*) FROM "users" WHERE "email" LIKE '%.demo@example.com') AS demo_people,
  (SELECT count(*) FROM "tickets") AS tickets,
  (SELECT count(*) FROM "messages") AS messages,
  (SELECT count(*) FROM "question_logs") AS questions;
