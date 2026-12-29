-- Adds the result of each data quality rule to dq_results.
-- Run after loading new data. Earlier runs are kept for the trend.
-- failed_value is the value (quantity x price) of the failing rows, ignoring the sign.

DECLARE @run_date DATETIME2 = SYSDATETIME();
DECLARE @total_rows INT = (SELECT COUNT(*) FROM raw_retail);


-- DQ-01 duplicates (extra copies of identical rows)
INSERT INTO dq_results (rule_id, dimension, check_name, rule_owner, weight, target, total_records, failed_records, failed_value, run_date)
SELECT 'DQ-01', 'Uniqueness', 'No duplicate rows', 'Data Engineering', 0.25, 1.0000, @total_rows,
       ISNULL(SUM(copies - 1), 0),
       ISNULL(SUM(ABS((copies - 1) * line_value)), 0),
       @run_date
FROM (
    SELECT COUNT(*) AS copies,
           TRY_CAST(Quantity AS INT) * TRY_CAST(Price AS DECIMAL(12,3)) AS line_value
    FROM raw_retail
    GROUP BY Invoice, StockCode, Description, Quantity, InvoiceDate, Price, Customer_ID, Country
    HAVING COUNT(*) > 1
) AS dup;

-- DQ-02 postage, fees and adjustments recorded as sales
INSERT INTO dq_results (rule_id, dimension, check_name, rule_owner, weight, target, total_records, failed_records, failed_value, run_date)
SELECT 'DQ-02', 'Validity', 'Only products recorded as sales', 'Finance Ops', 0.20, 1.0000, @total_rows,
       COUNT(*),
       ISNULL(SUM(ABS(TRY_CAST(Quantity AS INT) * TRY_CAST(Price AS DECIMAL(12,3)))), 0),
       @run_date
FROM raw_retail
WHERE StockCode NOT LIKE '[0-9][0-9][0-9][0-9][0-9]%';

-- DQ-03 missing customer ID
INSERT INTO dq_results (rule_id, dimension, check_name, rule_owner, weight, target, total_records, failed_records, failed_value, run_date)
SELECT 'DQ-03', 'Completeness', 'Customer ID present', 'Sales Operations', 0.20, 0.9500, @total_rows,
       COUNT(*),
       ISNULL(SUM(ABS(TRY_CAST(Quantity AS INT) * TRY_CAST(Price AS DECIMAL(12,3)))), 0),
       @run_date
FROM raw_retail
WHERE Customer_ID IS NULL OR Customer_ID = '';

-- DQ-04 negative quantity without a cancellation, or a cancellation with a positive quantity
INSERT INTO dq_results (rule_id, dimension, check_name, rule_owner, weight, target, total_records, failed_records, failed_value, run_date)
SELECT 'DQ-04', 'Consistency', 'Negative quantity only on cancellations', 'Warehouse', 0.10, 0.9950, @total_rows,
       COUNT(*),
       ISNULL(SUM(ABS(TRY_CAST(Quantity AS INT) * TRY_CAST(Price AS DECIMAL(12,3)))), 0),
       @run_date
FROM raw_retail
WHERE (Invoice NOT LIKE 'C%' AND TRY_CAST(Quantity AS INT) < 0)
   OR (Invoice LIKE 'C%' AND TRY_CAST(Quantity AS INT) >= 0);

-- DQ-05 negative prices, or sales at zero price
INSERT INTO dq_results (rule_id, dimension, check_name, rule_owner, weight, target, total_records, failed_records, failed_value, run_date)
SELECT 'DQ-05', 'Validity', 'Valid prices', 'Finance Ops', 0.10, 0.9950, @total_rows,
       COUNT(*),
       ISNULL(SUM(ABS(TRY_CAST(Quantity AS INT) * TRY_CAST(Price AS DECIMAL(12,3)))), 0),
       @run_date
FROM raw_retail
WHERE TRY_CAST(Price AS DECIMAL(12,3)) < 0
   OR (TRY_CAST(Price AS DECIMAL(12,3)) = 0 AND TRY_CAST(Quantity AS INT) > 0);

-- DQ-06 stock codes with more than one description (counted per stock code, not per row, so no value)
INSERT INTO dq_results (rule_id, dimension, check_name, rule_owner, weight, target, total_records, failed_records, failed_value, run_date)
SELECT 'DQ-06', 'Consistency', 'One description per stock code', 'Product Team', 0.10, 0.9900,
       (SELECT COUNT(DISTINCT StockCode) FROM raw_retail),
       COUNT(*),
       NULL,
       @run_date
FROM (
    SELECT StockCode
    FROM raw_retail
    WHERE Description IS NOT NULL AND Description <> ''
    GROUP BY StockCode
    HAVING COUNT(DISTINCT Description) > 1
) AS multi;

-- DQ-07 missing description
INSERT INTO dq_results (rule_id, dimension, check_name, rule_owner, weight, target, total_records, failed_records, failed_value, run_date)
SELECT 'DQ-07', 'Completeness', 'Description present', 'Product Team', 0.05, 0.9900, @total_rows,
       COUNT(*),
       ISNULL(SUM(ABS(TRY_CAST(Quantity AS INT) * TRY_CAST(Price AS DECIMAL(12,3)))), 0),
       @run_date
FROM raw_retail
WHERE Description IS NULL OR Description = '';


-- check the latest run
SELECT rule_id, dimension, check_name, total_records, failed_records, failed_value,
       CAST(1.0 - failed_records * 1.0 / total_records AS DECIMAL(6,4)) AS score,
       target
FROM dq_results
WHERE run_date = (SELECT MAX(run_date) FROM dq_results)
ORDER BY rule_id;
