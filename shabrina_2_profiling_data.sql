USE retail;

-- 1. Size of Table
SELECT 'stores' AS tbl, COUNT(*) AS n FROM raw_stores
UNION ALL SELECT 'employees',    COUNT(*) FROM raw_employees
UNION ALL SELECT 'products',     COUNT(*) FROM raw_products
UNION ALL SELECT 'staffshifts',  COUNT(*) FROM raw_staffshifts
UNION ALL SELECT 'transactions', COUNT(*) FROM raw_salestransactions
UNION ALL SELECT 'lineitems',    COUNT(*) FROM raw_saleslineitems
UNION ALL SELECT 'footfall',     COUNT(*) FROM raw_storefootfall;

-- 2. Duplicate keys
SELECT 'stores' AS tbl, COUNT(*) - COUNT(DISTINCT StoreID) AS dup_keys FROM raw_stores
UNION ALL SELECT 'employees',    COUNT(*) - COUNT(DISTINCT EmployeeID)    FROM raw_employees
UNION ALL SELECT 'products',     COUNT(*) - COUNT(DISTINCT ProductID)     FROM raw_products
UNION ALL SELECT 'staffshifts',  COUNT(*) - COUNT(DISTINCT ShiftID)       FROM raw_staffshifts
UNION ALL SELECT 'transactions', COUNT(*) - COUNT(DISTINCT TransactionID) FROM raw_salestransactions
UNION ALL SELECT 'lineitems',    COUNT(*) - COUNT(DISTINCT SalesLineID)   FROM raw_saleslineitems
UNION ALL SELECT 'footfall (store,date,hour)',
       COUNT(*) - COUNT(DISTINCT CONCAT_WS('|', StoreID, ObservationDate, HourOfDay))
FROM raw_storefootfall;

-- max 1 shift per employee per day
SELECT EmployeeID, ShiftDate, COUNT(*) AS n
FROM raw_staffshifts
GROUP BY EmployeeID, ShiftDate
HAVING n > 1
LIMIT 20;

-- 100% identical rows
SELECT COUNT(*) AS full_dup_rows FROM (
  SELECT SalesLineID, TransactionID, ProductID, Quantity, UnitPriceCAD,
         DiscountAmountCAD, UnitCostAtSaleCAD, OriginalSalesLineID, COUNT(*) c
  FROM raw_saleslineitems
  GROUP BY 1,2,3,4,5,6,7,8 HAVING c > 1) d;
  
-- same contents, different ID
SELECT 'stores (same name)' AS chk, COUNT(*) AS groups_dup FROM (
  SELECT 1 FROM raw_stores GROUP BY TRIM(StoreName), TRIM(City) HAVING COUNT(*) > 1) a
UNION ALL
SELECT 'products (same name+category)', COUNT(*) FROM (
  SELECT 1 FROM raw_products GROUP BY TRIM(ProductName), TRIM(Category) HAVING COUNT(*) > 1) a
UNION ALL
SELECT 'employees (same SourceRecordID)', COUNT(*) FROM (
  SELECT 1 FROM raw_employees WHERE SourceRecordID IS NOT NULL AND TRIM(SourceRecordID) <> ''
  GROUP BY TRIM(SourceRecordID) HAVING COUNT(*) > 1) a
UNION ALL
SELECT 'transactions (same store+time+type+original)', COUNT(*) FROM (
  SELECT 1 FROM raw_salestransactions
  GROUP BY TRIM(StoreID), TRIM(TransactionDateTime), TRIM(TransactionType), TRIM(OriginalTransactionID)
  HAVING COUNT(*) > 1) a
UNION ALL
SELECT 'lineitems (same content, different ID)', COUNT(*) FROM (
  SELECT 1 FROM raw_saleslineitems
  GROUP BY TRIM(TransactionID), TRIM(ProductID), TRIM(Quantity), TRIM(UnitPriceCAD),
           TRIM(DiscountAmountCAD), TRIM(UnitCostAtSaleCAD), TRIM(OriginalSalesLineID)
  HAVING COUNT(*) > 1) a
