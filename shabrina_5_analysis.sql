USE retail;

-- Q1. Which stores and categories generate the highest net sales and gross profit?
--     How do results change by month, weekday and hour?

-- 1a. Store ranking
SELECT d.StoreID, s.StoreName, s.City,
       ROUND(SUM(d.net_sales_cad), 0)                                   AS net_sales_cad,
       ROUND(SUM(d.gross_profit_cad), 0)                                AS gross_profit_cad,
       ROUND(100 * SUM(d.gross_profit_cad) / SUM(d.net_sales_cad), 1)   AS gross_margin_pct,
       ROUND(SUM(d.net_sales_cad) / s.FloorAreaSqFt, 0)                 AS net_sales_per_sqft_cad,
       RANK() OVER (ORDER BY SUM(d.net_sales_cad) DESC)                 AS net_sales_rank,
       RANK() OVER (ORDER BY SUM(d.gross_profit_cad) DESC)              AS gross_profit_rank
FROM mart_store_day d
JOIN clean_stores s ON s.StoreID = d.StoreID
GROUP BY d.StoreID, s.StoreName, s.City, s.FloorAreaSqFt
ORDER BY net_sales_rank;

-- 1b. Category ranking
SELECT Category,
       SUM(net_units)                                              AS net_units,
       ROUND(SUM(net_sales_cad), 0)                                AS net_sales_cad,
       ROUND(SUM(gross_profit_cad), 0)                             AS gross_profit_cad,
       ROUND(100 * SUM(gross_profit_cad) / SUM(net_sales_cad), 1)  AS gross_margin_pct,
       RANK() OVER (ORDER BY SUM(net_sales_cad) DESC)              AS net_sales_rank,
       RANK() OVER (ORDER BY SUM(gross_profit_cad) DESC)           AS gross_profit_rank
FROM mart_sales_store_day_category
GROUP BY Category
ORDER BY net_sales_rank;

-- 1c. Store x category matrix (net sales, CAD)
SELECT StoreID,
       ROUND(SUM(CASE WHEN Category = 'Apparel'           THEN net_sales_cad END), 0) AS apparel,
       ROUND(SUM(CASE WHEN Category = 'Electronics'       THEN net_sales_cad END), 0) AS electronics,
       ROUND(SUM(CASE WHEN Category = 'Grocery'           THEN net_sales_cad END), 0) AS grocery,
       ROUND(SUM(CASE WHEN Category = 'Health and Beauty' THEN net_sales_cad END), 0) AS health_and_beauty,
       ROUND(SUM(CASE WHEN Category = 'Household'         THEN net_sales_cad END), 0) AS household,
       ROUND(SUM(CASE WHEN Category = 'Outdoor'           THEN net_sales_cad END), 0) AS outdoor
FROM mart_sales_store_day_category
GROUP BY StoreID
ORDER BY StoreID;

-- 1d. Monthly trend with running total and month-over-month change (window functions: SUM OVER, LAG)
WITH monthly AS (
  SELECT month_key,
         COUNT(DISTINCT CalDate)  AS days,
         SUM(net_sales_cad)       AS net_sales_cad,
         SUM(gross_profit_cad)    AS gross_profit_cad
  FROM mart_store_day
  GROUP BY month_key
)
SELECT month_key, days,
       ROUND(net_sales_cad, 0)                                              AS net_sales_cad,
       ROUND(gross_profit_cad, 0)                                           AS gross_profit_cad,
       ROUND(net_sales_cad / days, 0)                                       AS avg_daily_net_sales_cad,
       ROUND(SUM(net_sales_cad) OVER (ORDER BY month_key), 0)               AS running_net_sales_cad,
       ROUND(100 * (net_sales_cad / LAG(net_sales_cad) OVER (ORDER BY month_key) - 1), 1) AS mom_change_pct
FROM monthly
ORDER BY month_key;

