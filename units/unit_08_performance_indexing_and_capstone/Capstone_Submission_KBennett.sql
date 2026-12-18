/*
Kimberley Bennett
CMAP 1815
Lab 8 
Query Performance, Indexing & Capstone Defense


Resources: https://neon.com/postgresql/tutorial/explain
*/


/*
Part 1: Schema Architecture & Declarative Integrity (3NF)
Design and construct an enterprise logistics management schema consisting of three normalized entities:

logistics_hubs: hub_id SERIAL PRIMARY KEY, hub_name VARCHAR(100) NOT NULL, region VARCHAR(50) NOT NULL, 
is_active BOOLEAN NOT NULL DEFAULT TRUE.
freight_shipments: shipment_id SERIAL PRIMARY KEY, hub_id INT NOT NULL REFERENCES logistics_hubs(hub_id)
 ON DELETE RESTRICT, tracking_code VARCHAR(50) NOT NULL UNIQUE, declared_value NUMERIC(10,2) NOT NULL CHECK 
 (declared_value >= 0.00), status VARCHAR(20) NOT NULL CHECK (status IN ('Pending', 'In Transit', 
 'Delivered', 'Cancelled')), shipped_date DATE DEFAULT CURRENT_DATE.
shipment_audit_log: audit_id SERIAL PRIMARY KEY, shipment_id INT NOT NULL, old_status
 VARCHAR(20), new_status VARCHAR(20), modified_by VARCHAR(50) DEFAULT CURRENT_USER, modified_at
  TIMESTAMP DEFAULT CURRENT_TIMESTAMP.
*/


-- Part 1: Schema Architecture & Declarative Integrity (3NF)

--3NF is the rule that keeps each fact stored in exactly one place. 
--A table is in 3NF when every non-key column depends on the key, the whole key, and nothing but the key.

DROP TABLE IF EXISTS shipment_audit_log;
DROP TABLE IF EXISTS freight_shipments;
DROP TABLE IF EXISTS logistics_hubs;

-- Table 1: logistics_hubs
CREATE TABLE logistics_hubs (
    hub_id SERIAL PRIMARY KEY,
    hub_name VARCHAR(100) NOT NULL,
    region VARCHAR(50) NOT NULL,
    is_active BOOLEAN NOT NULL DEFAULT TRUE
);

-- Table 2: freight_shipments
CREATE TABLE freight_shipments (
    shipment_id SERIAL PRIMARY KEY,
    hub_id INT NOT NULL,--every shipment must belong to a hub.
    tracking_code VARCHAR(50) NOT NULL,
    declared_value NUMERIC(10,2) NOT NULL,
    status VARCHAR(20) NOT NULL,
    shipped_date DATE DEFAULT CURRENT_DATE,
    CONSTRAINT fk_shipments_hub
        FOREIGN KEY (hub_id) REFERENCES logistics_hubs (hub_id) ON DELETE RESTRICT,
    CONSTRAINT uq_shipments_tracking_code UNIQUE (tracking_code),
    CONSTRAINT chk_declared_value_nonnegative CHECK (declared_value >= 0.00),
    CONSTRAINT chk_shipment_status
        CHECK (status IN ('Pending', 'In Transit', 'Delivered', 'Cancelled'))
);

-- Table 3: shipment_audit_log
CREATE TABLE shipment_audit_log (
    audit_id SERIAL PRIMARY KEY,
    shipment_id INT NOT NULL,
    old_status VARCHAR(20),
    new_status VARCHAR(20),
    modified_by VARCHAR(50) DEFAULT CURRENT_USER,
    modified_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);



/*
Part 2: Safe Ingestion Pipeline via Temporary Staging Table
Simulate importing dirty vendor batch records:

Create a CREATE TEMPORARY TABLE stage_vendor_freight with string-based columns.
Ingest 3 raw rows containing unformatted tracking codes and dollar signs.
Write a cleaning transformation query that strips whitespace and currency symbols.
Promote the clean rows into freight_shipments 
inside an atomic transaction block (BEGIN ... COMMIT) using RETURNING.
*/

-- Part 2: Safe Ingestion Pipeline via Temporary Staging Table

-- Setup: a hub must exist for the foreign key 
INSERT INTO logistics_hubs (hub_name, region) VALUES ('Denver Hub', 'West');

-- Step 1: staging table, every column is text because vendor data is untrusted
CREATE TEMPORARY TABLE stage_vendor_freight (
    raw_hub_id VARCHAR(20),
    raw_tracking_code VARCHAR(50),
    raw_declared_value VARCHAR(30),
    raw_status VARCHAR(30)
);

-- Step 2: ingest 3 dirty rows (extra spaces, dollar signs, commas, inconsistent case)
INSERT INTO stage_vendor_freight (raw_hub_id, raw_tracking_code, raw_declared_value, raw_status)
VALUES
    ('1', '  trk-5001  ', '$1,250.50',  ' pending '),
    ('1', 'TRK-5002 ',    ' $ 89.99',   'in transit'),
    ('1', ' trk-5003',    '$12,000.00', 'DELIVERED');

-- Step 3: cleaning query 
SELECT
    raw_hub_id::INT AS hub_id,
    UPPER(REGEXP_REPLACE(raw_tracking_code, '\s', '', 'g')) AS tracking_code,
    REGEXP_REPLACE(raw_declared_value, '[$,\s]', '', 'g')::NUMERIC(10,2) AS declared_value,
    INITCAP(TRIM(raw_status)) AS status
FROM stage_vendor_freight;

