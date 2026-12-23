USE retail;
-- 0. TABLE REVIEW (evidence for report; created from raw_, raw remains unaltered)
DROP TABLE IF EXISTS review_dup_transactions;
CREATE TABLE review_dup_transactions AS
SELECT t.* FROM raw_salestransactions t
JOIN (SELECT TRIM(TransactionID) AS tid, COUNT(*) AS n
      FROM raw_salestransactions GROUP BY TRIM(TransactionID)) d
  ON d.tid = TRIM(t.TransactionID) AND d.n > 1
ORDER BY t.TransactionID;

DROP TABLE IF EXISTS review_dup_footfall;
CREATE TABLE review_dup_footfall AS
SELECT f.* FROM raw_storefootfall f
JOIN (SELECT TRIM(StoreID) AS s, TRIM(ObservationDate) AS d, TRIM(HourOfDay) AS h, COUNT(*) AS n
      FROM raw_storefootfall GROUP BY TRIM(StoreID), TRIM(ObservationDate), TRIM(HourOfDay)) k
  ON TRIM(f.StoreID) = k.s AND TRIM(f.ObservationDate) = k.d AND TRIM(f.HourOfDay) = k.h AND k.n > 1
ORDER BY f.StoreID, f.ObservationDate, f.HourOfDay;

DROP TABLE IF EXISTS review_bad_timestamp_transactions;
CREATE TABLE review_bad_timestamp_transactions AS
SELECT * FROM raw_salestransactions
WHERE CASE WHEN TRIM(TransactionDateTime) REGEXP '^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2}$' THEN STR_TO_DATE(TRIM(TransactionDateTime), '%Y-%m-%d %H:%i:%s') END IS NULL
   OR YEAR(CASE WHEN TRIM(TransactionDateTime) REGEXP '^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2}$' THEN STR_TO_DATE(TRIM(TransactionDateTime), '%Y-%m-%d %H:%i:%s') END) <> 2025;

DROP TABLE IF EXISTS review_orphan_lineitems_product;
CREATE TABLE review_orphan_lineitems_product AS
SELECT li.* FROM raw_saleslineitems li
LEFT JOIN raw_products p ON p.ProductID = TRIM(li.ProductID)
WHERE p.ProductID IS NULL;

DROP TABLE IF EXISTS review_bad_shifts;
CREATE TABLE review_bad_shifts AS
SELECT * FROM raw_staffshifts
WHERE CAST(AbsentHours AS DECIMAL(14,4)) < 0
   OR ABS(CAST(WorkedHours AS DECIMAL(14,4))
        - (CAST(ScheduledHours AS DECIMAL(14,4)) - CAST(AbsentHours AS DECIMAL(14,4))
           + CAST(OvertimeHours AS DECIMAL(14,4)))) > 0.01;
           
-- INSPECT THE REVIEW TABLES (decide before moving on):
-- (a) Duplicate TransactionID: if all copies are identical, keeping one is safe. If they differ, review them.
SELECT TransactionID, COUNT(*) AS n,
       COUNT(DISTINCT CONCAT_WS('|', StoreID, TransactionDateTime, TransactionType, OriginalTransactionID)) AS distinct_content_versions
FROM review_dup_transactions GROUP BY TransactionID;

-- (b) Duplicate footfall: distinct_value_versions > 1 means the VisitorCount values conflict.
SELECT StoreID, ObservationDate, HourOfDay, COUNT(*) AS n,
       COUNT(DISTINCT VisitorCount) AS distinct_value_versions, GROUP_CONCAT(VisitorCount) AS visitor_values
FROM review_dup_footfall GROUP BY StoreID, ObservationDate, HourOfDay;

-- (c) Problem shifts: is the negative absence just a sign error?
--     (proven if making AbsentHours positive makes the WorkedHours formula match)
SELECT ShiftID, EmployeeID, ScheduledHours, AbsentHours, OvertimeHours, WorkedHours,
       ABS(CAST(WorkedHours AS DECIMAL(14,4)) - (CAST(ScheduledHours AS DECIMAL(14,4))
           - ABS(CAST(AbsentHours AS DECIMAL(14,4))) + CAST(OvertimeHours AS DECIMAL(14,4)))) <= 0.01 AS matches_if_absent_made_positive
FROM review_bad_shifts;

-- (d) Orphan products: are they only format variants of valid IDs?
SELECT TRIM(ProductID) AS product_id_orphan, COUNT(*) AS n FROM review_orphan_lineitems_product GROUP BY 1;

