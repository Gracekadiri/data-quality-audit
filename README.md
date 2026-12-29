# Retail Data Quality Audit

A SQL audit of just over a million retail transactions that scores the data against seven rules, shows what each problem is worth in sales value, and traces the main problems back to their cause.

## Problem Statement

A UK online gift retailer, whose customers are mostly wholesalers, uses its transaction data for two things: monthly revenue reporting and customer analysis. Both depend on the data being right. If the same sale is recorded twice, revenue is overstated. If an order has no customer attached, it drops out of every customer metric. Before anyone builds reports on this data, the question is simple: can the numbers be trusted, and if not, where exactly does it go wrong?

## Objectives

- Turn "is the data clean?" into specific rules that can be tested and re-run
- Score each rule against a target and give it an owner
- Show the size of each problem in rows and in sales value, not just as a percentage
- Find out why the biggest problems happen
- Give each failing rule a clear next step

## Data Source

[Online Retail II](https://archive.ics.uci.edu/dataset/502/online+retail+ii), UCI Machine Learning Repository. 1,067,371 invoice lines from a UK-based online gift retailer, December 2009 to December 2011, supplied as two yearly sheets. The dataset is not included in this repository.

## Tools & Technologies

- Microsoft SQL Server (T-SQL, SSMS) for profiling, rules and root-cause checks
- Power BI (DAX, SVG measures) for the scorecard

## Approach

1. **Load and profile.** Combined the two yearly tables and checked row counts, missing values, data types, date range, duplicates, negative quantities, prices and stock codes (`checks.sql`).
2. **Define the rules.** Turned what profiling found into seven rules, each with a definition, a target, a weight and an owner. The weights reflect what matters most for revenue reporting and customer analysis.
3. **Store the results.** `dq_results.sql` runs every rule and adds the results to the `dq_results` table with a run date, the number of failing rows and their sales value. Earlier runs are kept, so the scores can be tracked over time.
4. **Find the causes.** Followed each failing rule back to the rows behind it (`root_cause.sql`).
5. **Build the scorecard.** Power BI shows a weighted overall score, a score per dimension and a status for each rule: green if it meets the target, amber if it is up to 2 points below, red if more.

### The rules

| Rule | Dimension | Check | Target | Why this target | Owner |
|---|---|---|---|---|---|
| DQ-01 | Uniqueness | No duplicate rows | 100% | An exact copy of an invoice line counts the same sale twice | Data Engineering |
| DQ-02 | Validity | Only products recorded as sales | 100% | Postage, fees and adjustments are not product sales and inflate product revenue | Finance Ops |
| DQ-03 | Completeness | Customer ID present | 95% | Some one-off orders without an account are expected, but beyond 5% customer metrics stop being reliable | Sales Operations |
| DQ-04 | Consistency | Negative quantity only on cancellations | 99.5% | A small number of manual corrections is normal | Warehouse |
| DQ-05 | Validity | Valid prices | 99.5% | Free samples happen, but rarely | Finance Ops |
| DQ-06 | Consistency | One description per stock code | 99% | Occasional product renames are expected | Product Team |
| DQ-07 | Completeness | Description present | 99% | Description is for display only, so it carries the lowest weight | Product Team |

## Key Findings

Overall score **92.1%** against a target of 98.8%. Four of seven rules are red.

| Rule | Score | Failing rows | Value affected |
|---|---|---|---|
| DQ-01 No duplicate rows | 96.8% | 34,335 | £560,951 |
| DQ-02 Only products as sales | 99.4% | 6,093 | £1,823,171 |
| DQ-03 Customer ID present | 77.2% | 243,007 | £3,820,120 |
| DQ-04 Negative quantity only on cancellations | 99.7% | 3,458 | £374 |
| DQ-05 Valid prices | 99.7% | 2,750 | £158,676 |
| DQ-06 One description per stock code | 76.8% | 1,190 stock codes | n/a |
| DQ-07 Description present | 99.6% | 4,382 | £0 |

Value is quantity × price of the failing rows, ignoring the sign. Total value across all rows is £22.66m. Rules overlap, so the values should not be added together.

**1. Almost a quarter of sales have no customer, and it happens per order, not per line.** 22.8% of rows (£3.82m, 17% of all value) have no Customer ID. In every case the whole invoice is missing it: 8,752 invoices have no customer on any line, and no invoice is missing it on only some lines. 98.8% of these rows are UK sales, and 24.5% of UK rows are affected compared with 3.5% for other countries. This points to a UK order channel where orders are taken without a customer account, not to random entry errors. It has not improved over time (21.1% in 2010, 23.9% in 2011).

**2. Warehouse stock adjustments are being recorded as sales lines.** This one cause explains four rules:
- DQ-04: 3,457 of 3,458 rows with an unexplained negative quantity have a zero price and no customer.
- DQ-05: 2,745 of 2,750 invalid prices are zero-price lines.
- DQ-07: all 4,382 lines with no description have a zero price and no customer.
- DQ-06: 623 of the 1,190 stock codes with more than one description (52%) have a warehouse note written into the description field. The most common are "check", "?", "damages", "damaged", "found" and "missing".

**3. Duplicates are widespread, not a one-off.** 34,335 extra copies of rows, worth £560,951, spread across 5,391 invoices (10% of all invoices). One line appears 20 times.

**4. £1.82m of non-product value sits in the sales data.** The largest are manual entries with no product code (£764,991), Amazon fees (£328,782), postage (£322,667 for dotcom postage and £142,854 for standard postage) and bad debt adjustments (£169,738).

**5. The negative prices are bad debt write-offs.** All £158,676 of DQ-05's value comes from five "Adjust bad debt" lines.

## Business Recommendations

| Finding | Owner | Action |
|---|---|---|
| Missing Customer ID | Sales Operations | Find the UK channel that creates orders without an account and make Customer ID required when an order is created there |
| Stock adjustments as sales | Warehouse | Record damages, losses and stock checks in a separate stock movements table with a reason code, not as invoice lines. Stop writing notes into the product description |
| Duplicates | Data Engineering | Remove exact copies when loading, and find where in the order process lines are being entered twice |
| Non-product value | Finance Ops | Move postage, fees and manual entries to their own table or flag them, so product revenue is reported separately. Require a product code on manual entries |
| Bad debt write-offs | Finance Ops | Post bad debt in the finance system, not as sales lines with negative prices |
| Multiple descriptions | Product Team | Keep one approved description per stock code in a product table and look it up, rather than typing it on each line |

## Outcomes / Impact

- Showed that £3.82m of sales (17% of value) cannot be used for customer analysis, and narrowed the cause to one UK order channel
- Traced four separate rule failures back to one process problem, so one fix (separating stock adjustments from sales) improves four scores
- Put a value on each problem, so owners can see which fixes matter most
- Built the checks to be re-run after each data load, with results kept over time to show whether things are improving

## Dashboard Preview

[View Scorecard](https://app.powerbi.com/view?r=eyJrIjoiZmM4NjZiMGItODg0OC00YWM3LTlkMjYtOTczMzAyYWIzMDQ3IiwidCI6IjE0MGFiMzg5LWIxNGItNDE1My1iOWFiLTNiMzMzYjdhNzhiMyJ9)

![Data Quality Scorecard](images/scorecard.png)

## Files in this Repository

| File | What it does |
|---|---|
| `checks.sql` | Combines the two yearly tables and profiles the data |
| `create_dq_results.sql` | Creates the results table (run once) |
| `dq_results.sql` | Runs the seven rules and adds the results to `dq_results` |
| `root_cause.sql` | Queries behind the Key Findings |
| `data_quality_scorecard.pbix` | Power BI scorecard |
| `images/scorecard.png` | Scorecard screenshot |