-- 1e. Weekday pattern (average per store-day, so weekdays with more calendar days are not favoured)
SELECT weekday_num, weekday_name,
       COUNT(*)                                          AS store_days,
       ROUND(SUM(net_sales_cad) / COUNT(*), 0)           AS avg_net_sales_per_store_day_cad,
       ROUND(SUM(gross_profit_cad) / COUNT(*), 0)        AS avg_gross_profit_per_store_day_cad,
       ROUND(SUM(sale_transactions) / COUNT(*), 1)       AS avg_sale_transactions_per_store_day
FROM mart_store_day
GROUP BY weekday_num, weekday_name
ORDER BY weekday_num;

-- 1f. Hour-of-day pattern (average per store-day)
SELECT TxnHour,
       ROUND(SUM(net_sales_cad) / (SELECT COUNT(*) FROM mart_store_day), 0)       AS avg_net_sales_per_store_day_cad,
       ROUND(SUM(sale_transactions) / (SELECT COUNT(*) FROM mart_store_day), 1)   AS avg_sale_transactions_per_store_day
FROM mart_sales_store_hour
GROUP BY TxnHour
ORDER BY TxnHour;

-- 1g. Weekday x hour demand view (feeds the heatmap): average visitors, purchases and sales per store-hour
SELECT weekday_num, weekday_name, HourOfDay,
       ROUND(AVG(visitors), 1)            AS avg_visitors,
       ROUND(AVG(sale_transactions), 1)   AS avg_sale_transactions,
       ROUND(AVG(net_sales_cad), 0)       AS avg_net_sales_cad
FROM mart_coverage_store_hour
GROUP BY weekday_num, weekday_name, HourOfDay
ORDER BY weekday_num, HourOfDay;

-- Q2. Which stores achieve the strongest sales per worked labour hour?
--     Where are labour cost and overtime unusually high relative to sales?
--     "Unusually high" = more than 1 standard deviation above the 11-store average (z-score > 1).
--     With only 11 stores this is a screening rule, not a statistical test.
WITH store_totals AS (
  SELECT StoreID,
         SUM(net_sales_cad)   AS net_sales_cad,
         SUM(worked_hours)    AS worked_hours,
         SUM(scheduled_hours) AS scheduled_hours,
         SUM(absent_hours)    AS absent_hours,
         SUM(overtime_hours)  AS overtime_hours,
         SUM(labour_cost_cad) AS labour_cost_cad
  FROM mart_store_day
  GROUP BY StoreID
),
m AS (
  SELECT t.*,
         net_sales_cad   / worked_hours    AS sales_per_hour,
         labour_cost_cad / net_sales_cad   AS labour_pct,
         overtime_hours  / worked_hours    AS ot_rate,
         absent_hours    / scheduled_hours AS abs_rate
  FROM store_totals t
)
SELECT m.StoreID, st.StoreName,
       ROUND(m.sales_per_hour, 2)                                   AS net_sales_per_worked_hour_cad,
       RANK() OVER (ORDER BY m.sales_per_hour DESC)                 AS efficiency_rank,
       ROUND(100 * m.labour_pct, 2)                                 AS labour_cost_pct_of_net_sales,
       ROUND(100 * m.ot_rate, 2)                                    AS overtime_pct_of_worked_hours,
       ROUND(100 * m.abs_rate, 2)                                   AS absence_pct_of_scheduled_hours,
       ROUND((m.labour_pct - AVG(m.labour_pct) OVER ()) / NULLIF(STDDEV_POP(m.labour_pct) OVER (), 0), 2) AS z_labour_cost_pct,
       ROUND((m.ot_rate    - AVG(m.ot_rate)    OVER ()) / NULLIF(STDDEV_POP(m.ot_rate)    OVER (), 0), 2) AS z_overtime_rate,
       CASE WHEN (m.labour_pct - AVG(m.labour_pct) OVER ()) / NULLIF(STDDEV_POP(m.labour_pct) OVER (), 0) > 1
              OR (m.ot_rate    - AVG(m.ot_rate)    OVER ()) / NULLIF(STDDEV_POP(m.ot_rate)    OVER (), 0) > 1
            THEN 'REVIEW' ELSE '' END                               AS flag