-- (e) Two independent estimates of the true absence for each problem shift
--     (valid when each employee has exactly one problem shift). If both columns agree, the restatement is well supported.
SELECT b.ShiftID, b.EmployeeID,
       CAST(b.ScheduledHours AS DECIMAL(10,2)) + CAST(b.OvertimeHours AS DECIMAL(10,2)) - CAST(b.WorkedHours AS DECIMAL(10,2)) AS absent_implied_by_worked_hours,
       CAST(e.Task2AbsentHours2025 AS DECIMAL(12,2)) - (
         SELECT COALESCE(SUM(CAST(o.AbsentHours AS DECIMAL(10,2))), 0)
         FROM raw_staffshifts o
         WHERE TRIM(o.EmployeeID) = TRIM(b.EmployeeID) AND o.ShiftID <> b.ShiftID) AS absent_implied_by_employee_total
FROM review_bad_shifts b
JOIN raw_employees e ON e.EmployeeID = TRIM(b.EmployeeID);

-- 1. clean_stores
DROP TABLE IF EXISTS clean_stores;
CREATE TABLE clean_stores (
  StoreID        VARCHAR(50)  NOT NULL PRIMARY KEY,
  StoreName      VARCHAR(150),
  City           VARCHAR(100),
  Province       VARCHAR(20),
  BusinessUnit   VARCHAR(100),
  Division       VARCHAR(100),
  FloorAreaSqFt  INT,
  OpeningHour    TINYINT,
  ClosingHour    TINYINT
);

INSERT INTO clean_stores
SELECT StoreID_c, StoreName, City, Province, BusinessUnit, Division,
       CASE WHEN TRIM(FloorAreaSqFt) REGEXP '^[0-9]+([.][0-9]+)?$' THEN CAST(TRIM(FloorAreaSqFt) AS DECIMAL(12,2)) END,
       CASE WHEN TRIM(OpeningHour)   REGEXP '^[0-9]+$' THEN CAST(TRIM(OpeningHour) AS UNSIGNED) END,
       CASE WHEN TRIM(ClosingHour)   REGEXP '^[0-9]+$' THEN CAST(TRIM(ClosingHour) AS UNSIGNED) END
FROM (
  SELECT r.*, TRIM(StoreID) AS StoreID_c,
         ROW_NUMBER() OVER (PARTITION BY TRIM(StoreID) ORDER BY StoreID) AS rn
  FROM raw_stores r
  WHERE StoreID IS NOT NULL AND TRIM(StoreID) <> ''
) x
WHERE rn = 1;

-- 2. clean_products
DROP TABLE IF EXISTS clean_products;
CREATE TABLE clean_products (
  ProductID            VARCHAR(50) NOT NULL PRIMARY KEY,
  ProductName          VARCHAR(250),
  Category             VARCHAR(100),
  StandardUnitCostCAD  DECIMAL(12,4),
  ListPriceCAD         DECIMAL(12,4)
);

INSERT INTO clean_products
SELECT ProductID_c, TRIM(ProductName), COALESCE(cat.canon, TRIM(Category)),   -- category spelling standardized
       CASE WHEN TRIM(StandardUnitCostCAD) REGEXP '^-?[0-9]+([.][0-9]+)?$' THEN CAST(TRIM(StandardUnitCostCAD) AS DECIMAL(12,4)) END,
       CASE WHEN TRIM(ListPriceCAD)        REGEXP '^-?[0-9]+([.][0-9]+)?$' THEN CAST(TRIM(ListPriceCAD) AS DECIMAL(12,4)) END
FROM (
  SELECT r.*, TRIM(ProductID) AS ProductID_c,
         ROW_NUMBER() OVER (PARTITION BY TRIM(ProductID) ORDER BY ProductID) AS rn
  FROM raw_products r
  WHERE ProductID IS NOT NULL AND TRIM(ProductID) <> ''
) x
LEFT JOIN (
  -- most frequent spelling per category (e.g. 'Electronics' wins over 'electronics')
  SELECT k, canon FROM (
    SELECT LOWER(TRIM(Category)) AS k, TRIM(Category) AS canon,
           ROW_NUMBER() OVER (PARTITION BY LOWER(TRIM(Category)) ORDER BY COUNT(*) DESC, TRIM(Category)) AS rk
    FROM raw_products
    WHERE Category IS NOT NULL AND TRIM(Category) <> ''
    GROUP BY LOWER(TRIM(Category)), TRIM(Category)
  ) c WHERE rk = 1
) cat ON cat.k = LOWER(TRIM(x.Category))
WHERE x.rn = 1;

