/* =====================================================================
   Week 1 — 15 core queries on the ESP model
   ===================================================================== */
USE EspLab;
GO

-- Q1. Campaign volume by provider
SELECT p.name AS provider, COUNT(*) AS campaigns
FROM dbo.campaigns c
JOIN dbo.providers p ON p.provider_id = c.provider_id
GROUP BY p.name
ORDER BY campaigns DESC;

-- Q2. Sends per campaign
SELECT c.campaign_id, c.name, COUNT(s.send_id) AS sends
FROM dbo.campaigns c
LEFT JOIN dbo.sends s ON s.campaign_id = c.campaign_id
GROUP BY c.campaign_id, c.name
ORDER BY sends DESC;

-- Q3. Unique open rate and click rate per campaign
--     (COUNT DISTINCT send_id: one contact opening five times counts once)
SELECT
    c.campaign_id,
    c.name,
    COUNT(DISTINCT s.send_id)                                                    AS sends,
    COUNT(DISTINCT CASE WHEN e.event_type = 'open'  THEN e.send_id END)          AS unique_opens,
    COUNT(DISTINCT CASE WHEN e.event_type = 'click' THEN e.send_id END)          AS unique_clicks,
    CAST(100.0 * COUNT(DISTINCT CASE WHEN e.event_type = 'open'  THEN e.send_id END)
         / NULLIF(COUNT(DISTINCT s.send_id), 0) AS DECIMAL(5,2))                 AS open_rate_pct,
    CAST(100.0 * COUNT(DISTINCT CASE WHEN e.event_type = 'click' THEN e.send_id END)
         / NULLIF(COUNT(DISTINCT s.send_id), 0) AS DECIMAL(5,2))                 AS click_rate_pct
FROM dbo.campaigns c
JOIN dbo.sends s       ON s.campaign_id = c.campaign_id
LEFT JOIN dbo.events e ON e.send_id = s.send_id
GROUP BY c.campaign_id, c.name
ORDER BY click_rate_pct DESC;

-- Q4. Click-to-open rate (CTOR) by provider
WITH per_send AS (
    SELECT s.send_id, c.provider_id,
           MAX(CASE WHEN e.event_type = 'open'  THEN 1 ELSE 0 END) AS opened,
           MAX(CASE WHEN e.event_type = 'click' THEN 1 ELSE 0 END) AS clicked
    FROM dbo.sends s
    JOIN dbo.campaigns c   ON c.campaign_id = s.campaign_id
    LEFT JOIN dbo.events e ON e.send_id = s.send_id
    GROUP BY s.send_id, c.provider_id
)
SELECT p.name, SUM(opened) AS opens, SUM(clicked) AS clicks,
       CAST(100.0 * SUM(clicked) / NULLIF(SUM(opened), 0) AS DECIMAL(5,2)) AS ctor_pct
FROM per_send ps
JOIN dbo.providers p ON p.provider_id = ps.provider_id
GROUP BY p.name;

-- Q5. Bounces by email domain
SELECT RIGHT(ct.email, LEN(ct.email) - CHARINDEX('@', ct.email)) AS domain,
       COUNT(*) AS bounces
FROM dbo.events e
JOIN dbo.sends s     ON s.send_id = e.send_id
JOIN dbo.contacts ct ON ct.contact_id = s.contact_id
WHERE e.event_type = 'bounce'
GROUP BY RIGHT(ct.email, LEN(ct.email) - CHARINDEX('@', ct.email))
ORDER BY bounces DESC;

-- Q6. Unsubscribes by list
SELECT l.name AS list_name, COUNT(*) AS unsubscribes
FROM dbo.events e
JOIN dbo.sends s     ON s.send_id = e.send_id
JOIN dbo.campaigns c ON c.campaign_id = s.campaign_id
JOIN dbo.lists l     ON l.list_id = c.list_id
WHERE e.event_type = 'unsubscribe'
GROUP BY l.name
ORDER BY unsubscribes DESC;

-- Q7. Contacts who have never opened anything (re-engagement candidates)
SELECT ct.contact_id, ct.email
FROM dbo.contacts ct
WHERE NOT EXISTS (
    SELECT 1 FROM dbo.sends s
    JOIN dbo.events e ON e.send_id = s.send_id AND e.event_type = 'open'
    WHERE s.contact_id = ct.contact_id
);

-- Q8. Contacts with no first name (data-quality check)
SELECT COUNT(*) AS missing_first_name,
       CAST(100.0 * COUNT(*) / (SELECT COUNT(*) FROM dbo.contacts) AS DECIMAL(5,2)) AS pct
