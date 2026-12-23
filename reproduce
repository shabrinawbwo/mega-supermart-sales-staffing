# How to reproduce or review Task 2

## Software
- MySQL Workbench 8.0 CE, connected to a MySQL server version 8.0 or later (the scripts use CTEs, `ROW_NUMBER` and `NTILE`).
- Tableau Public 2026.3 to open the dashboard.

## Inputs
Seven RDAMP tables for 2025 (Stores, Employees, Products, StaffShifts, SalesTransactions, SalesLineItems, StoreFootfall) and the data dictionary. They are not included in this repository; see `../data/README.md`.

## Ordered steps
1. Run `sql/01_setup_import.sql` to create database `retail` and the raw tables. I imported the files manually into tables with every column as text, then kept them unchanged as the `raw_` tables. The line-item table is large, so load it in batches to avoid lost-connection errors.
2. Run `sql/02_profiling.sql` for table sizes, keys, duplicates, invalid dates, orphans, missing values and sign checks.
3. Run `sql/03_cleaning.sql`. It builds the `clean_` tables, `review_` evidence tables, foreign keys and `cleaning_log`.
4. Run `sql/04_metrics_marts.sql`. It builds the store-hour sales mart, the store-day labour mart, the category mart, the staff coverage mart and the store-day mart, each with a primary key on its grain.
5. Run `sql/05_analysis.sql` for questions 1 to 5 and the follow-up checks.
6. Run `sql/06_export_for_dashboard.sql` and export the four tables to CSV (store-day, category-day, coverage-hour and store summary). In Workbench set the result limit to "Don't Limit" before exporting.
7. Connect the CSV exports to Tableau Public as separate data sources to refresh the dashboard.

## Control totals to check
| Check | Expected value |
| --- | --- |
| Net sales, line-level = hourly mart = category mart = export tables | 275,312,806.44 CAD |
| Clean transactions = mart transactions | 999,998 |
| Clean lines: Sale + Return | 2,397,351 + 25,000 |
| Records removed (transactions / lines / footfall rows) | 6 / 12 / 8 |
| Worked hours / labour cost | 1,907,866.50 / 50,578,008.36 CAD |
| Sale transactions in footfall hours = in all hours | 974,998 |
| Store-day mart rows (11 stores x 365 days) | 4,015, no duplicates |
| Scheduled staff hours = shift window hours | 1,953,745.25 |
| Footfall rows per store | 4,380 |
| Employee-to-shift reconciliation mismatches | 0 |

## Dashboard values to compare against
After building the dashboard, compare these figures with the SQL results: total net sales 275,312,806.44 CAD; ST04 net sales 56,588,603 CAD; ST09 net sales per worked hour 200.55 CAD; ST11 conversion 26.26%.

## Access limits
The raw data cannot be redistributed. Reviewers need access through RDAMP to rerun the scripts. The Tableau Public dashboard is viewable without the raw data.