-- 3. clean_employees   
-- (blank Gender is KEPT: the data dictionary says blanks are expected)
DROP TABLE IF EXISTS clean_employees;
CREATE TABLE clean_employees (
  EmployeeID               VARCHAR(50) NOT NULL PRIMARY KEY,
  SourceRecordID           VARCHAR(50),
  StoreID                  VARCHAR(50) NOT NULL,
  Department               VARCHAR(100),
  JobTitle                 VARCHAR(150),
  Gender                   VARCHAR(30),
  BirthDate                DATE,
  HireDate                 DATE,
  AgeYears                 INT,
  LengthOfServiceYears     DECIMAL(8,2),
  EmploymentType           VARCHAR(30),
  HourlyRateCAD            DECIMAL(10,2),
  Task1ScheduledHours2025  DECIMAL(12,2),
  Task1AbsentHours         DECIMAL(12,2),
  Task1AbsenceRate         DECIMAL(8,4),
  Task2ScheduledHours2025  DECIMAL(12,2),
  Task2AbsentHours2025     DECIMAL(12,2),
  AbsenceValueBasis        VARCHAR(100)
);

INSERT INTO clean_employees
SELECT EmployeeID_c, TRIM(SourceRecordID), StoreID_c, TRIM(Department), TRIM(JobTitle), TRIM(Gender),
       STR_TO_DATE(NULLIF(TRIM(BirthDate),''), '%Y-%m-%d'),   -- date format was checked in profiling section D
       STR_TO_DATE(NULLIF(TRIM(HireDate),''),  '%Y-%m-%d'),
       CASE WHEN TRIM(AgeYears) REGEXP '^[0-9]+$' THEN CAST(TRIM(AgeYears) AS UNSIGNED) END,
       CASE WHEN TRIM(LengthOfServiceYears) REGEXP '^-?[0-9]+([.][0-9]+)?$' THEN CAST(TRIM(LengthOfServiceYears) AS DECIMAL(8,2)) END,
       TRIM(EmploymentType),
       CASE WHEN TRIM(HourlyRateCAD) REGEXP '^-?[0-9]+([.][0-9]+)?$' THEN CAST(TRIM(HourlyRateCAD) AS DECIMAL(10,2)) END,
       CASE WHEN TRIM(Task1ScheduledHours2025) REGEXP '^-?[0-9]+([.][0-9]+)?$' THEN CAST(TRIM(Task1ScheduledHours2025) AS DECIMAL(12,2)) END,
       CASE WHEN TRIM(Task1AbsentHours)        REGEXP '^-?[0-9]+([.][0-9]+)?$' THEN CAST(TRIM(Task1AbsentHours) AS DECIMAL(12,2)) END,
       CASE WHEN TRIM(Task1AbsenceRate)        REGEXP '^-?[0-9]+([.][0-9]+)?$' THEN CAST(TRIM(Task1AbsenceRate) AS DECIMAL(8,4)) END,
       CASE WHEN TRIM(Task2ScheduledHours2025) REGEXP '^-?[0-9]+([.][0-9]+)?$' THEN CAST(TRIM(Task2ScheduledHours2025) AS DECIMAL(12,2)) END,
       CASE WHEN TRIM(Task2AbsentHours2025)    REGEXP '^-?[0-9]+([.][0-9]+)?$' THEN CAST(TRIM(Task2AbsentHours2025) AS DECIMAL(12,2)) END,
       TRIM(AbsenceValueBasis)
FROM (
  SELECT r.*, TRIM(EmployeeID) AS EmployeeID_c, TRIM(StoreID) AS StoreID_c,
         ROW_NUMBER() OVER (PARTITION BY TRIM(EmployeeID) ORDER BY EmployeeID) AS rn
  FROM raw_employees r
  WHERE EmployeeID IS NOT NULL AND TRIM(EmployeeID) <> ''
) x
WHERE rn = 1
  AND StoreID_c IN (SELECT StoreID FROM clean_stores);          -- drop orphans
  
-- 4. clean_salestransactions
DROP TABLE IF EXISTS clean_salestransactions;
CREATE TABLE clean_salestransactions (
  TransactionID          VARCHAR(50) NOT NULL PRIMARY KEY,
  StoreID                VARCHAR(50) NOT NULL,
  TxnDateTime            DATETIME    NOT NULL,
  TxnDate                DATE        NOT NULL,
  TxnHour                TINYINT     NOT NULL,
  TransactionType        VARCHAR(20) NOT NULL,
  OriginalTransactionID  VARCHAR(50)
);

INSERT INTO clean_salestransactions
SELECT TransactionID_c, StoreID_c, dt, DATE(dt), HOUR(dt), TRIM(TransactionType),
       NULLIF(TRIM(OriginalTransactionID), '')