FROM dbo.contacts
WHERE first_name IS NULL;

-- Q9. Net revenue per campaign (paid minus refunded)
SELECT c.campaign_id, c.name,
       SUM(CASE WHEN o.status = 'paid' THEN o.order_total ELSE 0 END)       AS paid_revenue,
       SUM(CASE WHEN o.status = 'refunded' THEN o.order_total ELSE 0 END)   AS refunded,
       SUM(CASE WHEN o.status = 'paid' THEN o.order_total ELSE -o.order_total END) AS net_revenue
FROM dbo.campaigns c
JOIN dbo.orders o ON o.campaign_id = c.campaign_id
GROUP BY c.campaign_id, c.name
ORDER BY net_revenue DESC;

-- Q10. Revenue per send (RPS) per campaign
WITH sends AS (
    SELECT campaign_id, COUNT(*) AS sends FROM dbo.sends GROUP BY campaign_id
), revenue AS (
    SELECT campaign_id, SUM(order_total) AS revenue
    FROM dbo.orders WHERE status = 'paid' AND campaign_id IS NOT NULL
    GROUP BY campaign_id
)
SELECT c.name, s.sends, ISNULL(r.revenue, 0) AS revenue,
       CAST(ISNULL(r.revenue, 0) / s.sends AS DECIMAL(10,4)) AS revenue_per_send
FROM dbo.campaigns c
JOIN sends s        ON s.campaign_id = c.campaign_id
LEFT JOIN revenue r ON r.campaign_id = c.campaign_id
ORDER BY revenue_per_send DESC;

-- Q11. Attributed vs organic revenue
SELECT CASE WHEN campaign_id IS NULL THEN 'organic' ELSE 'email/sms attributed' END AS source,
       COUNT(*) AS orders, SUM(order_total) AS revenue
FROM dbo.orders
WHERE status = 'paid'
GROUP BY CASE WHEN campaign_id IS NULL THEN 'organic' ELSE 'email/sms attributed' END;

-- Q12. Best hour of day to send (by click rate)
SELECT DATEPART(HOUR, c.sent_at) AS send_hour,
       COUNT(DISTINCT s.send_id) AS sends,
       CAST(100.0 * COUNT(DISTINCT CASE WHEN e.event_type = 'click' THEN e.send_id END)
            / COUNT(DISTINCT s.send_id) AS DECIMAL(5,2)) AS click_rate_pct
FROM dbo.campaigns c
JOIN dbo.sends s       ON s.campaign_id = c.campaign_id
LEFT JOIN dbo.events e ON e.send_id = s.send_id
GROUP BY DATEPART(HOUR, c.sent_at)
ORDER BY click_rate_pct DESC;

-- Q13. Median minutes from send to first open (PERCENTILE_CONT is a window function)
WITH first_open AS (
    SELECT s.send_id, DATEDIFF(MINUTE, s.sent_at, MIN(e.occurred_at)) AS mins
    FROM dbo.sends s
    JOIN dbo.events e ON e.send_id = s.send_id AND e.event_type = 'open'
    GROUP BY s.send_id, s.sent_at
)
SELECT DISTINCT PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY mins) OVER () AS median_minutes_to_open
FROM first_open;

-- Q14. Top 10 customers by lifetime net revenue
SELECT TOP (10) ct.contact_id, ct.email,
       COUNT(*) AS orders,
       SUM(CASE WHEN o.status = 'paid' THEN o.order_total ELSE -o.order_total END) AS net_revenue
FROM dbo.orders o
JOIN dbo.contacts ct ON ct.contact_id = o.contact_id
GROUP BY ct.contact_id, ct.email
ORDER BY net_revenue DESC;

-- Q15. Monthly campaign performance trend
SELECT DATEFROMPARTS(YEAR(c.sent_at), MONTH(c.sent_at), 1) AS month,
       COUNT(DISTINCT c.campaign_id) AS campaigns,
       COUNT(DISTINCT s.send_id)     AS sends,
       COUNT(DISTINCT CASE WHEN e.event_type = 'click' THEN e.send_id END) AS clickers
FROM dbo.campaigns c
JOIN dbo.sends s       ON s.campaign_id = c.campaign_id
LEFT JOIN dbo.events e ON e.send_id = s.send_id
GROUP BY DATEFROMPARTS(YEAR(c.sent_at), MONTH(c.sent_at), 1)
ORDER BY month;
