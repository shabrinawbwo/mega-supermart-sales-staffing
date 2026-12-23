USE retail;
SET SESSION net_read_timeout = 3600;
SET SESSION net_write_timeout = 3600;

-- 0. Helper table: hours of the day
DROP TABLE IF EXISTS ref_hours;
CREATE TABLE ref_hours (hour_of_day TINYINT NOT NULL PRIMARY KEY);
INSERT INTO ref_hours VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9),(10),(11),
                             (12),(13),(14),(15),(16),(17),(18),(19),(20),(21),(22),(23);

-- 1. mart_sales_store_hour   (grain: store x date x hour)

DROP TABLE IF EXISTS mart_sales_store_hour;
CREATE TABLE mart_sales_store_hour (
  StoreID             VARCHAR(50)   NOT NULL,
  TxnDate             DATE          NOT NULL,
  TxnHour             TINYINT       NOT NULL,
  sale_transactions   INT           NOT NULL,
  return_transactions INT           NOT NULL,
  net_units           INT           NOT NULL,
  gross_sales_cad     DECIMAL(16,4) NOT NULL,
  discount_cad        DECIMAL(16,4) NOT NULL,
  net_sales_cad       DECIMAL(16,4) NOT NULL,
  gross_profit_cad    DECIMAL(16,4) NOT NULL,
  PRIMARY KEY (StoreID, TxnDate, TxnHour)
);

INSERT INTO mart_sales_store_hour
SELECT tx.StoreID, tx.TxnDate, tx.TxnHour,
       tx.sale_transactions, tx.return_transactions,
       COALESCE(ln.net_units, 0), COALESCE(ln.gross_sales_cad, 0), COALESCE(ln.discount_cad, 0),
       COALESCE(ln.net_sales_cad, 0), COALESCE(ln.gross_profit_cad, 0)
FROM (
  SELECT StoreID, TxnDate, TxnHour,
         SUM(TransactionType = 'Sale')   AS sale_transactions,
         SUM(TransactionType = 'Return') AS return_transactions
  FROM clean_salestransactions
  GROUP BY StoreID, TxnDate, TxnHour
) tx
LEFT JOIN (
  SELECT t.StoreID, t.TxnDate, t.TxnHour,
         SUM(li.Quantity)                                                                    AS net_units,
         SUM(li.Quantity * li.UnitPriceCAD)                                                  AS gross_sales_cad,
         SUM(li.DiscountAmountCAD)                                                           AS discount_cad,
         SUM(li.Quantity * li.UnitPriceCAD - li.DiscountAmountCAD)                           AS net_sales_cad,
         SUM(li.Quantity * (li.UnitPriceCAD - li.UnitCostAtSaleCAD) - li.DiscountAmountCAD)  AS gross_profit_cad
  FROM clean_saleslineitems li
  JOIN clean_salestransactions t ON t.TransactionID = li.TransactionID
  GROUP BY t.StoreID, t.TxnDate, t.TxnHour
) ln ON ln.StoreID = tx.StoreID AND ln.TxnDate = tx.TxnDate AND ln.TxnHour = tx.TxnHour;

-- Double-counting proof: the mart must reproduce the line-level and transaction-level totals exactly.
SELECT (SELECT SUM(Quantity * UnitPriceCAD - DiscountAmountCAD) FROM clean_saleslineitems) AS line_level_net_sales,
       (SELECT SUM(net_sales_cad) FROM mart_sales_store_hour)                              AS mart_net_sales,
       (SELECT COUNT(*) FROM clean_salestransactions)                                      AS clean_transactions,
       (SELECT SUM(sale_transactions + return_transactions) FROM mart_sales_store_hour)    AS mart_transactions;

-- 2. mart_sales_store_day_category   (grain: store x date x product category)
DROP TABLE IF EXISTS mart_sales_store_day_category;
CREATE TABLE mart_sales_store_day_category (
  StoreID          VARCHAR(50)   NOT NULL,
  TxnDate          DATE          NOT NULL,
  Category         VARCHAR(100)  NOT NULL,
  net_units        INT           NOT NULL,
  net_sales_cad    DECIMAL(16,4) NOT NULL,
  gross_profit_cad DECIMAL(16,4) NOT NULL,
  PRIMARY KEY (StoreID, TxnDate, Category)
);