FROM (
  SELECT r.*, TRIM(TransactionID) AS TransactionID_c, TRIM(StoreID) AS StoreID_c,
         CASE WHEN TRIM(TransactionDateTime) REGEXP '^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2}$' THEN STR_TO_DATE(TRIM(TransactionDateTime), '%Y-%m-%d %H:%i:%s') END AS dt,
         -- duplicate TransactionID: prefer the row with a valid timestamp
         ROW_NUMBER() OVER (PARTITION BY TRIM(TransactionID)
                            ORDER BY (CASE WHEN TRIM(TransactionDateTime) REGEXP '^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2}$' THEN STR_TO_DATE(TRIM(TransactionDateTime), '%Y-%m-%d %H:%i:%s') END IS NULL), TransactionDateTime) AS rn
  FROM raw_salestransactions r
  WHERE TransactionID IS NOT NULL AND TRIM(TransactionID) <> ''
) x
WHERE rn = 1
  AND dt IS NOT NULL AND YEAR(dt) = 2025                         -- valid timestamp and year 2025
  AND TRIM(TransactionType) IN ('Sale', 'Return')
  AND StoreID_c IN (SELECT StoreID FROM clean_stores);
  
-- 5. clean_saleslineitems
DROP TABLE IF EXISTS clean_saleslineitems;
CREATE TABLE clean_saleslineitems (
  SalesLineID          VARCHAR(50) NOT NULL PRIMARY KEY,
  TransactionID        VARCHAR(50) NOT NULL,
  ProductID            VARCHAR(50) NOT NULL,
  Quantity             INT         NOT NULL,
  UnitPriceCAD         DECIMAL(12,4) NOT NULL,
  DiscountAmountCAD    DECIMAL(12,4) NOT NULL,
  UnitCostAtSaleCAD    DECIMAL(12,4) NOT NULL,
  OriginalSalesLineID  VARCHAR(50),
  INDEX idx_li_txn (TransactionID),
  INDEX idx_li_prod (ProductID)
);

-- This is the largest table (about 2.4M rows), so it is loaded in 4 batches to avoid
-- "Error 2013: Lost connection to MySQL server during query".
SET @n = 4;
SET @k = 3;
-- Batch 2 and 3 response Error 2013, but the actual and expected numbers ended up being the same.

INSERT INTO clean_saleslineitems
SELECT x.SalesLineID_c, x.TransactionID_c, x.ProductID_c, x.qty, x.price, COALESCE(x.disc, 0), x.cost,
       NULLIF(TRIM(x.OriginalSalesLineID), '')
FROM (
  SELECT r.OriginalSalesLineID,
         TRIM(r.SalesLineID) AS SalesLineID_c, TRIM(r.TransactionID) AS TransactionID_c, TRIM(r.ProductID) AS ProductID_c,
         CASE WHEN TRIM(r.Quantity)          REGEXP '^-?[0-9]+([.][0-9]+)?$' THEN CAST(TRIM(r.Quantity) AS DECIMAL(14,4)) END AS qty,
         CASE WHEN TRIM(r.UnitPriceCAD)      REGEXP '^-?[0-9]+([.][0-9]+)?$' THEN CAST(TRIM(r.UnitPriceCAD) AS DECIMAL(14,4)) END AS price,
         CASE WHEN TRIM(r.DiscountAmountCAD) REGEXP '^-?[0-9]+([.][0-9]+)?$' THEN CAST(TRIM(r.DiscountAmountCAD) AS DECIMAL(14,4)) END AS disc,
         CASE WHEN TRIM(r.UnitCostAtSaleCAD) REGEXP '^-?[0-9]+([.][0-9]+)?$' THEN CAST(TRIM(r.UnitCostAtSaleCAD) AS DECIMAL(14,4)) END AS cost
  FROM raw_saleslineitems r
  WHERE r.SalesLineID IS NOT NULL AND TRIM(r.SalesLineID) <> ''
    AND MOD(CRC32(r.SalesLineID), @n) = @k              -- current batch
) x
JOIN clean_salestransactions t ON t.TransactionID = x.TransactionID_c   -- drops orphan transactions
JOIN clean_products          p ON p.ProductID     = x.ProductID_c       -- drops orphan products
WHERE x.qty   IS NOT NULL AND x.qty <> 0
  AND x.price IS NOT NULL AND x.price >= 0
  AND x.cost  IS NOT NULL AND x.cost  >= 0;

-- Total Cleaning data for lineitems
SELECT COUNT(*) AS total_clean_lineitems
FROM clean_saleslineitems;

-- Validation of every batch
SELECT
    MOD(CRC32(r.SalesLineID), 4) AS batch_number,
    COUNT(*) AS total_rows
