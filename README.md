# Retail sales and staffing efficiency analysis

RDAMP educational case study using supplied simulation data. Not a paid client engagement.

## Business problem
Mega Supermart is an educational case organisation: a retailer with 11 stores. In this case study, leadership needs to understand how customer demand and staffing relate to retail sales, because managers report overtime, uneven staffing coverage and busy periods when customers struggle to find assistance. The case asks which stores and categories earn the most, which stores use labour most efficiently, how well shifts match footfall, whether absence relates to overtime and sales, which stores convert few visitors into purchases, and what operational changes to investigate.

## Scope and my role
- **Period:** calendar year 2025 (1 January to 31 December 2025), all 11 stores (ST01 to ST11), all supplied tables.
- **Tools I used:** MySQL (scripts need 8.0 or later) with MySQL Workbench 8.0 CE for preparation and analysis, and Tableau Public 2026.3 for the dashboard.
- **Individual project.** I completed it on my own. See "My contribution" for how AI assistance was used.

## Preview
![Dashboard preview](shabrina_dashboard_task2.png)

## Data and preparation
- **Source:** supplied RDAMP simulation data for 2025. Raw data is restricted and is not published here (see `data/README.md`).
- **Raw rows and grain:**

| Table | Raw rows | Grain |
| --- | --- | --- |
| Stores | 11 | store |
| Employees | 1,200 | employee |
| Products | 300 | product |
| StaffShifts | 258,799 | shift |
| SalesTransactions | 1,000,004 | transaction (Sale or Return) |
| SalesLineItems | 2,422,363 | sales line |
| StoreFootfall | 48,188 | store, date, hour (08:00 to 19:59) |

- **Raw tables preserved** (`raw_` prefix). Cleaned tables use `clean_`, evidence rows sit in `review_` tables and row counts in `cleaning_log`.
- **Records removed (from `cleaning_log`):**
  - Transactions: 6 removed (4 duplicate copies and 2 with an invalid timestamp), 1,000,004 raw to 999,998 clean.
  - Sales lines: 12 removed (5 lines for product PR9999, which is not in the product table, and 7 lines belonging to the 2 invalid-timestamp transactions).
  - Footfall: 8 duplicate rows removed (copies were identical).
  - Shifts, stores, products and employees: none removed.
- **Other cleaning decisions:**
  - Category spelling standardised ("electronics" became "Electronics").
  - 3 shifts with negative absent hours were restated from worked hours; checks showed no employee-to-shift mismatch afterwards and labour cost matched on all three.
  - 12 missing footfall visitor counts (all ST01) kept as NULL, not zero.
  - Return lines already carry negative quantity, so net sales need no ABS.
- **Control totals (2025, CAD):** net sales 275,312,806.44 (identical in the line-level check, the hourly mart, the category mart and the three net-sales export tables); worked hours 1,907,866.50; labour cost 50,578,008.36; 974,998 Sale transactions in footfall hours equal those in all hours.

## Questions and method
1. Which stores and categories earn the highest net sales and gross profit, and how do results vary by month, weekday and hour?
2. Which stores earn the most per worked labour hour, and where are labour cost and overtime unusually high relative to sales?
3. How well do shifts match footfall at peak times, given unknown absence timing?
4. Is absence associated with overtime, staff availability or sales? (Association only.)
5. Which stores have many visitors but few purchases?
6. What should leadership investigate, and what extra data would help?