UNION ALL
SELECT 'shifts (same employee+date+time)', COUNT(*) FROM (
  SELECT 1 FROM raw_staffshifts
  GROUP BY TRIM(EmployeeID), TRIM(ShiftDate), TRIM(StartTime), TRIM(EndTime)
  HAVING COUNT(*) > 1) a;
  
-- 3. Missing Values
SELECT COUNT(*) AS n,
  SUM(StoreID IS NULL OR TRIM(StoreID)='')                       AS miss_store,
  SUM(TransactionDateTime IS NULL OR TRIM(TransactionDateTime)='') AS miss_dt,
  SUM(TransactionType IS NULL OR TRIM(TransactionType)='')       AS miss_type
FROM raw_salestransactions;

SELECT COUNT(*) AS n,
  SUM(TransactionID IS NULL OR TRIM(TransactionID)='')           AS miss_txn,
  SUM(ProductID IS NULL OR TRIM(ProductID)='')                   AS miss_prod,
  SUM(Quantity IS NULL OR TRIM(Quantity)='')                     AS miss_qty,
  SUM(UnitPriceCAD IS NULL OR TRIM(UnitPriceCAD)='')             AS miss_price,
  SUM(DiscountAmountCAD IS NULL OR TRIM(DiscountAmountCAD)='')   AS miss_disc,
  SUM(UnitCostAtSaleCAD IS NULL OR TRIM(UnitCostAtSaleCAD)='')   AS miss_cost
FROM raw_saleslineitems;

SELECT COUNT(*) AS n,
  SUM(EmployeeID IS NULL OR TRIM(EmployeeID)='')                 AS miss_emp,
  SUM(StoreID IS NULL OR TRIM(StoreID)='')                       AS miss_store,
  SUM(ShiftDate IS NULL OR TRIM(ShiftDate)='')                   AS miss_date,
  SUM(StartTime IS NULL OR TRIM(StartTime)='')                   AS miss_start,
  SUM(EndTime IS NULL OR TRIM(EndTime)='')                       AS miss_end,
  SUM(ScheduledHours IS NULL OR TRIM(ScheduledHours)='')         AS miss_sched,
  SUM(WorkedHours IS NULL OR TRIM(WorkedHours)='')               AS miss_worked,
  SUM(AbsentHours IS NULL OR TRIM(AbsentHours)='')               AS miss_abs,
  SUM(OvertimeHours IS NULL OR TRIM(OvertimeHours)='')           AS miss_ot,
  SUM(LabourCostCAD IS NULL OR TRIM(LabourCostCAD)='')           AS miss_cost
FROM raw_staffshifts;

SELECT COUNT(*) AS n,
  SUM(StoreID IS NULL OR TRIM(StoreID)='')                       AS miss_store,
  SUM(ObservationDate IS NULL OR TRIM(ObservationDate)='')       AS miss_date,
  SUM(HourOfDay IS NULL OR TRIM(HourOfDay)='')                   AS miss_hour,
  SUM(VisitorCount IS NULL OR TRIM(VisitorCount)='')             AS miss_visitors
FROM raw_storefootfall;

SELECT COUNT(*) AS n,
  SUM(HourlyRateCAD IS NULL OR TRIM(HourlyRateCAD)='')           AS miss_rate,
  SUM(Task2ScheduledHours2025 IS NULL OR TRIM(Task2ScheduledHours2025)='') AS miss_t2_sched,
  SUM(Task2AbsentHours2025 IS NULL OR TRIM(Task2AbsentHours2025)='')       AS miss_t2_abs,
  SUM(Gender IS NULL OR TRIM(Gender)='')                         AS blank_gender  -- blank gender memang ada di dictionary
FROM raw_employees;

SELECT COUNT(*) AS n,
  SUM(Category IS NULL OR TRIM(Category)='')                     AS miss_cat,
  SUM(StandardUnitCostCAD IS NULL OR TRIM(StandardUnitCostCAD)='') AS miss_cost,
  SUM(ListPriceCAD IS NULL OR TRIM(ListPriceCAD)='')             AS miss_price
FROM raw_products;