FROM m
JOIN clean_stores st ON st.StoreID = m.StoreID
ORDER BY efficiency_rank;

-- Q3. How well do scheduled shifts match customer footfall during peak periods?
--     Peak hour = top 20% of that store's hours by visitor count.
--     Coverage uses the estimated hourly staffing from 04_metrics_marts.sql (absence timing assumed even across the shift).
--     Hours with no scheduled staff are reported separately (3d) because visitors-per-staff is undefined there.

-- 3a. Visitors per staff-hour, peak vs off-peak, by store (staffed hours only)
SELECT StoreID,
       CASE WHEN is_peak_hour = 1 THEN 'Peak' ELSE 'Off-peak' END                    AS period,
       COUNT(*)                                                                      AS store_hours,
       ROUND(AVG(visitors), 1)                                                       AS avg_visitors_per_hour,
       ROUND(AVG(scheduled_staff), 2)                                                AS avg_scheduled_staff,
       ROUND(AVG(effective_staff), 2)                                                AS avg_effective_staff,
       ROUND(SUM(visitors) / NULLIF(SUM(scheduled_staff), 0), 2)                     AS visitors_per_scheduled_staff,
       ROUND(SUM(visitors) / NULLIF(SUM(effective_staff), 0), 2)                     AS visitors_per_effective_staff
FROM mart_coverage_store_hour
WHERE visitors IS NOT NULL AND scheduled_staff > 0
GROUP BY StoreID, is_peak_hour
ORDER BY StoreID, is_peak_hour DESC;

-- 3b. Peak pressure ratio per store: visitors per effective staff at peak divided by the same at off-peak.
--     A ratio above 1 means peaks are covered more thinly than quiet hours.
WITH x AS (
  SELECT StoreID,
         SUM(CASE WHEN is_peak_hour = 1 THEN visitors END)        AS peak_visitors,
         SUM(CASE WHEN is_peak_hour = 1 THEN effective_staff END) AS peak_staff,
         SUM(CASE WHEN is_peak_hour = 0 THEN visitors END)        AS off_visitors,
         SUM(CASE WHEN is_peak_hour = 0 THEN effective_staff END) AS off_staff
  FROM mart_coverage_store_hour
  WHERE visitors IS NOT NULL AND scheduled_staff > 0
  GROUP BY StoreID
)
SELECT StoreID,
       ROUND(peak_visitors / peak_staff, 2)                                       AS peak_visitors_per_effective_staff,
       ROUND(off_visitors / off_staff, 2)                                         AS offpeak_visitors_per_effective_staff,
       ROUND((peak_visitors / peak_staff) / (off_visitors / off_staff), 2)        AS peak_pressure_ratio,
       RANK() OVER (ORDER BY (peak_visitors / peak_staff) / (off_visitors / off_staff) DESC) AS pressure_rank
FROM x
ORDER BY pressure_rank;

-- 3c. Weekday x hour: visitors per effective staff (company-wide, staffed hours only)
SELECT weekday_num, weekday_name, HourOfDay,
       ROUND(SUM(visitors) / NULLIF(SUM(effective_staff), 0), 2) AS visitors_per_effective_staff,
       ROUND(AVG(visitors), 1)                                   AS avg_visitors,
       ROUND(AVG(effective_staff), 2)                            AS avg_effective_staff
FROM mart_coverage_store_hour
WHERE visitors IS NOT NULL AND scheduled_staff > 0
GROUP BY weekday_num, weekday_name, HourOfDay
ORDER BY weekday_num, HourOfDay;