INSERT INTO mart_sales_store_day_category
SELECT t.StoreID, t.TxnDate, p.Category,
       SUM(li.Quantity),
       SUM(li.Quantity * li.UnitPriceCAD - li.DiscountAmountCAD),
       SUM(li.Quantity * (li.UnitPriceCAD - li.UnitCostAtSaleCAD) - li.DiscountAmountCAD)
FROM clean_saleslineitems li
JOIN clean_salestransactions t ON t.TransactionID = li.TransactionID
JOIN clean_products p          ON p.ProductID = li.ProductID
GROUP BY t.StoreID, t.TxnDate, p.Category;

-- Check: category mart total = hourly mart total
SELECT (SELECT SUM(net_sales_cad) FROM mart_sales_store_day_category) AS category_mart_net_sales,
       (SELECT SUM(net_sales_cad) FROM mart_sales_store_hour)         AS hourly_mart_net_sales;

-- 3. mart_labour_store_day   (grain: store x shift date)
DROP TABLE IF EXISTS mart_labour_store_day;
CREATE TABLE mart_labour_store_day (
  StoreID             VARCHAR(50)   NOT NULL,
  ShiftDate           DATE          NOT NULL,
  shifts              INT           NOT NULL,
  shifts_with_absence INT           NOT NULL,
  scheduled_hours     DECIMAL(12,2) NOT NULL,
  absent_hours        DECIMAL(12,2) NOT NULL,
  worked_hours        DECIMAL(12,2) NOT NULL,
  overtime_hours      DECIMAL(12,2) NOT NULL,
  labour_cost_cad     DECIMAL(14,2) NOT NULL,
  PRIMARY KEY (StoreID, ShiftDate)
);

INSERT INTO mart_labour_store_day
SELECT StoreID, ShiftDate, COUNT(*), SUM(AbsentHours > 0),
       SUM(ScheduledHours), SUM(AbsentHours), SUM(WorkedHours), SUM(OvertimeHours), SUM(LabourCostCAD)
FROM clean_staffshifts
GROUP BY StoreID, ShiftDate;

-- 4. mart_store_day   (grain: store x date)  -- sales + labour + footfall joined 1:1
DROP TABLE IF EXISTS mart_store_day;
CREATE TABLE mart_store_day AS
SELECT sp.StoreID, sp.CalDate,
       DAYNAME(sp.CalDate)              AS weekday_name,
       WEEKDAY(sp.CalDate)              AS weekday_num,          -- 0 = Monday
       DATE_FORMAT(sp.CalDate, '%Y-%m') AS month_key,
       COALESCE(s.sale_transactions, 0)   AS sale_transactions,
       COALESCE(s.return_transactions, 0) AS return_transactions,
       COALESCE(s.net_units, 0)           AS net_units,
       COALESCE(s.gross_sales_cad, 0)     AS gross_sales_cad,
       COALESCE(s.discount_cad, 0)        AS discount_cad,
       COALESCE(s.net_sales_cad, 0)       AS net_sales_cad,
       COALESCE(s.gross_profit_cad, 0)    AS gross_profit_cad,
       COALESCE(l.shifts, 0)              AS shifts,
       COALESCE(l.shifts_with_absence, 0) AS shifts_with_absence,
       COALESCE(l.scheduled_hours, 0)     AS scheduled_hours,
       COALESCE(l.absent_hours, 0)        AS absent_hours,
       COALESCE(l.worked_hours, 0)        AS worked_hours,
       COALESCE(l.overtime_hours, 0)      AS overtime_hours,
       COALESCE(l.labour_cost_cad, 0)     AS labour_cost_cad,
       f.visitors, f.hours_recorded, f.hours_visitor_missing,
       l.absent_hours   / NULLIF(l.scheduled_hours, 0) AS absence_rate,
       l.overtime_hours / NULLIF(l.worked_hours, 0)    AS overtime_rate,
       s.net_sales_cad  / NULLIF(l.worked_hours, 0)    AS net_sales_per_worked_hour,
       l.labour_cost_cad / NULLIF(s.net_sales_cad, 0)  AS labour_cost_pct_of_net_sales