SELECT COUNT(*) AS n,
  SUM(StoreID IS NULL OR TRIM(StoreID)='')             AS miss_store_id,
  SUM(StoreName IS NULL OR TRIM(StoreName)='')         AS miss_name,
  SUM(City IS NULL OR TRIM(City)='')                   AS miss_city,
  SUM(Province IS NULL OR TRIM(Province)='')           AS miss_province,
  SUM(BusinessUnit IS NULL OR TRIM(BusinessUnit)='')   AS miss_bu,
  SUM(Division IS NULL OR TRIM(Division)='')           AS miss_division,
  SUM(FloorAreaSqFt IS NULL OR TRIM(FloorAreaSqFt)='') AS miss_area,
  SUM(OpeningHour IS NULL OR TRIM(OpeningHour)='')     AS miss_open,
  SUM(ClosingHour IS NULL OR TRIM(ClosingHour)='')     AS miss_close
FROM raw_stores;

-- 4. Date/Hours Not Valid
SELECT LENGTH(ShiftDate) AS len, MIN(ShiftDate) AS example, COUNT(*) AS n FROM raw_staffshifts GROUP BY 1;
SELECT LENGTH(TransactionDateTime) AS len, MIN(TransactionDateTime) AS example, COUNT(*) AS n FROM raw_salestransactions GROUP BY 1;
SELECT LENGTH(ObservationDate) AS len, MIN(ObservationDate) AS example, COUNT(*) AS n FROM raw_storefootfall GROUP BY 1;
SELECT LENGTH(BirthDate) AS len, MIN(BirthDate) AS example, COUNT(*) AS n FROM raw_employees GROUP BY 1;

-- cant be parse, atau not 2025
SELECT 'shift' AS tbl, COUNT(*) AS bad FROM raw_staffshifts
WHERE STR_TO_DATE(TRIM(ShiftDate), '%Y-%m-%d') IS NULL
   OR YEAR(STR_TO_DATE(TRIM(ShiftDate), '%Y-%m-%d')) <> 2025
UNION ALL
SELECT 'transaction', COUNT(*) FROM raw_salestransactions
WHERE STR_TO_DATE(TRIM(TransactionDateTime), '%Y-%m-%d %H:%i:%s') IS NULL
   OR YEAR(STR_TO_DATE(TRIM(TransactionDateTime), '%Y-%m-%d %H:%i:%s')) <> 2025
UNION ALL
SELECT 'footfall', COUNT(*) FROM raw_storefootfall
WHERE STR_TO_DATE(TRIM(ObservationDate), '%Y-%m-%d') IS NULL
   OR YEAR(STR_TO_DATE(TRIM(ObservationDate), '%Y-%m-%d')) <> 2025;
   
-- Shift hours not valid
SELECT COUNT(*) AS bad_time FROM raw_staffshifts
WHERE STR_TO_DATE(TRIM(StartTime), '%H:%i') IS NULL
   OR STR_TO_DATE(TRIM(EndTime),   '%H:%i') IS NULL;
   
-- Reference incompatible/Orphan
SELECT 'employees -> stores' AS chk, COUNT(*) AS orphans
FROM raw_employees e LEFT JOIN raw_stores s ON s.StoreID = TRIM(e.StoreID) WHERE s.StoreID IS NULL
UNION ALL
SELECT 'shifts -> employees', COUNT(*)
FROM raw_staffshifts sh LEFT JOIN raw_employees e ON e.EmployeeID = TRIM(sh.EmployeeID) WHERE e.EmployeeID IS NULL
UNION ALL
SELECT 'shifts -> stores', COUNT(*)
FROM raw_staffshifts sh LEFT JOIN raw_stores s ON s.StoreID = TRIM(sh.StoreID) WHERE s.StoreID IS NULL
UNION ALL
SELECT 'transactions -> stores', COUNT(*)
FROM raw_salestransactions t LEFT JOIN raw_stores s ON s.StoreID = TRIM(t.StoreID) WHERE s.StoreID IS NULL
UNION ALL
SELECT 'lineitems -> transactions', COUNT(*)
FROM raw_saleslineitems li LEFT JOIN raw_salestransactions t ON t.TransactionID = TRIM(li.TransactionID) WHERE t.TransactionID IS NULL
UNION ALL
SELECT 'lineitems -> products', COUNT(*)
FROM raw_saleslineitems li LEFT JOIN raw_products p ON p.ProductID = TRIM(li.ProductID) WHERE p.ProductID IS NULL
UNION ALL
SELECT 'footfall -> stores', COUNT(*)
FROM raw_storefootfall f LEFT JOIN raw_stores s ON s.StoreID = TRIM(f.StoreID) WHERE s.StoreID IS NULL
UNION ALL
SELECT 'returns -> original sale', COUNT(*)
FROM raw_salestransactions r
LEFT JOIN raw_salestransactions o ON o.TransactionID = TRIM(r.OriginalTransactionID)
WHERE r.TransactionType = 'Return' AND o.TransactionID IS NULL;

