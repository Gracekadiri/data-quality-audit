-- Data quality audit: Online Retail II (UCI)

-- Combining the two yearly tables so we have the full dataset in one place
SELECT * INTO raw_retail
FROM raw_retail_2009_2010
UNION ALL
SELECT * FROM raw_retail_2010_2011;

-- Quick sanity check to make sure all rows loaded (should match UCI docs)
SELECT COUNT(*) AS total_rows FROM raw_retail;


-- Checking for nulls and empty strings across the board
SELECT
    COUNT(*) AS total_rows,
    SUM(CASE WHEN Invoice     IS NULL OR Invoice     = '' THEN 1 ELSE 0 END) AS missing_invoice,
    SUM(CASE WHEN StockCode   IS NULL OR StockCode   = '' THEN 1 ELSE 0 END) AS missing_stockcode,
    SUM(CASE WHEN Description IS NULL OR Description = '' THEN 1 ELSE 0 END) AS missing_description,
    SUM(CASE WHEN Quantity    IS NULL OR Quantity    = '' THEN 1 ELSE 0 END) AS missing_quantity,
    SUM(CASE WHEN InvoiceDate IS NULL OR InvoiceDate = '' THEN 1 ELSE 0 END) AS missing_invoicedate,
    SUM(CASE WHEN Price       IS NULL OR Price       = '' THEN 1 ELSE 0 END) AS missing_price,
    SUM(CASE WHEN Customer_ID IS NULL OR Customer_ID = '' THEN 1 ELSE 0 END) AS missing_customerid,
    SUM(CASE WHEN Country     IS NULL OR Country     = '' THEN 1 ELSE 0 END) AS missing_country
FROM raw_retail;


-- Verifying Quantity, Price, and Date data types
SELECT
    SUM(CASE WHEN TRY_CAST(Quantity AS INT)           IS NULL THEN 1 ELSE 0 END) AS invalid_quantity,
    SUM(CASE WHEN TRY_CAST(Price AS DECIMAL(12,3))    IS NULL THEN 1 ELSE 0 END) AS invalid_price,
    SUM(CASE WHEN TRY_CONVERT(DATETIME2, InvoiceDate) IS NULL THEN 1 ELSE 0 END) AS invalid_date
FROM raw_retail;

-- Verifying the date range 
SELECT
    MIN(TRY_CONVERT(DATETIME2, InvoiceDate)) AS first_date,
    MAX(TRY_CONVERT(DATETIME2, InvoiceDate)) AS last_date
FROM raw_retail;


-- Checking for duplicate rows
SELECT COUNT(*) AS duplicate_sets
FROM (
    SELECT COUNT(*) AS copies
    FROM raw_retail
    GROUP BY Invoice, StockCode, Description, Quantity, InvoiceDate, Price, Customer_ID, Country
    HAVING COUNT(*) > 1
) AS dup;

-- extra copies (keeping one of each)
SELECT SUM(copies - 1) AS extra_rows
FROM (
    SELECT COUNT(*) AS copies
    FROM raw_retail
    GROUP BY Invoice, StockCode, Description, Quantity, InvoiceDate, Price, Customer_ID, Country
    HAVING COUNT(*) > 1
) AS dup;

-- revenue counted more than once because of duplicates
SELECT SUM((copies - 1) * line_value) AS duplicated_revenue
FROM (
    SELECT COUNT(*) AS copies,
           TRY_CAST(Quantity AS INT) * TRY_CAST(Price AS DECIMAL(12,3)) AS line_value
    FROM raw_retail
    GROUP BY Invoice, StockCode, Description, Quantity, InvoiceDate, Price, Customer_ID, Country
    HAVING COUNT(*) > 1
) AS dup;

-- total revenue as recorded, for comparison
SELECT SUM(TRY_CAST(Quantity AS INT) * TRY_CAST(Price AS DECIMAL(12,3))) AS revenue_as_recorded
FROM raw_retail;


-- quantities and cancellations (cancelled invoices start with C)
SELECT
    SUM(CASE WHEN Invoice LIKE 'C%' THEN 1 ELSE 0 END)                                       AS cancellation_rows,
    SUM(CASE WHEN Invoice LIKE 'C%' AND TRY_CAST(Quantity AS INT) >= 0 THEN 1 ELSE 0 END)     AS cancelled_but_positive_qty,
    SUM(CASE WHEN Invoice NOT LIKE 'C%' AND TRY_CAST(Quantity AS INT) < 0 THEN 1 ELSE 0 END)  AS negative_qty_not_cancelled,
    SUM(CASE WHEN TRY_CAST(Quantity AS INT) = 0 THEN 1 ELSE 0 END)                            AS zero_qty
FROM raw_retail;

-- what are the negative quantities that are not cancellations
SELECT TOP 20 Description, Price, COUNT(*) AS row_count
FROM raw_retail
WHERE Invoice NOT LIKE 'C%'
  AND TRY_CAST(Quantity AS INT) < 0
GROUP BY Description, Price
ORDER BY row_count DESC;

-- the one cancellation with a positive quantity
SELECT * FROM raw_retail
WHERE Invoice LIKE 'C%' AND TRY_CAST(Quantity AS INT) >= 0;


-- negative prices and sales at zero price
SELECT
    SUM(CASE WHEN TRY_CAST(Price AS DECIMAL(12,3)) < 0 THEN 1 ELSE 0 END) AS negative_price,
    SUM(CASE WHEN TRY_CAST(Price AS DECIMAL(12,3)) = 0
             AND TRY_CAST(Quantity AS INT) > 0 THEN 1 ELSE 0 END)          AS zero_price_sales
FROM raw_retail;


-- non-product codes (product codes start with 5 digits, e.g. 85123A)
SELECT COUNT(*) AS non_product_rows
FROM raw_retail
WHERE StockCode NOT LIKE '[0-9][0-9][0-9][0-9][0-9]%';

-- which ones, and how much value they add to sales
SELECT TOP 15
    StockCode,
    MAX(Description) AS example_description,
    COUNT(*) AS row_count,
    SUM(TRY_CAST(Quantity AS INT) * TRY_CAST(Price AS DECIMAL(12,3))) AS total_value
FROM raw_retail
WHERE StockCode NOT LIKE '[0-9][0-9][0-9][0-9][0-9]%'
GROUP BY StockCode
ORDER BY row_count DESC;


-- stock codes with more than one description
SELECT COUNT(*) AS codes_with_multiple_descriptions
FROM (
    SELECT StockCode
    FROM raw_retail
    WHERE Description IS NOT NULL
    GROUP BY StockCode
    HAVING COUNT(DISTINCT Description) > 1
) AS multi;

SELECT COUNT(DISTINCT StockCode) AS total_stock_codes
FROM raw_retail;