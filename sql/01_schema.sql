/* =====================================================================
   Week 1 — ESP (email service provider) data model
   Models the core objects shared by Adobe Campaign, Acoustic,
   Dotdigital and Klaviyo: contacts, lists, campaigns, sends, events,
   orders. Re-runnable: drops and recreates the tables.
   ===================================================================== */
USE EspLab;
GO

DROP TABLE IF EXISTS dbo.api_events;
DROP TABLE IF EXISTS dbo.orders;
DROP TABLE IF EXISTS dbo.events;
DROP TABLE IF EXISTS dbo.sends;
DROP TABLE IF EXISTS dbo.campaigns;
DROP TABLE IF EXISTS dbo.list_members;
DROP TABLE IF EXISTS dbo.lists;
DROP TABLE IF EXISTS dbo.contacts;
DROP TABLE IF EXISTS dbo.providers;
GO

CREATE TABLE dbo.providers (
    provider_id   INT          NOT NULL PRIMARY KEY,
    name          VARCHAR(50)  NOT NULL UNIQUE
);

CREATE TABLE dbo.contacts (
    contact_id    INT IDENTITY(1,1) PRIMARY KEY,
    email         VARCHAR(255) NOT NULL UNIQUE,
    first_name    VARCHAR(100) NULL,
    country       CHAR(2)      NULL,
    created_at    DATETIME2(0) NOT NULL,
    provider_id   INT          NOT NULL REFERENCES dbo.providers(provider_id)
);

CREATE TABLE dbo.lists (
    list_id       INT IDENTITY(1,1) PRIMARY KEY,
    provider_id   INT          NOT NULL REFERENCES dbo.providers(provider_id),
    name          VARCHAR(100) NOT NULL
);

CREATE TABLE dbo.list_members (
    list_id       INT          NOT NULL REFERENCES dbo.lists(list_id),
    contact_id    INT          NOT NULL REFERENCES dbo.contacts(contact_id),
    joined_at     DATETIME2(0) NOT NULL,
    CONSTRAINT PK_list_members PRIMARY KEY (list_id, contact_id)
);

CREATE TABLE dbo.campaigns (
    campaign_id   INT IDENTITY(1,1) PRIMARY KEY,
    provider_id   INT          NOT NULL REFERENCES dbo.providers(provider_id),
    list_id       INT          NOT NULL REFERENCES dbo.lists(list_id),
    name          VARCHAR(150) NOT NULL,
    subject       VARCHAR(200) NULL,
    channel       VARCHAR(10)  NOT NULL CHECK (channel IN ('email','sms','push')),
    sent_at       DATETIME2(0) NOT NULL
);

CREATE TABLE dbo.sends (
    send_id       BIGINT IDENTITY(1,1) PRIMARY KEY,
    campaign_id   INT          NOT NULL REFERENCES dbo.campaigns(campaign_id),
    contact_id    INT          NOT NULL REFERENCES dbo.contacts(contact_id),
    sent_at       DATETIME2(0) NOT NULL
);

CREATE TABLE dbo.events (
    event_id      BIGINT IDENTITY(1,1) PRIMARY KEY,
    send_id       BIGINT       NOT NULL REFERENCES dbo.sends(send_id),
    event_type    VARCHAR(12)  NOT NULL
                  CHECK (event_type IN ('open','click','bounce','unsubscribe')),
    occurred_at   DATETIME2(0) NOT NULL
);

CREATE TABLE dbo.orders (
    order_id      INT IDENTITY(1,1) PRIMARY KEY,
    contact_id    INT           NOT NULL REFERENCES dbo.contacts(contact_id),
    campaign_id   INT           NULL REFERENCES dbo.campaigns(campaign_id), -- last-click campaign, if any
    order_total   DECIMAL(10,2) NOT NULL,
    currency      CHAR(3)       NOT NULL DEFAULT 'GBP',
    status        VARCHAR(10)   NOT NULL CHECK (status IN ('paid','refunded')),
    ordered_at    DATETIME2(0)  NOT NULL
);

-- Loaded by the Python ETL (week 5) from the mock ESP API
CREATE TABLE dbo.api_events (
    external_id          VARCHAR(64)  NOT NULL PRIMARY KEY,   -- idempotency key
    campaign_external_id VARCHAR(64)  NOT NULL,
    contact_email        VARCHAR(255) NOT NULL,
    event_type           VARCHAR(12)  NOT NULL,
    occurred_at          DATETIME2(0) NOT NULL,
    loaded_at            DATETIME2(0) NOT NULL DEFAULT SYSUTCDATETIME()
);
GO

/* Note: deliberately no non-clustered indexes yet.
   Week 3 (05_performance.sql) adds them after measuring. */