FROM clean_saleslineitems c
JOIN raw_saleslineitems r
    ON c.SalesLineID = TRIM(r.SalesLineID)
GROUP BY MOD(CRC32(r.SalesLineID), 4)
ORDER BY batch_number;

-- 6. clean_staffshifts
DROP TABLE IF EXISTS clean_staffshifts;
CREATE TABLE clean_staffshifts (
  ShiftID         VARCHAR(50) NOT NULL PRIMARY KEY,
  EmployeeID      VARCHAR(50) NOT NULL,
  StoreID         VARCHAR(50) NOT NULL,
  ShiftDate       DATE        NOT NULL,
  StartTime       TIME        NOT NULL,
  EndTime         TIME        NOT NULL,
  ScheduledHours  DECIMAL(8,2) NOT NULL,
  WorkedHours     DECIMAL(8,2) NOT NULL,
  AbsentHours     DECIMAL(8,2) NOT NULL,
  OvertimeHours   DECIMAL(8,2) NOT NULL,
  LabourCostCAD   DECIMAL(12,2) NOT NULL,
  WorkedFormulaOK TINYINT NOT NULL,
  AbsentCorrected TINYINT NOT NULL,   -- 1 = negative AbsentHours restated as ScheduledHours + OvertimeHours - WorkedHours
  INDEX idx_sh_store_date (StoreID, ShiftDate),
  INDEX idx_sh_emp (EmployeeID)
);

INSERT INTO clean_staffshifts
SELECT ShiftID_c, EmployeeID_c, StoreID_c, sd, st, et, sched, worked, abs_h, ot, cost,
       ABS(worked - (sched - abs_h + ot)) <= 0.01,
       abs_h <> abs_raw
FROM (
  SELECT y.*,
         -- Profiling showed the negative AbsentHours values are NOT simple sign errors (ABS() does not fix them),
         -- but WorkedHours is consistent with a valid absence. So a negative absence is restated from the
         -- data-dictionary formula: Absent = Scheduled + Overtime - Worked.
         -- Accepted only if the result lies within [0, ScheduledHours]; otherwise the row stays invalid and is removed.
         CASE WHEN abs_raw < 0 AND (sched + ot - worked) BETWEEN 0 AND sched
              THEN sched + ot - worked ELSE abs_raw END AS abs_h
  FROM (
    SELECT r.*, TRIM(ShiftID) AS ShiftID_c, TRIM(EmployeeID) AS EmployeeID_c, TRIM(StoreID) AS StoreID_c,
           STR_TO_DATE(TRIM(ShiftDate), '%Y-%m-%d') AS sd,
           TIME(STR_TO_DATE(TRIM(StartTime), '%H:%i')) AS st,
           TIME(STR_TO_DATE(TRIM(EndTime),   '%H:%i')) AS et,
           CASE WHEN TRIM(ScheduledHours) REGEXP '^-?[0-9]+([.][0-9]+)?$' THEN CAST(TRIM(ScheduledHours) AS DECIMAL(10,2)) END AS sched,
           CASE WHEN TRIM(WorkedHours)    REGEXP '^-?[0-9]+([.][0-9]+)?$' THEN CAST(TRIM(WorkedHours) AS DECIMAL(10,2)) END AS worked,
           CASE WHEN TRIM(AbsentHours)    REGEXP '^-?[0-9]+([.][0-9]+)?$' THEN CAST(TRIM(AbsentHours) AS DECIMAL(10,2)) END AS abs_raw,
           CASE WHEN TRIM(OvertimeHours)  REGEXP '^-?[0-9]+([.][0-9]+)?$' THEN CAST(TRIM(OvertimeHours) AS DECIMAL(10,2)) END AS ot,
           CASE WHEN TRIM(LabourCostCAD)  REGEXP '^-?[0-9]+([.][0-9]+)?$' THEN CAST(TRIM(LabourCostCAD) AS DECIMAL(12,2)) END AS cost,
           ROW_NUMBER() OVER (PARTITION BY TRIM(ShiftID) ORDER BY ShiftID) AS rn
    FROM raw_staffshifts r
    WHERE ShiftID IS NOT NULL AND TRIM(ShiftID) <> ''
  ) y
) x
WHERE rn = 1
  AND sd IS NOT NULL AND YEAR(sd) = 2025
  AND st IS NOT NULL AND et IS NOT NULL
  AND sched BETWEEN 0 AND 16 AND worked BETWEEN 0 AND 24
  AND abs_h >= 0 AND abs_h <= sched
  AND ot >= 0 AND cost >= 0
  AND EmployeeID_c IN (SELECT EmployeeID FROM clean_employees)
  AND StoreID_c    IN (SELECT StoreID FROM clean_stores);

