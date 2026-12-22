# Ecommerce-Business-SQL

SQL analysis of the Olist Brazilian e-commerce data (99,441 orders, Sep 2016 - Oct 2018): schema design, cleaning, 65 tests against the project guide, 25 business questions answered with joins, CTEs, window functions, cohorts and RFM, reusable views and functions. Built on PostgreSQL 16, cross-checked with an independent pandas calculation.

![Olist e-commerce business analysis in SQL](images/00_hero.png)

## Gallery

| | |
|---|---|
| ![Monthly revenue](images/01_monthly_revenue.png) | ![Top categories](images/02_top_categories.png) |
| ![Revenue by state](images/03_revenue_by_state.png) | ![Cohort retention](images/04_cohort_retention.png) |
| ![Delivery by state](images/05_delivery_by_state.png) | ![Review by delay](images/06_review_by_delay.png) |
| ![RFM segments](images/07_rfm_segments.png) | ![Payments](images/08_payments.png) |
| ![Seller concentration](images/09_seller_concentration.png) | ![Guide checks](images/10_guide_checks.png) |

## Key findings

1. **Revenue R$13.59 M** (+R$2.25 M freight) from 99,441 orders. Average order value R$137.75 (median R$86.90) on the 98,666 orders that have items.
2. **Fast growth, one big spike.** Orders per month went from 800 (Jan 2017) to about 6,750 (Jan-Aug 2018); Jan-Aug revenue is 2.37x the year before. November 2017 peaked at 7,544 orders: the Black Friday day itself sold 6.0x an average November day, and the month is 1.63x the Aug-Oct 2017 average.
3. **Concentrated in the south-east.** SP 38.3% of revenue, SP + RJ + MG 63.4%. Health & beauty (R$1.26 M), watches & gifts (R$1.21 M) and bed-bath-table (R$1.04 M) lead by revenue; bed-bath-table leads by units.
4. **Retention is the weakness.** 96.9% of the 96,096 customers bought once. Of a monthly cohort only 0.48% orders again the next month and 0.18% a year later. In the RFM view the loyal segments are 3% of customers and 5.6% of revenue, while "big recent one-timers" (15.5% of customers) bring 29% of revenue: that is the win-back target.
5. **Payments.** Credit card 73.9% of payment records (3.51 installments on average), boleto 19.0%, voucher 5.6%, debit 1.5%. Installments climb from 2.1 on orders under R$50 to 7.2 above R$500. 2.3% of orders mix card and voucher.
6. **Delivery is slow far from São Paulo, but slow is not the same as late.** Average 12.1 days (median 10); SP 8.3 days against RR 29.0, AP 26.7 and AM 26.0. Yet those states are rarely late (AM 2.8%, AP 3.0%) because their estimates are long. The late deliveries are in the north-east (AL 21.4%, MA 17.4%, SE 15.2%) and in three bad months: Nov 2017 12.4%, Feb 2018 14.1%, Mar 2018 19.0%. Overall 6.77% are late.
7. **Late delivery wrecks the review.** Late orders average 2.27 stars against 4.29 on time (Welch t = -100.8, p < 1e-300) and 62% of them get 1-2 stars. The score falls with every day of delay: 3.29 for 1-3 days late, 1.70 beyond a week.
8. **Seller concentration.** The top 10% of sellers make 67.6% of revenue, the top 20% make 82.7%. Only 2 sellers meet the risk rule (average review below 3 and more than 50 orders), both in SP.
9. **Data integrity.** 775 orders have no items (603 unavailable, 164 canceled, 8 stuck in created / invoiced / shipped). 249 orders have payments that differ from items + freight by more than R$1: 229 are card installments paid with interest, 17 paid less and 3 paid slightly more with a single payment. Vouchers explain none of them.

## Tableau version

![Tableau dashboard](images/11_tableau_dashboard.png)

A Tableau dashboard of the main findings: [`tableau/Olist_Business_Dashboard.twbx`](tableau/Olist_Business_Dashboard.twbx), a packaged workbook with the data inside as extracts. One dashboard, four sheets, each with a plain-language title and readable axes:

- **Revenue per month**, Jan 2017 to Aug 2018.
- **Top 10 categories by revenue**, the top 3 in orange.
- **Days to deliver by state**, slowest first, coloured by region group (blue South and South-East, orange Centre-West and North-East, red North).
- **Average review score by delivery against the estimate**, red from 4 days late.

The numbers are results of the SQL files, copied to [`tableau/data/`](tableau/data); Tableau does no new calculation. Three of the four CSVs carry one extra text column (`highlight`, `region`, `status`) that only exists to colour the bars.

- **Open it:** the free Tableau Public Desktop (2026.3) or any Tableau Desktop opens the `.twbx` directly. It was checked by opening a copy in an empty folder after its sources were deleted: all four sheets and the dashboard load, so the file is self-contained.
- **How it was made:** [`tableau/build/make_extracts.py`](tableau/build/make_extracts.py) turns the four CSVs into `.hyper` extracts (Tableau's Hyper API) and [`tableau/build/build_workbook.js`](tableau/build/build_workbook.js) writes the workbook XML. Tableau Public Desktop opened it, rendered everything, and wrote the packaged workbook with File > Export Packaged Workbook. Tableau Public only opens workbooks whose data is an extract, which is why the extracts exist.
- **Local file only.** It was never saved to or published on the Tableau Public website.
- **Rough edges that are left:** the revenue chart is short because the 27-state chart takes most of the height, and the longest labels are cut by Tableau ("computers_access..", "On time (0-6 days e.."). Raw order data is not in the workbook, only the 62 result rows.

## Deliverables

| File | What it is |
|---|---|
| [`sql/01_schema.sql`](sql/01_schema.sql) | 9 tables with primary keys, foreign keys and checks |
| [`sql/02_load_clean.sql`](sql/02_load_clean.sql) | `\copy` load of the CSVs and the 11 cleaning steps of the guide, indexes, product dimension, latest review per order, one row per zip |
| [`sql/03_tests.sql`](sql/03_tests.sql) | 65 live checks of every number in the guide, with a note on every difference |
| [`sql/04_analysis.sql`](sql/04_analysis.sql) | 25 queries (sales, customers, payments, delivery, sellers, integrity), each written to a CSV |
| [`sql/05_views_functions.sql`](sql/05_views_functions.sql) | `VIEW order_summary` (one row per order) and `FUNCTION seller_scorecard(seller_id)` |
| [`results/`](results) | the CSV of every query, plus [`guide_checks.csv`](results/guide_checks.csv) |
| [`checks/pandas_check.py`](checks/pandas_check.py) | independent pandas / scipy recalculation, output in [`checks/results/`](checks/results) |
| [`charts/make_charts.py`](charts/make_charts.py) | draws the pictures in [`images/`](images) from the result CSVs |
| [`run_all.sh`](run_all.sh) | runs everything in the right order |
| [`tableau/Olist_Business_Dashboard.twbx`](tableau/Olist_Business_Dashboard.twbx), [`tableau/build/`](tableau/build), [`tableau/data/`](tableau/data) | the Tableau dashboard, the scripts that build it and its four small source CSVs |
| [`PROJECT_GUIDE.md`](PROJECT_GUIDE.md), [`DATA_PROFILE.md`](DATA_PROFILE.md), [`LICENSE`](LICENSE), [`data/`](data) | the project brief, the column profile, the licence and the 9 raw files |

The scorecard function in use:

```sql
SELECT * FROM seller_scorecard('4869f7a5dfa277a7dca6462dcf3b52b2');
-- seller_id | orders | revenue   | avg_review | late_pct
-- 4869f7...  | 1132   | 229472.63 | 4.13       | 10.50
```

## Pipeline

```mermaid
flowchart LR
    A[data/*.csv + geolocation.csv.gz] --> B[01_schema.sql<br/>9 tables, keys]
    B --> C[02_load_clean.sql<br/>load + 11 cleaning steps]
    C --> D[05_views_functions.sql<br/>order_summary, seller_scorecard]
    D --> E[03_tests.sql<br/>65 guide checks]
    D --> F[04_analysis.sql<br/>25 queries]
    E --> G[results/*.csv]
    F --> G
    A --> H[checks/pandas_check.py<br/>independent recalculation]
    G --> H
    G --> I[charts/make_charts.py] --> J[images/]
    H --> K[checks/results/]
```

## Checks

**Guide values against live queries (`sql/03_tests.sql`, 65 checks):** 57 match, 6 differ, 2 are test statistics the guide quotes without a number. Every difference is explained in the `note` column of [`results/guide_checks.csv`](results/guide_checks.csv). Where the guide is wrong:

| Guide says | Live result |
|---|---|
| `order_reviews` has 99,225 rows | 99,224 (the guide's own data profile says 99,224) |
| AOV R$138 | 136.68 with the guide's own formula (revenue / all orders); R$138 is revenue / the 98,666 orders that have items (137.75) |
| `COALESCE(english, 'unknown')` marks the 610 products without a category | marks 623: 13 products have a Portuguese category with no translation row (`pc_gamer`, `portateis_cozinha`). Here they keep their Portuguese name, so "unknown" is exactly the 610 |
| "the northern states take 26-29 days" | true for AM, AP and RR only; AC, PA, RO and TO are faster |
| "late orders produce most of the 1-star reviews" | 36.7% of 1-star orders were late. Over-represented (late is 6.8% of orders) but not the majority |
| "Black Friday is about 1.5x a normal month" | 2.30x the average Jan-Oct 2017 month, 1.63x the Aug-Oct 2017 average: it depends on the baseline |
| payment differences come from "installment interest, vouchers" | interest explains 229 of 249; vouchers explain none |
| delivery 12.1 days, SP 8.3 | only reproduces with whole completed days; with fractional days the average is 12.56 |

**Independent pandas calculation (`checks/pandas_check.py`):** 92 of 92 comparisons equal. It reads only the raw files in `data/` and recomputes all 65 guide values and the numbers of every result file (rounded to the precision SQL wrote). RFM segment sizes are compared with a tolerance because `NTILE` splits tied customers arbitrarily; totals are exact. Statistical tests ([`checks/results/stat_tests.txt`](checks/results/stat_tests.txt)): Welch t = -100.79, Spearman rho = -0.0265 (p = 1.2e-16, significant but negligible, as the guide says), ANOVA F = 781.8 across 27 states (p = 0).

## How to open

```bash
git clone https://github.com/KyRo7777/Ecommerce-Business-SQL.git && cd Ecommerce-Business-SQL
sudo apt-get install -y postgresql && sudo service postgresql start     # PostgreSQL 16
createdb olist                                                           # the OS user needs a database role
pip install pandas scipy matplotlib
bash run_all.sh                                                          # about 1.5 minutes
```

`run_all.sh` was run end to end in one go in a Codespace after the last change (85 seconds on 2 cores): all five SQL files, 57 of 65 guide checks match (6 differ, 2 statistics), the pandas check reports 92 of 92 equal, and the charts were redrawn. The result CSVs came out identical to the committed ones.\n\nTo run a single file: `psql -d olist -f sql/05_views_functions.sql`, always from the repo root (the load script uses relative paths). Run order: 01, 02, 05, 03, 04.

## Data

Olist Brazilian E-Commerce Public Dataset, published on Kaggle by Olist (CC BY-NC-SA 4.0). The nine files in `data/` are identical to the project guide's copy (SHA-256 checked), except that `olist_geolocation_dataset.csv.gz` was compressed again: the bytes of the archive differ, the unpacked file has the same SHA-256 (`b514f6fc...`).

## Notes on method

- `delivery_days` is whole completed days; `is_late` compares the delivery date with the estimated date (the estimate has no time of day).
- One review per order: the latest answer wins (`DISTINCT ON`), ties broken by `review_id`.
- Frequency in the RFM view is banded (1 order = 1, 2 = 3, 3+ = 5) instead of `NTILE(5)`, because 97% of customers have exactly one order and `NTILE` would split identical customers at random.
- Revenue means item prices (freight separate). Canceled and unavailable orders carry no items, so they add no revenue.