-- Step 4: promote the clean rows inside one atomic transaction
BEGIN;
--BEGIN ... COMMIT makes it atomic: all 3 rows are inserted or none are.
INSERT INTO freight_shipments (hub_id, tracking_code, declared_value, status)
SELECT
    raw_hub_id::INT,
    UPPER(REGEXP_REPLACE(raw_tracking_code, '\s', '', 'g')),
    REGEXP_REPLACE(raw_declared_value, '[$,\s]', '', 'g')::NUMERIC(10,2),
    INITCAP(TRIM(raw_status))
FROM stage_vendor_freight
RETURNING shipment_id, hub_id, tracking_code, declared_value, status, shipped_date;

COMMIT;


/*
Part 3: Advanced Analytical Intelligence (CTEs & Windows)
The Chief Logistics Officer needs an analytical performance report:

Write a query utilizing a CTE named regional_shipment_metrics.
Calculate each hub's total_shipments and total_declared_value.
In the outer query, calculate:
regional_rank: Rank hubs within their region by total_declared_value descending using DENSE_RANK().
region_avg_value: Regional average declared value using AVG(...) OVER(PARTITION BY region).
variance_from_reg_avg: Hub's value minus region_avg_value.
Order by region, regional_rank.
*/

-- Part 3: Advanced Analytical Intelligence (CTEs & Windows)

WITH regional_shipment_metrics AS (
    -- one row per hub: how many shipments and how much declared value
    SELECT
        h.hub_id,
        h.hub_name,
        h.region,
        COUNT(s.shipment_id) AS total_shipments,
        COALESCE(SUM(s.declared_value), 0.00) AS total_declared_value
    FROM logistics_hubs AS h
    LEFT JOIN freight_shipments AS s
        ON h.hub_id = s.hub_id
    GROUP BY h.hub_id, h.hub_name, h.region
)
SELECT
    hub_id,
    hub_name,
    region,
    total_shipments,
    total_declared_value,
    -- regional_rank: 1 = highest total value in the region, ties share a rank with none skipped
    DENSE_RANK() OVER (
        PARTITION BY region
        ORDER BY total_declared_value DESC
    ) AS regional_rank,
    -- region_avg_value: average of the hub totals within the same region
    ROUND(AVG(total_declared_value) OVER (PARTITION BY region), 2) AS region_avg_value,
    -- variance_from_reg_avg: this hub's total minus its region's average
    ROUND(
        total_declared_value - AVG(total_declared_value) OVER (PARTITION BY region),
        2
    ) AS variance_from_reg_avg
FROM regional_shipment_metrics
ORDER BY region, regional_rank;

/*
Part 4: Performance Profiling & B-Tree Index Engineering
Demonstrate your ability to profile and optimize database performance:

Write an EXPLAIN ANALYZE query searching for shipments in freight_shipments by status and shipped_date.
Inspect the scan type and latency.
Construct a targeted composite B-Tree index:
CREATE INDEX idx_shipments_status_date ON freight_shipments(status, shipped_date);
Re-run EXPLAIN ANALYZE and document the performance improvement in a SQL comment block.
In a 2-sentence comment, explain the Write Penalty and identify when this index should be dropped.
*/

-- Part 4: Performance Profiling & B-Tree Index Engineering

-- load enough rows that the planner has a reason to use an index.
-- On a table with only a few rows, PostgreSQL will pick a Seq Scan even after the index exists.
INSERT INTO freight_shipments (hub_id, tracking_code, declared_value, status, shipped_date)
SELECT
    1,
    'BULK-' || g,
    (RANDOM() * 5000)::NUMERIC(10,2),
    (ARRAY['Pending', 'In Transit', 'Delivered', 'Cancelled'])[1 + (g % 4)],
    CURRENT_DATE - (g % 365)
FROM generate_series(1, 100000) AS g;

ANALYZE freight_shipments;  -- refresh planner statistics

-- Step BEFORE the index
EXPLAIN ANALYZE
SELECT shipment_id, tracking_code, declared_value
FROM freight_shipments
WHERE status = 'In Transit'
  AND shipped_date = CURRENT_DATE - 30;

-- Step 2: create the composite B-Tree index
CREATE INDEX idx_shipments_status_date
    ON freight_shipments (status, shipped_date);

ANALYZE freight_shipments;

-- Step 3: AFTER the index (same query)
EXPLAIN ANALYZE
SELECT shipment_id, tracking_code, declared_value
FROM freight_shipments
WHERE status = 'In Transit'
  AND shipped_date = CURRENT_DATE - 30;



/*
Part 5: Transactional Audit Event Capture
Execute a status update changing a shipment from 'In Transit' to 'Delivered':

Wrap the update and a companion insert into shipment_audit_log inside an atomic transaction (BEGIN ... COMMIT).
Query shipment_audit_log to display the verified audit trail.
*/

-- Part 5: Transactional Audit Event Capture

-- Step 1: atomic status change + audit entry
BEGIN;

UPDATE freight_shipments
SET status = 'Delivered'
WHERE tracking_code = 'TRK-5002'      -- the 'In Transit' shipment loaded in Part 2
  AND status = 'In Transit';

INSERT INTO shipment_audit_log (shipment_id, old_status, new_status)
SELECT shipment_id, 'In Transit', 'Delivered'
FROM freight_shipments
WHERE tracking_code = 'TRK-5002';

COMMIT;

-- Step 2: verified audit trail
SELECT
    audit_id,
    shipment_id,
    old_status,
    new_status,
    modified_by,
    modified_at
FROM shipment_audit_log
ORDER BY audit_id;