-- Shift: StoreID on shift should be same on employee StoreID 
SELECT COUNT(*) AS shift_store_differs_from_employee_store
FROM raw_staffshifts sh JOIN raw_employees e ON e.EmployeeID = TRIM(sh.EmployeeID)
WHERE TRIM(sh.StoreID) <> TRIM(e.StoreID);

-- 6. Not Valid Numbers
-- 6a. text not number
SELECT 'lineitems' AS tbl,
  SUM(TRIM(Quantity)          <> '' AND TRIM(Quantity)          NOT REGEXP '^-?[0-9]+([.][0-9]+)?$') AS bad_qty,
  SUM(TRIM(UnitPriceCAD)      <> '' AND TRIM(UnitPriceCAD)      NOT REGEXP '^-?[0-9]+([.][0-9]+)?$') AS bad_price,
  SUM(TRIM(DiscountAmountCAD) <> '' AND TRIM(DiscountAmountCAD) NOT REGEXP '^-?[0-9]+([.][0-9]+)?$') AS bad_disc,
  SUM(TRIM(UnitCostAtSaleCAD) <> '' AND TRIM(UnitCostAtSaleCAD) NOT REGEXP '^-?[0-9]+([.][0-9]+)?$') AS bad_cost
FROM raw_saleslineitems;

SELECT 'shifts' AS tbl,
  SUM(TRIM(ScheduledHours) <> '' AND TRIM(ScheduledHours) NOT REGEXP '^-?[0-9]+([.][0-9]+)?$') AS bad_sched,
  SUM(TRIM(WorkedHours)    <> '' AND TRIM(WorkedHours)    NOT REGEXP '^-?[0-9]+([.][0-9]+)?$') AS bad_worked,
  SUM(TRIM(AbsentHours)    <> '' AND TRIM(AbsentHours)    NOT REGEXP '^-?[0-9]+([.][0-9]+)?$') AS bad_abs,
  SUM(TRIM(OvertimeHours)  <> '' AND TRIM(OvertimeHours)  NOT REGEXP '^-?[0-9]+([.][0-9]+)?$') AS bad_ot,
  SUM(TRIM(LabourCostCAD)  <> '' AND TRIM(LabourCostCAD)  NOT REGEXP '^-?[0-9]+([.][0-9]+)?$') AS bad_cost
FROM raw_staffshifts;

SELECT 'footfall' AS tbl,
  SUM(TRIM(HourOfDay)     <> '' AND TRIM(HourOfDay)     NOT REGEXP '^[0-9]+$') AS bad_hour,
  SUM(TRIM(VisitorCount)  <> '' AND TRIM(VisitorCount)  NOT REGEXP '^-?[0-9]+$') AS bad_visitors
FROM raw_storefootfall;

SELECT 'stores' AS tbl,
  SUM(TRIM(FloorAreaSqFt) <> '' AND TRIM(FloorAreaSqFt) NOT REGEXP '^-?[0-9]+([.][0-9]+)?$') AS bad_area,
  SUM(TRIM(OpeningHour)   <> '' AND TRIM(OpeningHour)   NOT REGEXP '^[0-9]+$')               AS bad_open,
  SUM(TRIM(ClosingHour)   <> '' AND TRIM(ClosingHour)   NOT REGEXP '^[0-9]+$')               AS bad_close
