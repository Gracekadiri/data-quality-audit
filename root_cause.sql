-- Root cause checks: why each failing rule fails.
-- Run after dq_results.sql. Each query answers one question.


-- DQ-01 duplicates: are they spread out or bunched in a few invoices?
SELECT COUNT(DISTINCT Invoice) AS invoices_with_duplicates,
       (SELECT COUNT(DISTINCT Invoice) FROM raw_retail) AS total_invoices,
       SUM(copies - 1) AS extra_rows,
       MAX(copies) AS most_copies_of_one_row
FROM (
    SELECT Invoice, COUNT(*) AS copies
    FROM raw_retail
    GROUP BY Invoice, StockCode, Description, Quantity, InvoiceDate, Price, Customer_ID, Country
    HAVING COUNT(*) > 1
) AS dup;


-- DQ-03 missing customer ID: is it whole invoices (guest orders) or single lines?
SELECT invoice_type, COUNT(*) AS invoices
FROM (
    SELECT Invoice,
           CASE WHEN SUM(CASE WHEN Customer_ID IS NULL OR Customer_ID = '' THEN 1 ELSE 0 END) = COUNT(*) THEN 'All lines missing'
                WHEN SUM(CASE WHEN Customer_ID IS NULL OR Customer_ID = '' THEN 1 ELSE 0 END) = 0 THEN 'No lines missing'
                ELSE 'Some lines missing'
           END AS invoice_type
    FROM raw_retail
    GROUP BY Invoice
) AS inv
GROUP BY invoice_type;

-- DQ-03 by country: UK share of the missing rows
SELECT TOP 5 Country,
       COUNT(*) AS rows_missing_customer,
       CAST(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER () AS DECIMAL(5,1)) AS pct_of_missing
FROM raw_retail
WHERE Customer_ID IS NULL OR Customer_ID = ''
GROUP BY Country
ORDER BY rows_missing_customer DESC;

-- DQ-03 UK compared with other countries
SELECT CASE WHEN Country = 'United Kingdom' THEN 'United Kingdom' ELSE 'Other countries' END AS market,
       COUNT(*) AS total_rows,
       CAST(SUM(CASE WHEN Customer_ID IS NULL OR Customer_ID = '' THEN 1 ELSE 0 END) * 100.0 / COUNT(*) AS DECIMAL(5,1)) AS pct_missing
FROM raw_retail
GROUP BY CASE WHEN Country = 'United Kingdom' THEN 'United Kingdom' ELSE 'Other countries' END;

-- DQ-03 by year: is it getting better or worse?
SELECT YEAR(TRY_CONVERT(DATETIME2, InvoiceDate)) AS invoice_year,
       COUNT(*) AS total_rows,
       SUM(CASE WHEN Customer_ID IS NULL OR Customer_ID = '' THEN 1 ELSE 0 END) AS rows_missing_customer,
       CAST(SUM(CASE WHEN Customer_ID IS NULL OR Customer_ID = '' THEN 1 ELSE 0 END) * 100.0 / COUNT(*) AS DECIMAL(5,1)) AS pct_missing
FROM raw_retail
GROUP BY YEAR(TRY_CONVERT(DATETIME2, InvoiceDate))
ORDER BY invoice_year;


-- DQ-04, DQ-05, DQ-07: are the failing rows stock adjustments rather than sales?
-- (zero price and no customer is what a warehouse adjustment looks like)
SELECT rule_id,
       COUNT(*) AS failing_rows,
       SUM(CASE WHEN TRY_CAST(Price AS DECIMAL(12,3)) = 0 THEN 1 ELSE 0 END) AS zero_price_rows,
       SUM(CASE WHEN Customer_ID IS NULL OR Customer_ID = '' THEN 1 ELSE 0 END) AS no_customer_rows
FROM (
    SELECT 'DQ-04' AS rule_id, Price, Customer_ID FROM raw_retail
    WHERE (Invoice NOT LIKE 'C%' AND TRY_CAST(Quantity AS INT) < 0)
       OR (Invoice LIKE 'C%' AND TRY_CAST(Quantity AS INT) >= 0)
    UNION ALL
    SELECT 'DQ-05', Price, Customer_ID FROM raw_retail
    WHERE TRY_CAST(Price AS DECIMAL(12,3)) < 0
       OR (TRY_CAST(Price AS DECIMAL(12,3)) = 0 AND TRY_CAST(Quantity AS INT) > 0)
    UNION ALL
    SELECT 'DQ-07', Price, Customer_ID FROM raw_retail
    WHERE Description IS NULL OR Description = ''
) AS failing
GROUP BY rule_id
ORDER BY rule_id;

-- DQ-05 the negative prices
SELECT StockCode, Description, Price
FROM raw_retail
WHERE TRY_CAST(Price AS DECIMAL(12,3)) < 0;


-- DQ-02 non-product codes: which types carry the most value?
SELECT TOP 8 StockCode,
       MAX(Description) AS example_description,
       COUNT(*) AS row_count,
       CAST(SUM(ABS(TRY_CAST(Quantity AS INT) * TRY_CAST(Price AS DECIMAL(12,3)))) AS DECIMAL(14,2)) AS value
FROM raw_retail
WHERE StockCode NOT LIKE '[0-9][0-9][0-9][0-9][0-9]%'
GROUP BY StockCode
ORDER BY value DESC;


-- DQ-06 multiple descriptions: real conflicts, or just case and spacing?
SELECT CASE WHEN clean_versions = 1 THEN 'Case or spacing only' ELSE 'Different wording' END AS difference_type,
       COUNT(*) AS stock_codes
FROM (
    SELECT StockCode,
           COUNT(DISTINCT UPPER(LTRIM(RTRIM(Description)))) AS clean_versions
    FROM raw_retail
    WHERE Description IS NOT NULL AND Description <> ''
    GROUP BY StockCode
    HAVING COUNT(DISTINCT Description) > 1
) AS multi
GROUP BY CASE WHEN clean_versions = 1 THEN 'Case or spacing only' ELSE 'Different wording' END;

-- DQ-06 how many of those extra descriptions are warehouse notes (written in lower case, e.g. "damaged")
SELECT COUNT(DISTINCT StockCode) AS codes_with_lowercase_note,
       COUNT(DISTINCT Description) AS distinct_notes
FROM raw_retail
WHERE Description IS NOT NULL AND Description <> ''
  AND Description COLLATE Latin1_General_CS_AS = LOWER(Description) COLLATE Latin1_General_CS_AS
  AND StockCode IN (
      SELECT StockCode FROM raw_retail
      WHERE Description IS NOT NULL AND Description <> ''
      GROUP BY StockCode
      HAVING COUNT(DISTINCT Description) > 1);

-- DQ-06 the most common warehouse notes
SELECT TOP 10 Description, COUNT(*) AS row_count
FROM raw_retail
WHERE Description IS NOT NULL AND Description <> ''
  AND Description COLLATE Latin1_General_CS_AS = LOWER(Description) COLLATE Latin1_General_CS_AS
GROUP BY Description
ORDER BY row_count DESC;

-- total value of all rows, to put failed_value in context
SELECT CAST(SUM(ABS(TRY_CAST(Quantity AS INT) * TRY_CAST(Price AS DECIMAL(12,3)))) AS DECIMAL(14,2)) AS total_value
FROM raw_retail;