-- Business rule: at most 1 shift per employee per day.
-- If this statement fails with "Duplicate entry", there is a violation: review it first
-- (see profiling section B), decide which row to keep, and document the decision in the log.
ALTER TABLE clean_staffshifts ADD UNIQUE INDEX uq_emp_day (EmployeeID, ShiftDate);

-- 7. clean_storefootfall
DROP TABLE IF EXISTS clean_storefootfall;
CREATE TABLE clean_storefootfall (
  StoreID          VARCHAR(50) NOT NULL,
  ObservationDate  DATE        NOT NULL,
  HourOfDay        TINYINT     NOT NULL,
  VisitorCount     INT         NULL,   -- NULL = missing data (NOT 0); the hour row is kept but excluded from conversion/coverage calculations
  PRIMARY KEY (StoreID, ObservationDate, HourOfDay)
);

INSERT INTO clean_storefootfall
SELECT StoreID_c, od, hr, vis
FROM (
  SELECT r.*, TRIM(StoreID) AS StoreID_c,
         STR_TO_DATE(TRIM(ObservationDate), '%Y-%m-%d') AS od,
         CASE WHEN TRIM(HourOfDay)    REGEXP '^[0-9]+$'   THEN CAST(TRIM(HourOfDay) AS UNSIGNED) END AS hr,
         CASE WHEN TRIM(VisitorCount) REGEXP '^-?[0-9]+$' THEN CAST(TRIM(VisitorCount) AS SIGNED) END AS vis,
         -- duplicate composite key: prefer the row whose VisitorCount is a valid number
         ROW_NUMBER() OVER (PARTITION BY TRIM(StoreID), TRIM(ObservationDate), TRIM(HourOfDay)
                            ORDER BY COALESCE(TRIM(VisitorCount) REGEXP '^-?[0-9]+$', 0) DESC) AS rn
  FROM raw_storefootfall r
) x
WHERE rn = 1
  AND od IS NOT NULL AND YEAR(od) = 2025
  AND hr BETWEEN 0 AND 23
  AND (vis IS NULL OR vis >= 0)
  AND StoreID_c IN (SELECT StoreID FROM clean_stores);
  
-- 8. Relationships (foreign keys). Safe because orphans were removed above.
SET SESSION net_read_timeout = 3600;
SET SESSION net_write_timeout = 3600;
SET SESSION foreign_key_checks = 0;
ALTER TABLE clean_employees         ADD CONSTRAINT fk_emp_store  FOREIGN KEY (StoreID)       REFERENCES clean_stores(StoreID);
ALTER TABLE clean_salestransactions ADD CONSTRAINT fk_txn_store  FOREIGN KEY (StoreID)       REFERENCES clean_stores(StoreID);
ALTER TABLE clean_saleslineitems    ADD CONSTRAINT fk_li_txn     FOREIGN KEY (TransactionID) REFERENCES clean_salestransactions(TransactionID);
ALTER TABLE clean_saleslineitems    ADD CONSTRAINT fk_li_prod    FOREIGN KEY (ProductID)     REFERENCES clean_products(ProductID);
ALTER TABLE clean_staffshifts       ADD CONSTRAINT fk_sh_emp     FOREIGN KEY (EmployeeID)    REFERENCES clean_employees(EmployeeID);
ALTER TABLE clean_staffshifts       ADD CONSTRAINT fk_sh_store   FOREIGN KEY (StoreID)       REFERENCES clean_stores(StoreID);
ALTER TABLE clean_storefootfall     ADD CONSTRAINT fk_ff_store   FOREIGN KEY (StoreID)       REFERENCES clean_stores(StoreID);

SET SESSION foreign_key_checks = 1;

-- Extra index for analysis
ALTER TABLE clean_salestransactions ADD INDEX idx_txn_store_date (StoreID, TxnDate, TxnHour);