FROM raw_stores;

SELECT 'products' AS tbl,
  SUM(TRIM(StandardUnitCostCAD) <> '' AND TRIM(StandardUnitCostCAD) NOT REGEXP '^-?[0-9]+([.][0-9]+)?$') AS bad_cost,
  SUM(TRIM(ListPriceCAD)        <> '' AND TRIM(ListPriceCAD)        NOT REGEXP '^-?[0-9]+([.][0-9]+)?$') AS bad_price
FROM raw_products;

SELECT 'employees' AS tbl,
  SUM(TRIM(HourlyRateCAD)          <> '' AND TRIM(HourlyRateCAD)          NOT REGEXP '^-?[0-9]+([.][0-9]+)?$') AS bad_rate,
  SUM(TRIM(AgeYears)               <> '' AND TRIM(AgeYears)               NOT REGEXP '^[0-9]+$')               AS bad_age,
  SUM(TRIM(LengthOfServiceYears)   <> '' AND TRIM(LengthOfServiceYears)   NOT REGEXP '^-?[0-9]+([.][0-9]+)?$') AS bad_service,
  SUM(TRIM(Task2ScheduledHours2025) <> '' AND TRIM(Task2ScheduledHours2025) NOT REGEXP '^-?[0-9]+([.][0-9]+)?$') AS bad_t2_sched,
  SUM(TRIM(Task2AbsentHours2025)   <> '' AND TRIM(Task2AbsentHours2025)   NOT REGEXP '^-?[0-9]+([.][0-9]+)?$') AS bad_t2_abs
FROM raw_employees;

-- 6b. Number Rules
SELECT 'lineitems' AS tbl,
  SUM(CAST(Quantity AS DECIMAL(14,4)) = 0)        AS qty_zero,
  SUM(CAST(UnitPriceCAD AS DECIMAL(14,4)) <= 0)   AS price_le0,
  SUM(CAST(UnitCostAtSaleCAD AS DECIMAL(14,4)) < 0) AS cost_neg,
  SUM(CAST(UnitCostAtSaleCAD AS DECIMAL(14,4)) > CAST(UnitPriceCAD AS DECIMAL(14,4))) AS cost_gt_price
FROM raw_saleslineitems;

SELECT 'shifts' AS tbl,
  SUM(CAST(ScheduledHours AS DECIMAL(14,4)) < 0 OR CAST(ScheduledHours AS DECIMAL(14,4)) > 16) AS sched_out_of_range,
  SUM(CAST(AbsentHours AS DECIMAL(14,4)) < 0)     AS absent_neg,
  SUM(CAST(OvertimeHours AS DECIMAL(14,4)) < 0)   AS ot_neg,
  SUM(CAST(AbsentHours AS DECIMAL(14,4)) > CAST(ScheduledHours AS DECIMAL(14,4))) AS absent_gt_sched,
  -- WorkedHours = ScheduledHours - AbsentHours + OvertimeHours  (rumus dari dictionary)
  SUM(ABS(CAST(WorkedHours AS DECIMAL(14,4))
        - (CAST(ScheduledHours AS DECIMAL(14,4)) - CAST(AbsentHours AS DECIMAL(14,4))
           + CAST(OvertimeHours AS DECIMAL(14,4)))) > 0.01) AS worked_formula_mismatch
FROM raw_staffshifts;

SELECT 'footfall' AS tbl,
  SUM(CAST(VisitorCount AS SIGNED) < 0)           AS visitors_neg,
  SUM(CAST(HourOfDay AS SIGNED) NOT BETWEEN 0 AND 23) AS hour_out_of_range
FROM raw_storefootfall;

