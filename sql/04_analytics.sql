/* =====================================================================
   Week 2 — analytics SQL: CTEs, window functions, cohorts, RFM,
   attribution, and the revenue reconciliation drill
   ===================================================================== */
USE EspLab;
GO

-- A1. Running total of net revenue by day (SUM() OVER)
WITH daily AS (
    SELECT CAST(ordered_at AS DATE) AS order_date,
           SUM(CASE WHEN status = 'paid' THEN order_total ELSE -order_total END) AS net
    FROM dbo.orders
    GROUP BY CAST(ordered_at AS DATE)
)
SELECT order_date, net,
       SUM(net) OVER (ORDER BY order_date ROWS UNBOUNDED PRECEDING) AS running_net,
       AVG(net) OVER (ORDER BY order_date ROWS BETWEEN 6 PRECEDING AND CURRENT ROW) AS rolling_7d_avg
FROM daily
ORDER BY order_date;

-- A2. Each contact's most recent click (ROW_NUMBER to pick one row per group)
WITH ranked AS (
    SELECT s.contact_id, s.campaign_id, e.occurred_at,
           ROW_NUMBER() OVER (PARTITION BY s.contact_id ORDER BY e.occurred_at DESC) AS rn
    FROM dbo.events e
    JOIN dbo.sends s ON s.send_id = e.send_id
    WHERE e.event_type = 'click'
)
SELECT contact_id, campaign_id, occurred_at AS last_click_at
FROM ranked
WHERE rn = 1;

-- A3. Days between a customer's orders (LAG)
SELECT contact_id, order_id, ordered_at,
       DATEDIFF(DAY,
                LAG(ordered_at) OVER (PARTITION BY contact_id ORDER BY ordered_at),
                ordered_at) AS days_since_previous_order
FROM dbo.orders
WHERE status = 'paid'
ORDER BY contact_id, ordered_at;

-- A4. Signup cohort engagement: % of each monthly signup cohort that clicked in 90 days
WITH cohort AS (
    SELECT contact_id, DATEFROMPARTS(YEAR(created_at), MONTH(created_at), 1) AS cohort_month, created_at
    FROM dbo.contacts
), clicked AS (
    SELECT DISTINCT co.contact_id
    FROM cohort co
    JOIN dbo.sends s  ON s.contact_id = co.contact_id
    JOIN dbo.events e ON e.send_id = s.send_id AND e.event_type = 'click'
    WHERE e.occurred_at < DATEADD(DAY, 90, co.created_at)
)
SELECT co.cohort_month,
       COUNT(*) AS contacts,
       COUNT(cl.contact_id) AS clicked_within_90d,
       CAST(100.0 * COUNT(cl.contact_id) / COUNT(*) AS DECIMAL(5,2)) AS pct
FROM cohort co
LEFT JOIN clicked cl ON cl.contact_id = co.contact_id
GROUP BY co.cohort_month
ORDER BY co.cohort_month;

-- A5. RFM segmentation (NTILE scores 1-5)
DECLARE @as_of DATETIME2(0) = '2026-12-16';
WITH rfm_raw AS (
    SELECT contact_id,
           DATEDIFF(DAY, MAX(ordered_at), @as_of) AS recency_days,
           COUNT(*)                               AS frequency,
           SUM(order_total)                       AS monetary
    FROM dbo.orders
    WHERE status = 'paid'
    GROUP BY contact_id
), scored AS (
    SELECT *,
           NTILE(5) OVER (ORDER BY recency_days DESC) AS r,  -- more recent = higher score
           NTILE(5) OVER (ORDER BY frequency)         AS f,
           NTILE(5) OVER (ORDER BY monetary)          AS m
    FROM rfm_raw
)
SELECT contact_id, recency_days, frequency, monetary, r, f, m,
       CASE
           WHEN r >= 4 AND f >= 4 THEN 'Champions'
           WHEN r >= 4            THEN 'Recent'
           WHEN f >= 4            THEN 'Loyal - at risk'
           WHEN r <= 2 AND f <= 2 THEN 'Lapsed'
           ELSE 'Needs nurture'
       END AS segment
FROM scored
ORDER BY r DESC, f DESC, m DESC;

-- A6. Last-touch attribution: the last click within 7 days before each order
WITH order_touches AS (
    SELECT o.order_id, o.order_total, s.campaign_id, e.occurred_at,
           ROW_NUMBER() OVER (PARTITION BY o.order_id ORDER BY e.occurred_at DESC) AS rn
    FROM dbo.orders o
    JOIN dbo.sends s  ON s.contact_id = o.contact_id
    JOIN dbo.events e ON e.send_id = s.send_id AND e.event_type = 'click'
    WHERE o.status = 'paid'
      AND e.occurred_at <= o.ordered_at
      AND e.occurred_at >  DATEADD(DAY, -7, o.ordered_at)
)
SELECT c.name, COUNT(*) AS attributed_orders, SUM(ot.order_total) AS attributed_revenue
FROM order_touches ot
JOIN dbo.campaigns c ON c.campaign_id = ot.campaign_id
WHERE ot.rn = 1
GROUP BY c.name
ORDER BY attributed_revenue DESC;

/* ---------------------------------------------------------------------
   DRILL (week 2): two "revenue" reports that disagree.
   Run both. Work out every reason they differ BEFORE reading the
   hints at the bottom of drills/SOLUTIONS.md. Log it in DEBUGGING_LOG.md.
   --------------------------------------------------------------------- */

-- Report A: "Campaign revenue" (used by the marketing team)
SELECT SUM(o.order_total) AS revenue_report_a
FROM dbo.orders o
JOIN dbo.sends s ON s.campaign_id = o.campaign_id;

-- Report B: "Total revenue" (used by finance)
SELECT SUM(CASE WHEN status = 'paid' THEN order_total ELSE -order_total END) AS revenue_report_b
FROM dbo.orders;