-- 8b. Relationship check: every child row must have a parent (expected: 0 orphans everywhere)
SELECT 'employees -> stores' AS relationship, COUNT(*) AS orphan_rows
FROM clean_employees c LEFT JOIN clean_stores p ON p.StoreID = c.StoreID WHERE p.StoreID IS NULL
UNION ALL
SELECT 'transactions -> stores', COUNT(*)
FROM clean_salestransactions c LEFT JOIN clean_stores p ON p.StoreID = c.StoreID WHERE p.StoreID IS NULL
UNION ALL
SELECT 'lineitems -> transactions', COUNT(*)
FROM clean_saleslineitems c LEFT JOIN clean_salestransactions p ON p.TransactionID = c.TransactionID WHERE p.TransactionID IS NULL
UNION ALL
SELECT 'lineitems -> products', COUNT(*)
FROM clean_saleslineitems c LEFT JOIN clean_products p ON p.ProductID = c.ProductID WHERE p.ProductID IS NULL
UNION ALL
SELECT 'shifts -> employees', COUNT(*)
FROM clean_staffshifts c LEFT JOIN clean_employees p ON p.EmployeeID = c.EmployeeID WHERE p.EmployeeID IS NULL
UNION ALL
SELECT 'shifts -> stores', COUNT(*)
FROM clean_staffshifts c LEFT JOIN clean_stores p ON p.StoreID = c.StoreID WHERE p.StoreID IS NULL
UNION ALL
SELECT 'footfall -> stores', COUNT(*)
FROM clean_storefootfall c LEFT JOIN clean_stores p ON p.StoreID = c.StoreID WHERE p.StoreID IS NULL;

-- Which constraints exist now (should list 7 foreign keys)
SELECT TABLE_NAME, CONSTRAINT_NAME FROM information_schema.TABLE_CONSTRAINTS
WHERE CONSTRAINT_SCHEMA = 'retail' AND CONSTRAINT_TYPE = 'FOREIGN KEY' ORDER BY TABLE_NAME;

-- 9. CLEANING LOG: raw vs clean row counts per table (automatic)
DROP TABLE IF EXISTS cleaning_log;
CREATE TABLE cleaning_log (
  table_name VARCHAR(50), raw_rows INT, clean_rows INT, rows_removed INT, note VARCHAR(300)
);

INSERT INTO cleaning_log
SELECT 'stores', (SELECT COUNT(*) FROM raw_stores), (SELECT COUNT(*) FROM clean_stores), NULL, 'deduplicated on key; rows with blank StoreID removed' UNION ALL
SELECT 'products', (SELECT COUNT(*) FROM raw_products), (SELECT COUNT(*) FROM clean_products), NULL, 'deduplicated on key; Category spelling standardized (e.g. electronics -> Electronics)' UNION ALL
SELECT 'employees', (SELECT COUNT(*) FROM raw_employees), (SELECT COUNT(*) FROM clean_employees), NULL, 'deduplicated on key; orphan stores removed; blank gender kept' UNION ALL
SELECT 'salestransactions', (SELECT COUNT(*) FROM raw_salestransactions), (SELECT COUNT(*) FROM clean_salestransactions), NULL, 'deduplicated on key; invalid or non-2025 timestamps removed; types other than Sale/Return removed; orphan stores removed' UNION ALL
SELECT 'saleslineitems', (SELECT COUNT(*) FROM raw_saleslineitems), (SELECT COUNT(*) FROM clean_saleslineitems), NULL, 'deduplicated on key; qty=0, negative price/cost or non-numeric values removed; orphan transactions/products removed; blank discount = 0' UNION ALL
SELECT 'staffshifts', (SELECT COUNT(*) FROM raw_staffshifts), (SELECT COUNT(*) FROM clean_staffshifts), NULL, 'deduplicated on key; invalid dates/times, out-of-range hours, absent>scheduled, orphans removed; negative absence restated from WorkedHours (AbsentCorrected)' UNION ALL
SELECT 'storefootfall', (SELECT COUNT(*) FROM raw_storefootfall), (SELECT COUNT(*) FROM clean_storefootfall), NULL, 'deduplicated on composite key (valid value preferred); invalid dates/hours, negative visitors, orphans removed; blank VisitorCount kept as NULL';

SET SQL_SAFE_UPDATES = 0;
UPDATE cleaning_log SET rows_removed = raw_rows - clean_rows;
SET SQL_SAFE_UPDATES = 1;

SELECT * FROM cleaning_log;

-- Shifts whose Worked formula does not match (kept but flagged)
SELECT COUNT(*) AS shifts_formula_mismatch FROM clean_staffshifts WHERE WorkedFormulaOK = 0;

-- 10. POST-CLEANING VERIFICATION (results go into the report)
-- V1. Gross sales value LOST because of invalid timestamps / orphan products (size of the impact)
SELECT 'invalid timestamp' AS reason, COUNT(DISTINCT t.TransactionID) AS transactions, COUNT(li.SalesLineID) AS line_rows,
       SUM(ABS(CAST(li.Quantity AS DECIMAL(14,4))) * CAST(li.UnitPriceCAD AS DECIMAL(14,4))) AS gross_value_cad