SELECT 'stores' AS tbl,
  SUM(CAST(FloorAreaSqFt AS DECIMAL(14,2)) <= 0)                       AS area_le0,
  SUM(CAST(OpeningHour AS SIGNED) NOT BETWEEN 0 AND 23)                AS open_out_of_range,
  SUM(CAST(ClosingHour AS SIGNED) NOT BETWEEN 1 AND 24)                AS close_out_of_range,
  SUM(CAST(OpeningHour AS SIGNED) >= CAST(ClosingHour AS SIGNED))      AS open_not_before_close
FROM raw_stores;

SELECT 'products' AS tbl,
  SUM(CAST(StandardUnitCostCAD AS DECIMAL(14,4)) < 0)                  AS cost_neg,
  SUM(CAST(ListPriceCAD AS DECIMAL(14,4)) <= 0)                        AS price_le0,
  SUM(CAST(ListPriceCAD AS DECIMAL(14,4)) < CAST(StandardUnitCostCAD AS DECIMAL(14,4))) AS price_below_cost
FROM raw_products;

SELECT 'employees' AS tbl,
  SUM(CAST(HourlyRateCAD AS DECIMAL(14,2)) <= 0)                       AS rate_le0,
  SUM(CAST(AgeYears AS SIGNED) NOT BETWEEN 14 AND 90)                  AS age_unrealistic,
  SUM(CAST(LengthOfServiceYears AS DECIMAL(8,2)) < 0)                  AS service_neg,
  SUM(CAST(Task2AbsentHours2025 AS DECIMAL(14,2)) < 0)                 AS t2_abs_neg,
  SUM(CAST(Task2AbsentHours2025 AS DECIMAL(14,2)) > CAST(Task2ScheduledHours2025 AS DECIMAL(14,2))) AS t2_abs_gt_sched
FROM raw_employees;

-- 7. Business Logic
-- 7a. Unique Number Category/type (spelling & capitalization)
SELECT TransactionType, COUNT(*) AS n FROM raw_salestransactions GROUP BY 1;
SELECT Category, COUNT(*) AS n FROM raw_products GROUP BY 1 ORDER BY 1;
SELECT AbsenceValueBasis, COUNT(*) AS n FROM raw_employees GROUP BY 1;

-- 7b. (+/-) signs for quantity & discount in Sale vs. Return transactions
--     Dictionary: Positive quantity for a Sale; a discount is positive for a Sale and negative for a Return.
SELECT t.TransactionType,
       SIGN(CAST(li.Quantity AS DECIMAL(14,4)))          AS qty_sign,
       SIGN(CAST(li.DiscountAmountCAD AS DECIMAL(14,4))) AS disc_sign,
       COUNT(*) AS n
FROM raw_saleslineitems li
JOIN raw_salestransactions t ON t.TransactionID = TRIM(li.TransactionID)
GROUP BY 1,2,3 ORDER BY 1,2,3;

-- 7c. Transaction out of operational hours
SELECT COUNT(*) AS txn_outside_hours
FROM raw_salestransactions t
JOIN raw_stores s ON s.StoreID = TRIM(t.StoreID)
WHERE HOUR(STR_TO_DATE(TRIM(t.TransactionDateTime), '%Y-%m-%d %H:%i:%s'))
      NOT BETWEEN CAST(s.OpeningHour AS SIGNED) AND CAST(s.ClosingHour AS SIGNED) - 1;
      
-- 7d. Footfall out of operational hours
SELECT COUNT(*) AS footfall_outside_hours
FROM raw_storefootfall f
JOIN raw_stores s ON s.StoreID = TRIM(f.StoreID)
WHERE CAST(f.HourOfDay AS SIGNED)
      NOT BETWEEN CAST(s.OpeningHour AS SIGNED) AND CAST(s.ClosingHour AS SIGNED) - 1;

-- 7e. Footfall metrics: number of visits per store versus expectations (days × operating hours)
SELECT StoreID, COUNT(*) AS rows_n, COUNT(DISTINCT ObservationDate) AS days_n, MIN(ObservationDate) AS first_d, MAX(ObservationDate) AS last_d
FROM raw_storefootfall GROUP BY StoreID ORDER BY StoreID;

