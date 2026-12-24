USE retail;

-- 1. Store x day: sales trend, store comparison, staffing efficiency, absence/overtime vs performance, weekday view
DROP TABLE IF EXISTS export_store_day;
CREATE TABLE export_store_day AS
SELECT d.CalDate, d.month_key, d.weekday_num, d.weekday_name,
       d.StoreID, s.StoreName, s.City,
       d.sale_transactions, d.return_transactions, d.net_units,
       d.gross_sales_cad, d.discount_cad, d.net_sales_cad, d.gross_profit_cad,
       d.shifts, d.scheduled_hours, d.absent_hours, d.worked_hours, d.overtime_hours, d.labour_cost_cad,
       d.visitors, d.hours_visitor_missing
FROM mart_store_day d
JOIN clean_stores s ON s.StoreID = d.StoreID;

-- 2. Store x day x category: product-category comparison
DROP TABLE IF EXISTS export_category_day;
CREATE TABLE export_category_day AS
SELECT c.TxnDate AS CalDate, DATE_FORMAT(c.TxnDate, '%Y-%m') AS month_key,
       WEEKDAY(c.TxnDate) AS weekday_num, DAYNAME(c.TxnDate) AS weekday_name,
       c.StoreID, s.StoreName, c.Category,
       c.net_units, c.net_sales_cad, c.gross_profit_cad
FROM mart_sales_store_day_category c
JOIN clean_stores s ON s.StoreID = c.StoreID;

-- 3. Store x date x hour: weekday/hour demand heatmap, staffing coverage, peak periods, conversion
DROP TABLE IF EXISTS export_coverage_hour;
CREATE TABLE export_coverage_hour AS
SELECT h.CalDate, h.month_key, h.weekday_num, h.weekday_name, h.HourOfDay,
       h.StoreID, s.StoreName,
       h.visitors, h.sale_transactions, h.net_sales_cad,
       h.scheduled_staff, h.effective_staff,
       h.is_peak_hour
FROM mart_coverage_store_hour h
JOIN clean_stores s ON s.StoreID = h.StoreID;

-- 4. One row per store: KPI table for ranking visuals and the absence/overtime vs efficiency scatter
DROP TABLE IF EXISTS export_store_summary;
CREATE TABLE export_store_summary AS
SELECT s.StoreID, s.StoreName, s.City, s.Province, s.FloorAreaSqFt,
       d.net_sales_cad, d.gross_profit_cad,
       d.gross_profit_cad / d.net_sales_cad    AS gross_margin,
       d.net_sales_cad / s.FloorAreaSqFt       AS net_sales_per_sqft_cad,
       d.worked_hours, d.labour_cost_cad, d.overtime_hours, d.absent_hours, d.scheduled_hours,
       d.net_sales_cad / d.worked_hours        AS net_sales_per_worked_hour_cad,
       d.labour_cost_cad / d.net_sales_cad     AS labour_cost_pct_of_net_sales,
       d.overtime_hours / d.worked_hours       AS overtime_rate,
       d.absent_hours / d.scheduled_hours      AS absence_rate,
       c.visitors, c.sale_transactions,
       c.sale_transactions / c.visitors        AS conversion_rate
FROM clean_stores s
JOIN (SELECT StoreID, SUM(net_sales_cad) AS net_sales_cad, SUM(gross_profit_cad) AS gross_profit_cad,
             SUM(worked_hours) AS worked_hours, SUM(labour_cost_cad) AS labour_cost_cad,
             SUM(overtime_hours) AS overtime_hours, SUM(absent_hours) AS absent_hours,
             SUM(scheduled_hours) AS scheduled_hours
      FROM mart_store_day GROUP BY StoreID) d ON d.StoreID = s.StoreID
JOIN (SELECT StoreID, SUM(visitors) AS visitors, SUM(sale_transactions) AS sale_transactions
      FROM mart_coverage_store_hour WHERE visitors IS NOT NULL GROUP BY StoreID) c ON c.StoreID = s.StoreID;

-- Checks before exporting
SELECT (SELECT COUNT(*) FROM export_store_day)      AS store_day_rows,
       (SELECT COUNT(*) FROM export_category_day)   AS category_day_rows,
       (SELECT COUNT(*) FROM export_coverage_hour)  AS coverage_hour_rows,
       (SELECT COUNT(*) FROM export_store_summary)  AS store_summary_rows,
       (SELECT ROUND(SUM(net_sales_cad), 2) FROM export_store_day)     AS store_day_net_sales,
       (SELECT ROUND(SUM(net_sales_cad), 2) FROM export_category_day)  AS category_day_net_sales,
       (SELECT ROUND(SUM(net_sales_cad), 2) FROM export_store_summary) AS summary_net_sales;
