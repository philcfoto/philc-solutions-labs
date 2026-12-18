/* =====================================================================
   Week 3 — performance and troubleshooting
   Run each step with "Include Actual Execution Plan" on (Ctrl+M in
   SSMS; or the "Estimated/Actual plan" button in VS Code mssql), and
   record logical reads and CPU time before and after.
   ===================================================================== */
USE EspLab;
GO
SET STATISTICS IO, TIME ON;
GO

-- STEP 1 — baseline: a slow, non-sargable query
-- YEAR() and CAST() wrapped around the column stop SQL Server seeking an index.
SELECT COUNT(*) AS clicks_dec_2026
FROM dbo.events
WHERE YEAR(occurred_at) = 2026
  AND MONTH(occurred_at) = 12
  AND event_type = 'click';

-- STEP 2 — same result, sargable: a half-open date range
SELECT COUNT(*) AS clicks_dec_2026
FROM dbo.events
WHERE occurred_at >= '2026-12-01' AND occurred_at < '2027-01-01'
  AND event_type = 'click';

-- STEP 3 — add supporting indexes, then rerun STEP 1 and STEP 2 and compare plans
CREATE NONCLUSTERED INDEX IX_events_type_time
    ON dbo.events (event_type, occurred_at) INCLUDE (send_id);

CREATE NONCLUSTERED INDEX IX_sends_campaign
    ON dbo.sends (campaign_id) INCLUDE (contact_id, sent_at);

CREATE NONCLUSTERED INDEX IX_sends_contact
    ON dbo.sends (contact_id) INCLUDE (campaign_id);

CREATE NONCLUSTERED INDEX IX_orders_contact_time
    ON dbo.orders (contact_id, ordered_at) INCLUDE (order_total, status, campaign_id);
GO

-- STEP 4 — what indexes does SQL Server think are missing?
SELECT TOP (10)
    d.statement AS table_name, d.equality_columns, d.inequality_columns, d.included_columns,
    s.user_seeks, s.avg_user_impact
FROM sys.dm_db_missing_index_details d
JOIN sys.dm_db_missing_index_groups g      ON g.index_handle = d.index_handle
JOIN sys.dm_db_missing_index_group_stats s ON s.group_handle = g.index_group_handle
ORDER BY s.avg_user_impact * s.user_seeks DESC;

-- STEP 5 — which queries have used the most CPU since restart?
SELECT TOP (10)
    qs.total_worker_time / 1000 AS total_cpu_ms,
    qs.execution_count,
    SUBSTRING(st.text, 1, 200)  AS query_start
FROM sys.dm_exec_query_stats qs
CROSS APPLY sys.dm_exec_sql_text(qs.sql_handle) st
ORDER BY qs.total_worker_time DESC;
GO

-- STEP 6 — stored procedure with validation, a transaction and TRY...CATCH
CREATE OR ALTER PROCEDURE dbo.usp_record_refund
    @order_id INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;   -- any runtime error rolls the whole transaction back

    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @status VARCHAR(10);
        SELECT @status = status FROM dbo.orders WITH (UPDLOCK) WHERE order_id = @order_id;

        IF @status IS NULL
            THROW 50001, 'Order not found.', 1;
        IF @status = 'refunded'
            THROW 50002, 'Order already refunded.', 1;

        UPDATE dbo.orders SET status = 'refunded' WHERE order_id = @order_id;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        -- Re-raise so the caller (and its logs) see the real error number and message
        THROW;
    END CATCH
END;
GO

-- Try it: the second call should fail with error 50002
-- EXEC dbo.usp_record_refund @order_id = 1;
-- EXEC dbo.usp_record_refund @order_id = 1;
-- EXEC dbo.usp_record_refund @order_id = -1;   -- 50001

SET STATISTICS IO, TIME OFF;
GO