-- 7f. Date range for each fact table (must be 2025-01-01 .. 2025-12-31)
SELECT 'shifts' AS tbl, MIN(ShiftDate) AS min_d, MAX(ShiftDate) AS max_d FROM raw_staffshifts
UNION ALL SELECT 'transactions', MIN(TransactionDateTime), MAX(TransactionDateTime) FROM raw_salestransactions
UNION ALL SELECT 'footfall', MIN(ObservationDate), MAX(ObservationDate) FROM raw_storefootfall;

-- 7g. Consistency of Sales vs. Returns in the transaction table
-- Return should have OriginalTransactionID; Sale should not have.
SELECT TransactionType,
       SUM(OriginalTransactionID IS NULL OR TRIM(OriginalTransactionID) = '')  AS no_original_ref,
       SUM(OriginalTransactionID IS NOT NULL AND TRIM(OriginalTransactionID) <> '') AS has_original_ref,
       COUNT(*) AS n
FROM raw_salestransactions GROUP BY TransactionType;

-- The return was recorded BEFORE the original sale, or at a different store.
SELECT SUM(STR_TO_DATE(TRIM(r.TransactionDateTime), '%Y-%m-%d %H:%i:%s')
         < STR_TO_DATE(TRIM(o.TransactionDateTime), '%Y-%m-%d %H:%i:%s')) AS return_before_sale,
       SUM(TRIM(r.StoreID) <> TRIM(o.StoreID))                            AS return_other_store
FROM raw_salestransactions r
JOIN raw_salestransactions o ON o.TransactionID = TRIM(r.OriginalTransactionID)
WHERE r.TransactionType = 'Return';

-- 7h. Shifts outside of store opening hours (NOTE: shifts may start earlier for preparation/stocking)
SELECT SUM(HOUR(STR_TO_DATE(TRIM(sh.StartTime), '%H:%i')) < CAST(s.OpeningHour AS SIGNED)) AS start_before_open,
       SUM(HOUR(STR_TO_DATE(TRIM(sh.EndTime),   '%H:%i')) > CAST(s.ClosingHour AS SIGNED)) AS end_after_close,
       COUNT(*) AS total_shifts
FROM raw_staffshifts sh JOIN raw_stores s ON s.StoreID = TRIM(sh.StoreID);

-- 7i. Employee date consistency
SELECT SUM(STR_TO_DATE(TRIM(HireDate), '%Y-%m-%d') < STR_TO_DATE(TRIM(BirthDate), '%Y-%m-%d')) AS hired_before_birth,
       SUM(STR_TO_DATE(TRIM(HireDate), '%Y-%m-%d') > '2025-12-31')                              AS hired_after_2025
FROM raw_employees;

-- 7j. Reconciliation: hours in Employees (Task2... column) vs. total from StaffShifts
WITH s AS (
  SELECT TRIM(EmployeeID) AS id,
         SUM(CAST(ScheduledHours AS DECIMAL(14,2))) AS sched,
         SUM(CAST(AbsentHours    AS DECIMAL(14,2))) AS absent
  FROM raw_staffshifts GROUP BY TRIM(EmployeeID))
SELECT COUNT(*) AS employees_mismatch
FROM raw_employees e JOIN s ON s.id = TRIM(e.EmployeeID)
WHERE ABS(CAST(e.Task2ScheduledHours2025 AS DECIMAL(14,2)) - s.sched)  > 0.5
   OR ABS(CAST(e.Task2AbsentHours2025    AS DECIMAL(14,2)) - s.absent) > 0.5;

-- 7k. Price/cost at the line-item level vs. the product master (REVIEW: selling price & cost may deviate from the standard)
SELECT SUM(CAST(li.UnitPriceCAD AS DECIMAL(14,4))     <> CAST(p.ListPriceCAD AS DECIMAL(14,4)))        AS price_differs_from_list,
       SUM(CAST(li.UnitCostAtSaleCAD AS DECIMAL(14,4)) <> CAST(p.StandardUnitCostCAD AS DECIMAL(14,4))) AS cost_differs_from_standard,
       COUNT(*) AS total_lines
FROM raw_saleslineitems li JOIN raw_products p ON p.ProductID = TRIM(li.ProductID);