-- CREATE DATABASE retail;
USE retail;
SET GLOBAL local_infile = 1;

-- 1. import data store
CREATE TABLE raw_stores (
  StoreID        VARCHAR(50),
  StoreName      VARCHAR(150),
  City           VARCHAR(100),
  Province       VARCHAR(20),
  BusinessUnit   VARCHAR(100),
  Division       VARCHAR(100),
  FloorAreaSqFt  VARCHAR(50),
  OpeningHour    VARCHAR(50),
  ClosingHour    VARCHAR(50)
);

LOAD DATA LOCAL INFILE 'C:/Users/shabrina wibowo/Downloads/TASK 2/data/data/Stores.csv'
INTO TABLE raw_stores
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\r\n'
IGNORE 1 LINES;

-- 2. import data employee
CREATE TABLE raw_employees (
  EmployeeID               VARCHAR(50),
  SourceRecordID           VARCHAR(50),
  StoreID                  VARCHAR(50),
  Department               VARCHAR(100),
  JobTitle                 VARCHAR(150),
  Gender                   VARCHAR(30),
  BirthDate                VARCHAR(50),
  HireDate                 VARCHAR(50),
  AgeYears                 VARCHAR(50),
  LengthOfServiceYears     VARCHAR(50),
  EmploymentType           VARCHAR(30),
  HourlyRateCAD            VARCHAR(50),
  Task1ScheduledHours2025  VARCHAR(50),
  Task1AbsentHours         VARCHAR(50),
  Task1AbsenceRate         VARCHAR(50),
  Task2ScheduledHours2025  VARCHAR(50),
  Task2AbsentHours2025     VARCHAR(50),
  AbsenceValueBasis        VARCHAR(100)
);

LOAD DATA LOCAL INFILE 'C:/Users/shabrina wibowo/Downloads/TASK 2/data/data/Employees.csv'
INTO TABLE raw_employees
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\r\n'
IGNORE 1 LINES;

-- 3. import data products
CREATE TABLE raw_products (
  ProductID            VARCHAR(50),
  ProductName          VARCHAR(250),
  Category             VARCHAR(100),
  StandardUnitCostCAD  VARCHAR(50),
  ListPriceCAD         VARCHAR(50)
);

LOAD DATA LOCAL INFILE 'C:/Users/shabrina wibowo/Downloads/TASK 2/data/data/Products.csv'
INTO TABLE raw_products
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\r\n'
IGNORE 1 LINES;

-- 4. import data store foot fall
CREATE TABLE raw_storefootfall (
  StoreID          VARCHAR(50),
  ObservationDate  VARCHAR(50),
  HourOfDay        VARCHAR(20),
  VisitorCount     VARCHAR(50)
);

LOAD DATA LOCAL INFILE 'C:/Users/shabrina wibowo/Downloads/TASK 2/data/data/StoreFootfall.csv'
INTO TABLE raw_storefootfall
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\r\n'
IGNORE 1 LINES;

-- 4. import data staff shifts
CREATE TABLE raw_staffshifts (
  ShiftID         VARCHAR(50),
  EmployeeID      VARCHAR(50),
  StoreID         VARCHAR(50),
  ShiftDate       VARCHAR(50),
  StartTime       VARCHAR(20),
  EndTime         VARCHAR(20),
  ScheduledHours  VARCHAR(50),
  WorkedHours     VARCHAR(50),
  AbsentHours     VARCHAR(50),
  OvertimeHours   VARCHAR(50),
  LabourCostCAD   VARCHAR(50)
);

LOAD DATA LOCAL INFILE 'C:/Users/shabrina wibowo/Downloads/TASK 2/data/data/StaffShifts.csv'
INTO TABLE raw_staffshifts
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\r\n'
IGNORE 1 LINES;

-- 5. import data sales transaction
CREATE TABLE raw_salestransactions (
  TransactionID          VARCHAR(50),
  StoreID                VARCHAR(50),
  TransactionDateTime    VARCHAR(50),
  TransactionType        VARCHAR(20),
  OriginalTransactionID  VARCHAR(50)
);

LOAD DATA LOCAL INFILE 'C:/Users/shabrina wibowo/Downloads/TASK 2/data/data/SalesTransactions.csv'
INTO TABLE raw_salestransactions
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\r\n'
IGNORE 1 LINES;

-- 6. import data sale line items
CREATE TABLE raw_saleslineitems (
  SalesLineID         VARCHAR(50),
  TransactionID       VARCHAR(50),
  ProductID           VARCHAR(50),
  Quantity            VARCHAR(50),
  UnitPriceCAD        VARCHAR(50),
  DiscountAmountCAD   VARCHAR(50),
  UnitCostAtSaleCAD   VARCHAR(50),
  OriginalSalesLineID VARCHAR(50)
);

LOAD DATA LOCAL INFILE 'C:/Users/shabrina wibowo/Downloads/TASK 2/data/data/SalesLineItems.csv'
INTO TABLE raw_saleslineitems
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\r\n'
IGNORE 1 LINES;