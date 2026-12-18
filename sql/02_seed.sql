/* =====================================================================
   Week 1 — seed data (about 5k contacts, 60 campaigns, 30k sends,
   10k events, 1.5k orders). Uses a tally (numbers) CTE and NEWID()
   for pseudo-random values. Runs in a few seconds.
   ===================================================================== */
USE EspLab;
SET NOCOUNT ON;
GO

INSERT dbo.providers (provider_id, name)
VALUES (1,'Adobe Campaign'), (2,'Acoustic'), (3,'Dotdigital'), (4,'Klaviyo');

-- Contacts -------------------------------------------------------------
;WITH n AS (
    SELECT TOP (5000) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS i
    FROM sys.all_objects a CROSS JOIN sys.all_objects b
)
INSERT dbo.contacts (email, first_name, country, created_at, provider_id)
SELECT
    CONCAT('user', i, '@', CHOOSE(i % 5 + 1, 'gmail.com','outlook.com','yahoo.co.uk','icloud.com','btinternet.com')),
    CASE WHEN i % 17 = 0 THEN NULL   -- some missing names on purpose
         ELSE CHOOSE(i % 8 + 1, 'Alex','Sam','Priya','Tom','Aisha','Liam','Mei','Olu') END,
    CHOOSE(i % 4 + 1, 'GB','GB','IE','FR'),
    DATEADD(DAY, -(ABS(CHECKSUM(NEWID())) % 720), '2026-12-01'),
    i % 4 + 1
FROM n;

-- Lists (two per provider) ------------------------------------------------
INSERT dbo.lists (provider_id, name)
SELECT p.provider_id, CONCAT(p.name, ' - ', v.list_name)
FROM dbo.providers p
CROSS JOIN (VALUES ('Newsletter'), ('VIP')) v(list_name);

INSERT dbo.list_members (list_id, contact_id, joined_at)
SELECT l.list_id, c.contact_id, c.created_at
FROM dbo.contacts c
JOIN dbo.lists l ON l.provider_id = c.provider_id
WHERE l.name LIKE '%Newsletter' OR c.contact_id % 5 = 0;   -- 20% also VIP

-- Campaigns (60 over the last 6 months) ---------------------------------------
;WITH n AS (
    SELECT TOP (60) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS i
    FROM sys.all_objects
)
INSERT dbo.campaigns (provider_id, list_id, name, subject, channel, sent_at)
SELECT
    l.provider_id,
    l.list_id,
    CONCAT(CHOOSE(i % 6 + 1,'Weekly picks','Flash sale','New arrivals','Win-back','Black Friday','Abandoned basket'), ' #', i),
    CONCAT('Subject line ', i),
    CASE WHEN i % 10 = 0 THEN 'sms' ELSE 'email' END,
    DATEADD(HOUR, 9 + i % 8, DATEADD(DAY, -(i * 3), CAST('2026-12-15' AS DATETIME2(0))))
FROM n
JOIN dbo.lists l ON l.list_id = (n.i % 8) + 1;

-- Sends: each campaign to the list members it targets ----------------------
INSERT dbo.sends (campaign_id, contact_id, sent_at)
SELECT c.campaign_id, lm.contact_id, c.sent_at
FROM dbo.campaigns c
JOIN dbo.list_members lm ON lm.list_id = c.list_id
WHERE (lm.contact_id + c.campaign_id) % 3 <> 0;   -- not everyone receives every campaign

-- Events ---------------------------------------------------------------------
-- Opens (~25% of sends)
INSERT dbo.events (send_id, event_type, occurred_at)
SELECT send_id, 'open', DATEADD(MINUTE, ABS(CHECKSUM(NEWID())) % 4320, sent_at)
FROM dbo.sends
WHERE ABS(CHECKSUM(NEWID())) % 100 < 25;

-- Clicks (~18% of opens)
INSERT dbo.events (send_id, event_type, occurred_at)
SELECT send_id, 'click', DATEADD(MINUTE, 1 + ABS(CHECKSUM(NEWID())) % 30, occurred_at)
FROM dbo.events
WHERE event_type = 'open' AND ABS(CHECKSUM(NEWID())) % 100 < 18;

-- Bounces (~1.5% of sends that were never opened)
INSERT dbo.events (send_id, event_type, occurred_at)
SELECT s.send_id, 'bounce', DATEADD(MINUTE, 2, s.sent_at)
FROM dbo.sends s
WHERE NOT EXISTS (SELECT 1 FROM dbo.events e WHERE e.send_id = s.send_id)
  AND ABS(CHECKSUM(NEWID())) % 1000 < 15;

-- Unsubscribes (~2% of opens)
INSERT dbo.events (send_id, event_type, occurred_at)
SELECT send_id, 'unsubscribe', DATEADD(MINUTE, 5, occurred_at)
FROM dbo.events
WHERE event_type = 'open' AND ABS(CHECKSUM(NEWID())) % 100 < 2;

-- Orders: most attributed to a clicked campaign, some organic, ~5% refunded ---
INSERT dbo.orders (contact_id, campaign_id, order_total, currency, status, ordered_at)
SELECT TOP (1800)
    s.contact_id,
    s.campaign_id,
    CAST(15 + ABS(CHECKSUM(NEWID())) % 18500 / 100.0 AS DECIMAL(10,2)),
    'GBP',
    CASE WHEN ABS(CHECKSUM(NEWID())) % 100 < 5 THEN 'refunded' ELSE 'paid' END,
    DATEADD(MINUTE, 10 + ABS(CHECKSUM(NEWID())) % 2880, e.occurred_at)
FROM dbo.events e
JOIN dbo.sends s ON s.send_id = e.send_id
WHERE e.event_type = 'click'
ORDER BY NEWID();

;WITH n AS (
    SELECT TOP (300) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS i FROM sys.all_objects
)
INSERT dbo.orders (contact_id, campaign_id, order_total, currency, status, ordered_at)
SELECT 1 + ABS(CHECKSUM(NEWID())) % 5000, NULL,
       CAST(10 + ABS(CHECKSUM(NEWID())) % 12000 / 100.0 AS DECIMAL(10,2)),
       'GBP', 'paid',
       DATEADD(MINUTE, -(ABS(CHECKSUM(NEWID())) % 259200), '2026-12-15')
FROM n;

-- Summary ------------------------------------------------------------------------
SELECT 'contacts' AS tbl, COUNT(*) AS rows_loaded FROM dbo.contacts UNION ALL
SELECT 'campaigns', COUNT(*) FROM dbo.campaigns UNION ALL
SELECT 'sends',     COUNT(*) FROM dbo.sends     UNION ALL
SELECT 'events',    COUNT(*) FROM dbo.events    UNION ALL
SELECT 'orders',    COUNT(*) FROM dbo.orders;
GO
