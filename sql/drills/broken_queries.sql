/* =====================================================================
   Week 1 drill — five broken queries
   Each one runs without an error but returns the WRONG answer.
   For each: write down the symptom, form hypotheses, prove the cause,
   fix it, and log it in DEBUGGING_LOG.md.
   Hints (not answers) are in SOLUTIONS.md.
   ===================================================================== */
USE EspLab;
GO

-- B1. "How many contacts received at least one campaign?"
--     Expected: a number below 5,000. Is it right?
SELECT COUNT(*) AS contacts_reached
FROM dbo.contacts ct
JOIN dbo.sends s ON s.contact_id = ct.contact_id;

-- B2. "List every contact with how many opens they have (including zero)."
--     Contacts with zero opens are missing. Why?
SELECT ct.contact_id, COUNT(e.event_id) AS opens
FROM dbo.contacts ct
LEFT JOIN dbo.sends s  ON s.contact_id = ct.contact_id
LEFT JOIN dbo.events e ON e.send_id = s.send_id
WHERE e.event_type = 'open'
GROUP BY ct.contact_id;

-- B3. "How many contacts have no first name?"  Returns 0. Is that true?
SELECT COUNT(*) AS no_first_name
FROM dbo.contacts
WHERE first_name = NULL;

-- B4. "Total paid revenue for campaign 5." Compare with SELECT SUM(order_total)
--     FROM dbo.orders WHERE campaign_id = 5 AND status = 'paid'.
SELECT SUM(o.order_total) AS revenue
FROM dbo.orders o
JOIN dbo.sends s ON s.campaign_id = o.campaign_id
WHERE o.campaign_id = 5 AND o.status = 'paid';

-- B5. "Orders placed on 14 December 2026." Some orders from that day are missing.
SELECT COUNT(*) AS orders_on_14_dec
FROM dbo.orders
WHERE ordered_at BETWEEN '2026-12-14' AND '2026-12-14';

-- B6 (bonus). "Open rate for campaign 5" comes back as 0. Why?
SELECT COUNT(DISTINCT CASE WHEN e.event_type = 'open' THEN e.send_id END)
       / COUNT(DISTINCT s.send_id) AS open_rate
FROM dbo.sends s
LEFT JOIN dbo.events e ON e.send_id = s.send_id
WHERE s.campaign_id = 5;