-- 3d. Store-hours with visitors but NO scheduled staff (by store and by hour of day)
SELECT StoreID, HourOfDay,
       COUNT(*)                 AS store_hours_without_staff,
       SUM(visitors)            AS visitors,
       SUM(sale_transactions)   AS sale_transactions
FROM mart_coverage_store_hour
WHERE scheduled_staff = 0
GROUP BY StoreID, HourOfDay
ORDER BY store_hours_without_staff DESC, StoreID, HourOfDay;

-- Q4. Are absence levels associated with overtime, lower effective staff availability or weaker sales?
--     These are ASSOCIATIONS on store-days, not causal effects. To limit confounding, comparisons are made
--     within the same store and weekday (a store's Mondays are only compared with its other Mondays).

-- 4a. Correlations: pooled across all store-days vs within store-weekday (after removing each store-weekday mean)
WITH base AS (
  SELECT StoreID, weekday_num,
         absence_rate              AS x_absence,
         overtime_rate             AS y_overtime,
         net_sales_per_worked_hour AS z_sales_per_hour,
         net_sales_cad             AS s_sales
  FROM mart_store_day
  WHERE scheduled_hours > 0 AND worked_hours > 0 AND net_sales_cad > 0
),
dm AS (
  SELECT x_absence, y_overtime, z_sales_per_hour, s_sales,
         x_absence        - AVG(x_absence)        OVER w AS dx,
         y_overtime       - AVG(y_overtime)       OVER w AS dy,
         z_sales_per_hour - AVG(z_sales_per_hour) OVER w AS dz,
         s_sales          - AVG(s_sales)          OVER w AS ds
  FROM base
  WINDOW w AS (PARTITION BY StoreID, weekday_num)
)
SELECT 'absence rate vs overtime rate' AS pair,
       ROUND((AVG(x_absence * y_overtime) - AVG(x_absence) * AVG(y_overtime)) / (STDDEV_POP(x_absence) * STDDEV_POP(y_overtime)), 3) AS pooled_r,
       ROUND(SUM(dx * dy) / SQRT(SUM(dx * dx) * SUM(dy * dy)), 3) AS within_store_weekday_r,
       COUNT(*) AS store_days
FROM dm
UNION ALL
SELECT 'absence rate vs net sales per worked hour',
       ROUND((AVG(x_absence * z_sales_per_hour) - AVG(x_absence) * AVG(z_sales_per_hour)) / (STDDEV_POP(x_absence) * STDDEV_POP(z_sales_per_hour)), 3),
       ROUND(SUM(dx * dz) / SQRT(SUM(dx * dx) * SUM(dz * dz)), 3),
       COUNT(*)
FROM dm
UNION ALL
SELECT 'absence rate vs daily net sales',
       ROUND((AVG(x_absence * s_sales) - AVG(x_absence) * AVG(s_sales)) / (STDDEV_POP(x_absence) * STDDEV_POP(s_sales)), 3),
       ROUND(SUM(dx * ds) / SQRT(SUM(dx * dx) * SUM(ds * ds)), 3),
       COUNT(*)
FROM dm;

-- 4b. Absence quartiles within store-weekday (window function: NTILE), with outcomes as an index vs the store-weekday average
--     Index 1.00 = typical for that store and weekday.
WITH base AS (
  SELECT StoreID, weekday_num, absence_rate, overtime_rate, net_sales_cad, net_sales_per_worked_hour
  FROM mart_store_day
  WHERE scheduled_hours > 0 AND worked_hours > 0
),
banded AS (
  SELECT b.*,
         NTILE(4) OVER (PARTITION BY StoreID, weekday_num ORDER BY absence_rate) AS absence_quartile,
         net_sales_cad / NULLIF(AVG(net_sales_cad) OVER (PARTITION BY StoreID, weekday_num), 0)                         AS sales_index,
         net_sales_per_worked_hour / NULLIF(AVG(net_sales_per_worked_hour) OVER (PARTITION BY StoreID, weekday_num), 0) AS sales_per_hour_index,
         overtime_rate / NULLIF(AVG(overtime_rate) OVER (PARTITION BY StoreID, weekday_num), 0)                         AS overtime_index
  FROM base b
)
SELECT absence_quartile,
       COUNT(*)                                  AS store_days,
       ROUND(100 * AVG(absence_rate), 2)         AS avg_absence_pct,
       ROUND(100 * (1 - AVG(absence_rate)), 2)   AS avg_staff_availability_pct,
       ROUND(100 * AVG(overtime_rate), 2)        AS avg_overtime_pct,
       ROUND(AVG(overtime_index), 3)             AS overtime_index,
       ROUND(AVG(sales_index), 3)                AS net_sales_index,
       ROUND(AVG(sales_per_hour_index), 3)       AS sales_per_hour_index
FROM banded
GROUP BY absence_quartile
ORDER BY absence_quartile;

-- 4c. Store-level view for the dashboard scatter: absence, overtime and sales efficiency together
SELECT StoreID,
       ROUND(100 * SUM(absent_hours) / SUM(scheduled_hours), 2)  AS absence_pct,
       ROUND(100 * SUM(overtime_hours) / SUM(worked_hours), 2)   AS overtime_pct,
       ROUND(SUM(net_sales_cad) / SUM(worked_hours), 2)          AS net_sales_per_worked_hour_cad
FROM mart_store_day
GROUP BY StoreID
ORDER BY StoreID;

-- Q5. Which stores have many visitors but relatively few purchase transactions?
--     conversion_rate = sale_transactions / visitors (Sales only; Returns excluded; hours with a valid visitor count only).
--     Stores are compared with the OTHER stores in the same weekday and time block, not on yearly totals.

-- 5a. Store overview
SELECT StoreID,
       SUM(visitors)                                         AS visitors,
       SUM(sale_transactions)                                AS sale_transactions,
       ROUND(100 * SUM(sale_transactions) / SUM(visitors), 2) AS conversion_pct,
       RANK() OVER (ORDER BY SUM(visitors) DESC)             AS visitors_rank,
       RANK() OVER (ORDER BY SUM(sale_transactions) / SUM(visitors) ASC) AS lowest_conversion_rank
FROM mart_coverage_store_hour
WHERE visitors IS NOT NULL
GROUP BY StoreID
ORDER BY conversion_pct;

-- 5b. Like-for-like comparison: store x weekday x time block vs the other stores in the same weekday and block.
--     Flag = top 4 of 11 stores by visitors in that block AND conversion at least 10% below the peer conversion.
WITH blocks AS (
  SELECT StoreID, weekday_num, weekday_name,
         CASE WHEN HourOfDay BETWEEN 8 AND 11  THEN '1 Morning 08-12'
              WHEN HourOfDay BETWEEN 12 AND 15 THEN '2 Midday 12-16'
              ELSE '3 Evening 16-20' END                    AS time_block,
         SUM(visitors)          AS visitors,
         SUM(sale_transactions) AS sale_transactions
  FROM mart_coverage_store_hour
  WHERE visitors IS NOT NULL
  GROUP BY StoreID, weekday_num, weekday_name,
           CASE WHEN HourOfDay BETWEEN 8 AND 11  THEN '1 Morning 08-12'
                WHEN HourOfDay BETWEEN 12 AND 15 THEN '2 Midday 12-16'
                ELSE '3 Evening 16-20' END
),
cmp AS (
  SELECT b.*,
         b.sale_transactions / b.visitors AS conversion_rate,
         (SUM(b.sale_transactions) OVER (PARTITION BY b.weekday_num, b.time_block) - b.sale_transactions)
           / (SUM(b.visitors) OVER (PARTITION BY b.weekday_num, b.time_block) - b.visitors) AS peer_conversion_rate,
         RANK() OVER (PARTITION BY b.weekday_num, b.time_block ORDER BY b.visitors DESC) AS visitors_rank_in_block
  FROM blocks b
)
SELECT StoreID, weekday_name, time_block, visitors, sale_transactions,
       ROUND(100 * conversion_rate, 2)       AS conversion_pct,
       ROUND(100 * peer_conversion_rate, 2)  AS peer_conversion_pct,
       ROUND(conversion_rate / peer_conversion_rate, 3) AS conversion_vs_peers,
       visitors_rank_in_block
FROM cmp
WHERE visitors_rank_in_block <= 4 AND conversion_rate < 0.9 * peer_conversion_rate
ORDER BY conversion_vs_peers, StoreID, weekday_num, time_block;

-- 5c. Does conversion fall when the floor is stretched? Quartiles of visitors per effective staff,
--     taken within the same store, weekday and hour (staffed hours only). Association only, not proof of cause.
WITH h AS (
  SELECT StoreID, weekday_num, HourOfDay, visitors, sale_transactions, visitors_per_effective_staff,
         NTILE(4) OVER (PARTITION BY StoreID, weekday_num, HourOfDay ORDER BY visitors_per_effective_staff) AS load_quartile
  FROM mart_coverage_store_hour
  WHERE visitors IS NOT NULL AND visitors > 0 AND effective_staff > 0
)
SELECT load_quartile,
       COUNT(*)                                                AS store_hours,
       ROUND(AVG(visitors_per_effective_staff), 2)             AS avg_visitors_per_effective_staff,
       ROUND(100 * SUM(sale_transactions) / SUM(visitors), 2)  AS conversion_pct
FROM h
GROUP BY load_quartile
ORDER BY load_quartile;

-- FOLLOW-UP CHECKS
-- F1. Gross margin and discount rate by month.
SELECT month_key,
       ROUND(100 * SUM(discount_cad) / SUM(gross_sales_cad), 2)    AS discount_pct_of_gross_sales,
       ROUND(100 * SUM(gross_profit_cad) / SUM(net_sales_cad), 2)  AS gross_margin_pct,
       ROUND(SUM(net_sales_cad) / COUNT(DISTINCT CalDate), 0)      AS avg_daily_net_sales_cad
FROM mart_store_day
GROUP BY month_key
ORDER BY month_key;

-- F2. Why is ST04 Vancouver's margin (38.4%) about 2 points above every other store (36.2%-36.3%)?
SELECT t.StoreID,
       ROUND(100 * SUM(li.DiscountAmountCAD) / SUM(li.Quantity * li.UnitPriceCAD), 2)     AS discount_pct_of_gross_sales,
       ROUND(SUM(li.Quantity * li.UnitPriceCAD) / SUM(li.Quantity * p.ListPriceCAD), 4)   AS selling_price_vs_list_ratio
FROM clean_saleslineitems li
JOIN clean_salestransactions t ON t.TransactionID = li.TransactionID
JOIN clean_products p          ON p.ProductID = li.ProductID
GROUP BY t.StoreID
ORDER BY t.StoreID;

-- F3. Overtime cost by store (assumes the data-dictionary rule: overtime paid at 1.5x the hourly rate).
SELECT sh.StoreID,
       ROUND(SUM(sh.OvertimeHours), 0)                                              AS overtime_hours,
       ROUND(SUM(sh.OvertimeHours * e.HourlyRateCAD * 1.5), 0)                      AS overtime_cost_cad,
       ROUND(SUM(sh.OvertimeHours * e.HourlyRateCAD * 0.5), 0)                      AS overtime_premium_cad,
       ROUND(100 * SUM(sh.OvertimeHours * e.HourlyRateCAD * 1.5) / SUM(sh.LabourCostCAD), 2) AS overtime_pct_of_labour_cost
FROM clean_staffshifts sh
JOIN clean_employees e ON e.EmployeeID = sh.EmployeeID
GROUP BY sh.StoreID
ORDER BY overtime_hours DESC;