**Methods:**
- **SQL:** profiling, cleaning log, table relationships with primary and foreign keys, CTEs, and window functions (`ROW_NUMBER` and `NTILE`) for ranking, medians and peak-hour groups.
- **Preventing double counting:** sales money (line items joined to transactions) and transaction counts were aggregated separately to store x date x hour, then joined one-to-one. Labour was aggregated to store x day, and footfall stayed at store x hour. Each mart has a primary key on its grain, so a duplicate would have made the build fail.
- **Measures (CAD):** net sales = quantity x unit price minus discount; gross profit = net sales minus quantity x historical unit cost at sale; sales per worked hour = net sales / worked hours; labour cost % = labour cost / net sales; overtime rate = overtime hours / worked hours; absence rate = absent hours / scheduled hours; conversion = Sale transactions / visitors, over hours with a known visitor count.
- **Hourly coverage:** each shift is spread over its clock hours, scaled by worked hours divided by window hours, so absence is assumed to be spread evenly across each shift.
- **Screening rules:** a store is flagged for review when its z-score for labour cost % or overtime % is above 1 across the 11 stores; peak hours are a store's top 20% of hours by visitors.
- **Dashboard:** Tableau Public from exported mart tables (store-day, category-day and coverage-hour).

## Findings
All results are for 2025, in CAD, from my cleaned and aggregated SQL tables.

| Finding from my results | Evidence and scope | Why it matters |
| --- | --- | --- |
| Vancouver (ST04) leads on sales and margin, and is the only store that sells above list price. | Net sales 56,588,603 CAD, about 20.6% of the 275,312,806.44 CAD total (source: `mart_store_day`). Gross margin 38.4% vs 36.2% to 36.3% in the other ten stores. Selling price vs list price: ST04 1.0350, every other store 1.0000 (source: clean line items and products). | The margin gap lines up with a higher realised price at ST04. The data cannot show why, so price and mix at ST04 are worth a review. |
| Brandon (ST09) and Regina (ST10) earn the most per labour hour but run the highest overtime. | Net sales per worked hour: ST09 200.55 CAD and ST10 193.74 CAD, against 119.04 CAD at ST08 (the lowest). Overtime as a share of worked hours: ST09 1.81% and ST10 1.83%, against 0.62% to 0.66% in the other nine stores. ST10 also has the highest absence rate (4.01% of scheduled hours). Source: `mart_store_day`, 11 stores. | High productivity and overtime pressure can coexist. These two stores are screened for review, and the data does not show that overtime causes either effect. |
| Low conversion sits in the lowest-traffic stores, not the busiest. | Conversion = Sale transactions / known visitors: Saskatoon (ST11) 26.26% (17,672 / 67,284), Brandon 29.09% (38,595 / 132,687) and Regina 29.54% (30,457 / 103,113), against Vancouver 38.16% (194,922 / 510,851). Source: `mart_coverage_store_hour`, hours with a known visitor count. | Low conversion is not the same as high visitor volume. The three lowest converters are also three of the lowest-traffic stores. |

## Recommendations
These are proposed actions, not achieved results.
1. **Review overtime at ST09 and ST10.** Owner: regional operations manager with the two store managers. Review period: one quarter. Success measure: overtime as a share of worked hours against the 2025 baseline, with sales per worked hour tracked alongside.
2. **Check the 119 store-hours that have visitors and sales but no scheduled shift (1,578 visitors and 284 Sale transactions).** Treat zero coverage as a modelled exception first: confirm whether it is a scheduling gap or missing shift records. 115 of the 119 fall at 08:00 or 19:00 in ST09, ST10 and ST11. Owner: workforce scheduling manager. Review period: next scheduling cycle. Success measure: a confirmed explanation for each store-hour.
3. **Investigate conversion at ST11, ST09 and ST10 using like-for-like comparisons** (same weekday and time block) before acting. Owner: store managers with the regional manager. Review period: one quarter. Success measure: conversion in percentage points on matched hours.
4. **Review the November and December discount level.** Owner: merchandising lead. Success measure: a promotion calendar that separates discounts from seasonality.
5. **Request extra data:** absence timing, promotion calendar and a service-quality measure, so that the case can be tested properly.