FROM review_bad_timestamp_transactions t
JOIN raw_saleslineitems li ON TRIM(li.TransactionID) = TRIM(t.TransactionID)
UNION ALL
SELECT 'orphan product', COUNT(DISTINCT TRIM(TransactionID)), COUNT(*),
       SUM(ABS(CAST(Quantity AS DECIMAL(14,4))) * CAST(UnitPriceCAD AS DECIMAL(14,4)))
FROM review_orphan_lineitems_product;

-- V2. Re-run the Employees vs clean_staffshifts reconciliation (expected: 0)
WITH s AS (SELECT EmployeeID, SUM(ScheduledHours) AS sched, SUM(AbsentHours) AS absent
           FROM clean_staffshifts GROUP BY EmployeeID)
SELECT COUNT(*) AS employees_mismatch
FROM clean_employees e JOIN s ON s.EmployeeID = e.EmployeeID
WHERE ABS(e.Task2ScheduledHours2025 - s.sched)  > 0.5
   OR ABS(e.Task2AbsentHours2025    - s.absent) > 0.5;

-- V3. Footfall completeness: expected 4380 rows per store (365 days x 12 hours, 08:00-19:59)
SELECT StoreID, COUNT(*) AS hours_recorded, SUM(VisitorCount IS NULL) AS hours_visitor_missing
FROM clean_storefootfall GROUP BY StoreID ORDER BY StoreID;

-- V4. Categories after standardization (there must be no duplicate spellings)
SELECT Category, COUNT(*) AS n FROM clean_products GROUP BY Category ORDER BY Category;

-- V5. Are the "same content, different ID" transactions real duplicates? Compare BASKET CONTENT.
--     0 = no twin transactions (the similarity is only a timestamp coincidence). Delete nothing if 0.
WITH basket AS (
  SELECT t.TransactionID, t.StoreID, t.TxnDateTime, t.TransactionType,
         GROUP_CONCAT(CONCAT(li.ProductID, ':', li.Quantity) ORDER BY li.ProductID SEPARATOR '|') AS basket_content
  FROM clean_salestransactions t
  JOIN clean_saleslineitems li ON li.TransactionID = t.TransactionID
  GROUP BY t.TransactionID, t.StoreID, t.TxnDateTime, t.TransactionType)
SELECT COUNT(*) AS duplicate_transaction_groups
FROM (SELECT 1 FROM basket GROUP BY StoreID, TxnDateTime, TransactionType, basket_content HAVING COUNT(*) > 1) k;

-- V6. Returns must point to an existing original sale line and must not exceed the quantity sold.
--     Expected: Sale -> every row in no_orig_line; Return -> orig_line_not_found = 0 and return_qty_gt_sold = 0.
SELECT t.TransactionType,
       SUM(li.OriginalSalesLineID IS NULL)                                           AS no_orig_line,
       SUM(li.OriginalSalesLineID IS NOT NULL AND o.SalesLineID IS NULL)             AS orig_line_not_found,
       SUM(o.SalesLineID IS NOT NULL AND ABS(li.Quantity) > o.Quantity)              AS return_qty_gt_sold,
       COUNT(*)                                                                       AS n
FROM clean_saleslineitems li
JOIN clean_salestransactions t ON t.TransactionID = li.TransactionID
LEFT JOIN clean_saleslineitems o ON o.SalesLineID = li.OriginalSalesLineID
GROUP BY t.TransactionType;

-- V7. Quantity sign in the clean table (expected: Sale only positive, Return only negative)
SELECT t.TransactionType, SUM(li.Quantity > 0) AS qty_positive, SUM(li.Quantity < 0) AS qty_negative
FROM clean_saleslineitems li JOIN clean_salestransactions t ON t.TransactionID = li.TransactionID
GROUP BY t.TransactionType;

-- V8. Labour cost check for the corrected shifts:
--     LabourCostCAD should equal (Scheduled - Absent) * rate + Overtime * rate * 1.5 (data-dictionary formula).
--     cost_matches = 1 on every row confirms the restated AbsentHours.
SELECT s.ShiftID, s.EmployeeID, s.ScheduledHours, s.AbsentHours, s.OvertimeHours, s.WorkedHours, s.LabourCostCAD,
       ROUND((s.ScheduledHours - s.AbsentHours) * e.HourlyRateCAD + s.OvertimeHours * e.HourlyRateCAD * 1.5, 2) AS expected_cost,
       ABS(s.LabourCostCAD - ((s.ScheduledHours - s.AbsentHours) * e.HourlyRateCAD + s.OvertimeHours * e.HourlyRateCAD * 1.5)) <= 0.02 AS cost_matches
FROM clean_staffshifts s
JOIN clean_employees e ON e.EmployeeID = s.EmployeeID
WHERE s.AbsentCorrected = 1;