FROM (SELECT StoreID, ObservationDate AS CalDate
      FROM clean_storefootfall GROUP BY StoreID, ObservationDate) sp
LEFT JOIN (SELECT StoreID, TxnDate,
                  SUM(sale_transactions) AS sale_transactions, SUM(return_transactions) AS return_transactions,
                  SUM(net_units) AS net_units, SUM(gross_sales_cad) AS gross_sales_cad, SUM(discount_cad) AS discount_cad,
                  SUM(net_sales_cad) AS net_sales_cad, SUM(gross_profit_cad) AS gross_profit_cad
           FROM mart_sales_store_hour GROUP BY StoreID, TxnDate) s
       ON s.StoreID = sp.StoreID AND s.TxnDate = sp.CalDate
LEFT JOIN mart_labour_store_day l
       ON l.StoreID = sp.StoreID AND l.ShiftDate = sp.CalDate
LEFT JOIN (SELECT StoreID, ObservationDate,
                  SUM(VisitorCount) AS visitors, COUNT(*) AS hours_recorded, SUM(VisitorCount IS NULL) AS hours_visitor_missing
           FROM clean_storefootfall GROUP BY StoreID, ObservationDate) f
       ON f.StoreID = sp.StoreID AND f.ObservationDate = sp.CalDate;

-- The primary key proves there is exactly one row per store-day (it fails if the joins duplicated anything).
ALTER TABLE mart_store_day ADD PRIMARY KEY (StoreID, CalDate);

-- Checks
SELECT COUNT(*) AS store_day_rows,
       SUM(net_sales_cad)   AS net_sales_cad,
       SUM(worked_hours)    AS worked_hours,
       SUM(labour_cost_cad) AS labour_cost_cad
FROM mart_store_day;
SELECT (SELECT SUM(WorkedHours)  FROM clean_staffshifts) AS shifts_worked_hours,
       (SELECT SUM(LabourCostCAD) FROM clean_staffshifts) AS shifts_labour_cost;

-- 5. Hourly staffing coverage
-- 5a. Assumption check: does the shift window (EndTime - StartTime) equal ScheduledHours + OvertimeHours?
SELECT ROUND(TIME_TO_SEC(TIMEDIFF(EndTime, StartTime)) / 3600 - (ScheduledHours + OvertimeHours), 2) AS window_minus_expected,
       COUNT(*) AS shifts
FROM clean_staffshifts
GROUP BY window_minus_expected
ORDER BY shifts DESC;

-- 5b. Staff per store-date-hour (grain: store x date x hour)
DROP TABLE IF EXISTS mart_staff_store_hour;
CREATE TABLE mart_staff_store_hour (
  StoreID          VARCHAR(50)   NOT NULL,
  ShiftDate        DATE          NOT NULL,
  hour_of_day      TINYINT       NOT NULL,
  shifts_in_hour   INT           NOT NULL,
  scheduled_staff  DECIMAL(10,4) NOT NULL,   -- person-equivalents on the schedule (before absence)
  effective_staff  DECIMAL(10,4) NOT NULL,   -- after spreading absence evenly across each shift
  PRIMARY KEY (StoreID, ShiftDate, hour_of_day)
);

INSERT INTO mart_staff_store_hour
SELECT x.StoreID, x.ShiftDate, x.hour_of_day,
       COUNT(*),
       SUM(x.overlap_hours),
       SUM(x.overlap_hours * x.presence_fraction)