## Limitations
- Absence timing is unknown, so hourly effective staff is an estimate, not an observation.
- Visitors per staff member is a relative comparison only, not a service standard.
- Eleven stores only; z-scores and rankings are screening tools.
- All absence, overtime and conversion results are associations. The positive correlation between absence and sales per worked hour is partly arithmetic, because absence lowers worked hours, which is the denominator.
- 12 footfall hours (ST01) have no visitor count and are excluded from conversion and coverage ratios.
- 119 store-hours have visitors and sales but no scheduled shift; the data cannot tell a schedule gap from missing shift records.
- Net sales and gross profit are lower than they would be if the 5 PR9999 line items had been kept; those lines (502.53 CAD gross value) were removed. I also removed 2 invalid-timestamp transactions (7 lines, 606.33 CAD gross value).
- Overtime cost assumes the 1.5x rule read from the data dictionary; the checks I ran do not test the multiplier.
- Discounts rise from about 0.95% of gross sales in January to October to 5.93% in November and 5.78% in December, and gross margin falls from about 37.3% to about 34.0%. With no promotion calendar, discounts cannot be separated from seasonality.
- The data is very regular (for example, gross margin of about 37.3% each month from January to October), which is unusual for real retail data.
- The data does not measure "customers struggling to find assistance", so that complaint cannot be confirmed or ruled out.

## My contribution
- I imported the supplied tables into MySQL, ran the profiling, cleaning, mart-building and analysis scripts section by section, reported errors and results, and exported the dashboard tables.
- I built the Tableau Public dashboard and wrote the management report.
- I used AI assistance (Claude) to draft the SQL scripts and step-by-step guidance. I executed them, resolved errors and checked the control totals.
- This is an individual project; no teammates contributed.

## How to reproduce or review
See [reproduction steps](Reproduce.md).
- Report: [`reports/Task 2_Report`](Shabrina_Task_2_Report.pdf)
- SQL: [`sql/importing`](shabrina_1_importing_file.sql)
[`sql/profiling`](shabrina_2_profiling_data.sql)
[`sql/cleaning`](shabrina_3_cleaning_data.sql)
[`sql/metrics`](shabrina_4_metrics.sql)
[`sql/analysis`](shabrina_5_analysis.sql)
[`sql/exporting`](shabrina_6_export_fo_dashboard.sql)
(scripts 01 to 06)
- Dashboard: [Tableau Public](https://public.tableau.com/views/task2_17953829718600/Dashboard1)
- Raw data is not publicly available. See [`data/README.md`](data-README.md).

## What I improved after feedback
**Feedback received** (written feedback on the Task 2 submission). The reviewer called it a strong SQL-led submission with good reconciliation and useful insight, and asked for these improvements:
- **SQL:** keep the unknown-product financial amounts; add a Sale-only average purchase value; resolve the missing-visitor export inconsistency; make the batch loader reproducible; reconcile hourly coverage to worked-hour totals.
- **Dashboard:** supply a working link; add the missing KPI summaries; show store gross profit; replace stacked category sales and profit bars; clarify rate formats and demand and staffing units; fix the clipped card; show the reporting period, currency and coverage assumptions.
- **Report:** treat zero coverage as a modelled exception; give owners and evaluation periods; keep causal explanations proportionate; correct the description of removed records; make the presentation match the final exports.

**Status: not yet implemented.** I have not yet made these changes. Planned next steps follow the list above, starting with the SQL items and the dashboard KPI and units fixes. The recommendations in this README already treat zero coverage as an exception to confirm and name owners and review periods, and its removed-record counts come from the cleaning log. I will update this section only when each change has been made and checked.

**Technical fixes I made during the work** (not from feedback):
- The planned absolute-value fix for 3 negative absence values did not make the worked-hours formula match, so I restated absence from worked hours and confirmed the employee-to-shift reconciliation and labour cost matched.
- Missing visitor counts stay NULL rather than deleting the hour.
- Several MySQL errors (`LOAD DATA`, `only_full_group_by`, strict-mode date conversion, lost connection on large loads, duplicate foreign-key name and safe-update mode) were fixed with script changes. Large tables are loaded in batches.

## Credits and data access
Case provided through Realcare Data Analytics Mentorship Programme (RDAMP).
Source materials and the data dictionary were supplied by RDAMP. No instructor solutions are included. The supplied raw data is not published here; an authorised reviewer can obtain the inputs through RDAMP. No open-data licence is claimed.
