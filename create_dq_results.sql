-- Creates the dq_results table. Run this once.
-- dq_results.sql adds new rows on every run, so past results are kept.

IF OBJECT_ID('dq_results') IS NULL
CREATE TABLE dq_results (
    rule_id         VARCHAR(10),
    dimension       VARCHAR(20),
    check_name      VARCHAR(100),
    rule_owner      VARCHAR(50),
    weight          DECIMAL(5,2),
    target          DECIMAL(6,4),
    total_records   INT,
    failed_records  INT,
    failed_value    DECIMAL(14,2),
    run_date        DATETIME2
);