FROM (
  SELECT sh.StoreID, sh.ShiftDate, r.hour_of_day,
         GREATEST(0, LEAST(TIME_TO_SEC(sh.EndTime) / 3600, r.hour_of_day + 1)
                     - GREATEST(TIME_TO_SEC(sh.StartTime) / 3600, r.hour_of_day)) AS overlap_hours,
         LEAST(1, sh.WorkedHours / NULLIF(TIME_TO_SEC(TIMEDIFF(sh.EndTime, sh.StartTime)) / 3600, 0)) AS presence_fraction
  FROM clean_staffshifts sh
  JOIN ref_hours r
    ON r.hour_of_day >= FLOOR(TIME_TO_SEC(sh.StartTime) / 3600)
   AND r.hour_of_day <  CEIL(TIME_TO_SEC(sh.EndTime) / 3600)
) x
WHERE x.overlap_hours > 0
GROUP BY x.StoreID, x.ShiftDate, x.hour_of_day;

SHOW WARNINGS;

-- 5c. Coverage vs customer demand (grain: store x date x hour; one row per footfall hour)
DROP TABLE IF EXISTS mart_coverage_store_hour;
CREATE TABLE mart_coverage_store_hour AS
SELECT z.*,
       z.visitors / NULLIF(z.scheduled_staff, 0)           AS visitors_per_scheduled_staff,
       z.visitors / NULLIF(z.effective_staff, 0)           AS visitors_per_effective_staff,
       z.sale_transactions / NULLIF(z.visitors, 0)         AS conversion_rate,
       CASE WHEN z.visitors IS NULL THEN NULL ELSE z.visitor_quintile = 5 END AS is_peak_hour
FROM (
  SELECT y.*,
         CASE WHEN y.visitors IS NULL THEN NULL
              ELSE NTILE(5) OVER (PARTITION BY y.StoreID, (y.visitors IS NULL) ORDER BY y.visitors) END AS visitor_quintile
  FROM (
    SELECT f.StoreID, f.ObservationDate AS CalDate, f.HourOfDay,
           DAYNAME(f.ObservationDate)              AS weekday_name,
           WEEKDAY(f.ObservationDate)              AS weekday_num,
           DATE_FORMAT(f.ObservationDate, '%Y-%m') AS month_key,
           f.VisitorCount                          AS visitors,
           COALESCE(st.scheduled_staff, 0)         AS scheduled_staff,
           COALESCE(st.effective_staff, 0)         AS effective_staff,
           COALESCE(sl.sale_transactions, 0)       AS sale_transactions,
           COALESCE(sl.net_sales_cad, 0)           AS net_sales_cad
    FROM clean_storefootfall f
    LEFT JOIN mart_staff_store_hour st
           ON st.StoreID = f.StoreID AND st.ShiftDate = f.ObservationDate AND st.hour_of_day = f.HourOfDay
    LEFT JOIN mart_sales_store_hour sl
           ON sl.StoreID = f.StoreID AND sl.TxnDate = f.ObservationDate AND sl.TxnHour = f.HourOfDay
  ) y
) z;

ALTER TABLE mart_coverage_store_hour ADD PRIMARY KEY (StoreID, CalDate, HourOfDay);

-- Checks 
SELECT COUNT(*) AS coverage_rows, SUM(is_peak_hour) AS peak_hours, SUM(visitors IS NULL) AS hours_visitor_missing
FROM mart_coverage_store_hour;
SELECT SUM(sale_transactions) AS sale_txns_in_footfall_hours,
       (SELECT SUM(sale_transactions) FROM mart_sales_store_hour) AS sale_txns_all_hours
FROM mart_coverage_store_hour;

-- check table
SELECT COUNT(*) AS store_hours_without_staff,
       SUM(visitors) AS visitors_in_those_hours,
       SUM(sale_transactions) AS sale_transactions_in_those_hours
FROM mart_coverage_store_hour
WHERE scheduled_staff = 0;

SELECT StoreID, CalDate, weekday_name, COUNT(*) AS hours,
       SUM(visitors) AS visitors, SUM(sale_transactions) AS sale_transactions
FROM mart_coverage_store_hour
WHERE scheduled_staff = 0
GROUP BY StoreID, CalDate, weekday_name
ORDER BY hours DESC, StoreID, CalDate
LIMIT 20;