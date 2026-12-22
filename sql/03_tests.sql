-- 03_tests.sql: every number the guide states, recomputed live and compared.
--   status MATCH     = live value is within the tolerance of the guide value
--   status DIFFERENT = the guide value is wrong or uses another definition (see the note)
--   status INFO      = statistic the guide quotes without a number
-- Needs 01, 02 and 05 first. Run from the repo root:  psql -d olist -f sql/03_tests.sql
\set ON_ERROR_STOP on

DROP TABLE IF EXISTS guide_check_results;
CREATE TABLE guide_check_results (
    id          text PRIMARY KEY,
    section     text,
    claim       text,
    guide_value numeric,
    live_value  numeric,
    tolerance   numeric,
    status      text,
    note        text DEFAULT ''
);

INSERT INTO guide_check_results (id, section, claim, guide_value, live_value, tolerance, status)
WITH
st   AS (SELECT customer_state AS state, SUM(revenue) AS rev FROM order_summary GROUP BY 1),
mon  AS (SELECT date_trunc('month', purchase_ts)::date AS m, COUNT(*) AS orders, SUM(revenue) AS rev FROM order_summary GROUP BY 1),
cat  AS (SELECT d.category_en, SUM(i.price) AS rev FROM order_items i JOIN product_dim d USING (product_id) GROUP BY 1),
top3 AS (SELECT category_en, rev FROM cat ORDER BY rev DESC LIMIT 3),
dst  AS (SELECT customer_state AS s, COUNT(*) AS n, AVG(delivery_days) AS m, VAR_SAMP(delivery_days) AS v FROM order_summary WHERE is_delivered GROUP BY 1),
anova AS (SELECT (SUM(n * (m - gm) ^ 2) / (k - 1)) / (SUM((n - 1) * v) / (tn - k)) AS f
          FROM dst, (SELECT SUM(n) AS tn, SUM(n * m) / SUM(n) AS gm, COUNT(*) AS k FROM dst) t GROUP BY k, tn, gm),
pay  AS (SELECT payment_type, COUNT(*) AS n FROM order_payments GROUP BY 1),
sel  AS (SELECT seller_id, SUM(price) AS rev, ROW_NUMBER() OVER (ORDER BY SUM(price) DESC) AS rn, COUNT(*) OVER () AS n FROM order_items GROUP BY seller_id),
rv   AS (SELECT * FROM order_summary WHERE is_delivered AND review_score IS NOT NULL),
rvs  AS (SELECT AVG(review_score) FILTER (WHERE is_late) AS m_late, AVG(review_score) FILTER (WHERE NOT is_late) AS m_ok,
                VAR_SAMP(review_score) FILTER (WHERE is_late) AS v_late, VAR_SAMP(review_score) FILTER (WHERE NOT is_late) AS v_ok,
                COUNT(*) FILTER (WHERE is_late) AS n_late, COUNT(*) FILTER (WHERE NOT is_late) AS n_ok FROM rv),
sp0  AS (SELECT freight / order_total AS fs, review_score AS rs FROM order_summary WHERE n_items > 0 AND order_total > 0 AND review_score IS NOT NULL),
sp   AS (SELECT CORR(rf, rr) AS rho FROM (SELECT RANK() OVER (ORDER BY fs) + (COUNT(*) OVER (PARTITION BY fs) - 1) / 2.0 AS rf,
                                                  RANK() OVER (ORDER BY rs) + (COUNT(*) OVER (PARTITION BY rs) - 1) / 2.0 AS rr FROM sp0) x),
cu   AS (SELECT customer_unique_id, COUNT(*) AS n FROM order_summary GROUP BY 1),
bf   AS (SELECT (SELECT rev FROM mon WHERE m = '2017-11-01') / (SELECT AVG(rev) FROM mon WHERE m BETWEEN '2017-01-01' AND '2017-10-01') AS ratio)
SELECT c.id, c.section, c.claim, c.guide, c.live, c.tol,
       CASE WHEN c.guide IS NULL THEN 'INFO' WHEN ABS(c.live - c.guide) <= c.tol THEN 'MATCH' ELSE 'DIFFERENT' END
FROM (VALUES
 ('A1','Integrity','Orders with no items', 775, 0, (SELECT COUNT(*) FROM orders o WHERE NOT EXISTS (SELECT 1 FROM order_items i WHERE i.order_id = o.order_id))::numeric),
 ('A2','Integrity','Items whose order_id is not in orders', 0, 0, (SELECT COUNT(*) FROM order_items i LEFT JOIN orders o USING (order_id) WHERE o.order_id IS NULL)::numeric),
 ('A3','Integrity','Orders where SUM(payment_value) differs from SUM(price+freight) by more than R$1', 249, 0, (SELECT COUNT(*) FROM order_summary WHERE n_items > 0 AND paid IS NOT NULL AND ABS(paid - order_total) > 1)::numeric),
 ('A3b','Integrity','... out of orders that have items and payments', 98665, 0, (SELECT COUNT(*) FROM order_summary WHERE n_items > 0 AND paid IS NOT NULL)::numeric),
 ('A4','Integrity','Distinct customer_unique_id', 96096, 0, (SELECT COUNT(DISTINCT customer_unique_id) FROM customers)::numeric),
 ('A5','Integrity','order_summary row count = orders', 99441, 0, (SELECT COUNT(*) FROM order_summary)::numeric),
 ('A6','Integrity','Revenue from the view (R$ M)', 13.59, 0.005, (SELECT ROUND(SUM(revenue) / 1e6, 3) FROM order_summary)),
 ('A6b','Integrity','Revenue view minus revenue from raw items (R$)', 0, 0.005, (SELECT SUM(revenue) FROM order_summary) - (SELECT SUM(price) FROM order_items)),
 ('T1','Table rows','orders', 99441, 0, (SELECT COUNT(*) FROM orders)::numeric),
 ('T2','Table rows','order_items', 112650, 0, (SELECT COUNT(*) FROM order_items)::numeric),
 ('T3','Table rows','order_payments', 103886, 0, (SELECT COUNT(*) FROM order_payments)::numeric),
 ('T4','Table rows','order_reviews', 99225, 0, (SELECT COUNT(*) FROM order_reviews)::numeric),
 ('T5','Table rows','customers', 99441, 0, (SELECT COUNT(*) FROM customers)::numeric),
 ('T6','Table rows','products', 32951, 0, (SELECT COUNT(*) FROM products)::numeric),
 ('T7','Table rows','sellers', 3095, 0, (SELECT COUNT(*) FROM sellers)::numeric),
 ('T8','Table rows','geolocation', 1000163, 0, (SELECT COUNT(*) FROM geolocation)::numeric),
 ('D1','Cleaning','Products without a category', 610, 0, (SELECT COUNT(*) FROM products WHERE product_category_name IS NULL)::numeric),
 ('D1b','Cleaning','Products that COALESCE(english, ''unknown'') labels unknown', 610, 0, (SELECT COUNT(*) FROM products p LEFT JOIN category_translation t USING (product_category_name) WHERE t.product_category_name_english IS NULL)::numeric),
 ('D2','Cleaning','Geolocation exact duplicate rows', 261831, 0, ((SELECT COUNT(*) FROM geolocation) - (SELECT COUNT(*) FROM (SELECT DISTINCT * FROM geolocation) x))::numeric),
 ('D3','Cleaning','Orders with NULL delivery date (%)', 3, 0.5, (SELECT ROUND(100.0 * COUNT(*) FILTER (WHERE order_delivered_customer_date IS NULL) / COUNT(*), 2) FROM orders)),
 ('D4','Cleaning','Reviews without a title (%)', 88, 0.5, (SELECT ROUND(100.0 * COUNT(*) FILTER (WHERE review_comment_title IS NULL) / COUNT(*), 2) FROM order_reviews)),
 ('S1','Statistics','Average review, late orders', 2.27, 0.005, (SELECT ROUND(m_late, 3) FROM rvs)),
 ('S2','Statistics','Average review, on-time orders', 4.29, 0.005, (SELECT ROUND(m_ok, 3) FROM rvs)),
 ('S3','Statistics','Spearman rho: freight share vs review score', -0.03, 0.005, (SELECT ROUND(rho::numeric, 4) FROM sp)),
 ('S4','Statistics','Average delivery days, SP', 8, 0.5, (SELECT ROUND(m::numeric, 2) FROM dst WHERE s = 'SP')),
 ('S5','Statistics','Average delivery days, RR', 29, 0.5, (SELECT ROUND(m::numeric, 2) FROM dst WHERE s = 'RR')),
 ('S6','Statistics','Welch t-statistic, review late vs on-time (p-value in checks/)', NULL, NULL, (SELECT ROUND(((m_late - m_ok) / SQRT(v_late / n_late + v_ok / n_ok))::numeric, 2) FROM rvs)),
 ('S7','Statistics','ANOVA F, delivery days across states (p-value in checks/)', NULL, NULL, (SELECT ROUND(f::numeric, 1) FROM anova)),
 ('O1','Observations','Revenue (R$ M)', 13.59, 0.005, (SELECT ROUND(SUM(price) / 1e6, 3) FROM order_items)),
 ('O2','Observations','Freight (R$ M)', 2.25, 0.005, (SELECT ROUND(SUM(freight_value) / 1e6, 3) FROM order_items)),
 ('O3','Observations','Orders', 99441, 0, (SELECT COUNT(*) FROM orders)::numeric),
 ('O4','Observations','AOV = revenue / ALL orders (R$)', 138, 0.5, (SELECT ROUND(SUM(revenue) / COUNT(*), 2) FROM order_summary)),
 ('O4b','Observations','AOV = revenue / orders that have items (R$)', 138, 0.5, (SELECT ROUND(SUM(revenue) / COUNT(*) FILTER (WHERE n_items > 0), 2) FROM order_summary)),
 ('O5','Observations','Median order value (R$)', 87, 0.5, (SELECT ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY revenue))::numeric, 2) FROM order_summary WHERE n_items > 0)),
 ('O6','Observations','Orders in Jan 2017', 800, 0, (SELECT orders FROM mon WHERE m = '2017-01-01')::numeric),
 ('O7','Observations','Average monthly orders Jan-Aug 2018 ("about 7,000")', 7000, 300, (SELECT ROUND(AVG(orders), 0) FROM mon WHERE m BETWEEN '2018-01-01' AND '2018-08-01')),
 ('O8','Observations','Jan-Aug revenue 2018 / 2017 (x)', 2.4, 0.05, (SELECT ROUND(SUM(rev) FILTER (WHERE m >= '2018-01-01') / SUM(rev) FILTER (WHERE m < '2018-01-01'), 3) FROM mon WHERE EXTRACT(month FROM m) <= 8 AND m >= '2017-01-01')),
 ('O9','Observations','Peak month by orders (yyyymm)', 201711, 0, (SELECT TO_CHAR(m, 'YYYYMM')::numeric FROM mon ORDER BY orders DESC LIMIT 1)),
 ('O9b','Observations','Orders in the peak month', 7544, 0, (SELECT MAX(orders) FROM mon)::numeric),
 ('O10a','Observations','Top-3 categories: smallest revenue (R$ M)', 1.0, 0.05, (SELECT ROUND(MIN(rev) / 1e6, 3) FROM top3)),
 ('O10b','Observations','Top-3 categories: largest revenue (R$ M)', 1.3, 0.05, (SELECT ROUND(MAX(rev) / 1e6, 3) FROM top3)),
 ('O10c','Observations','Top-3 are health_beauty, watches_gifts, bed_bath_table (count of 3)', 3, 0, (SELECT COUNT(*) FROM top3 WHERE category_en IN ('health_beauty', 'watches_gifts', 'bed_bath_table'))::numeric),
 ('O11','Observations','SP share of revenue (%)', 38, 0.5, (SELECT ROUND(100 * rev / (SELECT SUM(rev) FROM st), 2) FROM st WHERE state = 'SP')),
 ('O12','Observations','SP + RJ + MG share of revenue (%)', 63, 0.5, (SELECT ROUND(100 * SUM(rev) / (SELECT SUM(rev) FROM st), 2) FROM st WHERE state IN ('SP', 'RJ', 'MG'))),
 ('O13','Observations','Customers with a second order (% of unique customers)', 3.1, 0.05, (SELECT ROUND(100.0 * COUNT(*) FILTER (WHERE n > 1) / COUNT(*), 2) FROM cu)),
 ('O14a','Observations','Credit card share of payment records (%)', 74, 0.5, (SELECT ROUND(100.0 * n / (SELECT SUM(n) FROM pay), 2) FROM pay WHERE payment_type = 'credit_card')),
 ('O14b','Observations','Average installments, credit card', 3.5, 0.05, (SELECT ROUND(AVG(payment_installments), 3) FROM order_payments WHERE payment_type = 'credit_card')),
 ('O14c','Observations','Boleto share (%)', 19, 0.5, (SELECT ROUND(100.0 * n / (SELECT SUM(n) FROM pay), 2) FROM pay WHERE payment_type = 'boleto')),
 ('O14d','Observations','Voucher share (%)', 5.6, 0.05, (SELECT ROUND(100.0 * n / (SELECT SUM(n) FROM pay), 2) FROM pay WHERE payment_type = 'voucher')),
 ('O14e','Observations','Debit card share (%)', 1.5, 0.05, (SELECT ROUND(100.0 * n / (SELECT SUM(n) FROM pay), 2) FROM pay WHERE payment_type = 'debit_card')),
 ('O15a','Observations','Average delivery days', 12.1, 0.05, (SELECT ROUND(AVG(delivery_days), 3) FROM order_summary WHERE is_delivered)),
 ('O15b','Observations','Late deliveries (%)', 6.8, 0.05, (SELECT ROUND(100.0 * AVG(is_late::int), 3) FROM order_summary WHERE is_delivered)),
 ('O16a','Observations','SP average delivery days', 8.3, 0.05, (SELECT ROUND(m::numeric, 2) FROM dst WHERE s = 'SP')),
 ('O16b','Observations','Northern states with average 26-29 days: AM, AP, RR (count of 3)', 3, 0, (SELECT COUNT(*) FROM dst WHERE s IN ('AM', 'AP', 'RR') AND m BETWEEN 25.95 AND 29.05)::numeric),
 ('O16c','Observations','All 7 northern states (AC AM AP PA RO RR TO) between 26 and 29 days (count of 7)', 7, 0, (SELECT COUNT(*) FROM dst WHERE s IN ('AC', 'AM', 'AP', 'PA', 'RO', 'RR', 'TO') AND m BETWEEN 25.95 AND 29.05)::numeric),
 ('O17a','Observations','Average review score, all review rows', 4.09, 0.005, (SELECT ROUND(AVG(review_score), 3) FROM order_reviews)),
 ('O17b','Observations','Average review score, latest review per order', 4.09, 0.005, (SELECT ROUND(AVG(review_score), 3) FROM order_reviews_latest)),
 ('O17c','Observations','5-star reviews (% of review rows)', 58, 0.5, (SELECT ROUND(100.0 * AVG((review_score = 5)::int), 2) FROM order_reviews)),
 ('O17d','Observations','1-star reviews (% of review rows)', 11.5, 0.05, (SELECT ROUND(100.0 * AVG((review_score = 1)::int), 2) FROM order_reviews)),
 ('O18','Observations','Late orders that get 1-2 stars (%)', 62, 0.5, (SELECT ROUND(100.0 * AVG((review_score <= 2)::int) FILTER (WHERE is_late), 2) FROM rv)),
 ('O19','Observations','Revenue share of the top 10% of sellers (%)', 67.5, 0.05, (SELECT ROUND(100 * SUM(rev) FILTER (WHERE rn <= FLOOR(n * 0.1)) / SUM(rev), 2) FROM sel)),
 ('O20','Observations','Canceled + unavailable orders (% of orders)', 1.2, 0.05, (SELECT ROUND(100.0 * COUNT(*) FILTER (WHERE order_status IN ('canceled', 'unavailable')) / COUNT(*), 3) FROM orders)),
 ('R1','Recommendations','One-time buyers (% of unique customers)', 97, 0.5, (SELECT ROUND(100.0 * COUNT(*) FILTER (WHERE n = 1) / COUNT(*), 2) FROM cu)),
 ('R2','Recommendations','Late orders produce MOST of the 1-star reviews: share of 1-star orders that were late (%)', 50, 0, (SELECT ROUND(100.0 * COUNT(*) FILTER (WHERE is_late) / COUNT(*), 2) FROM rv WHERE review_score = 1)),
 ('R3','Recommendations','Black Friday month (Nov 2017) revenue vs an average month Jan-Oct 2017 (x)', 1.5, 0.1, (SELECT ROUND(ratio, 3) FROM bf))
) AS c(id, section, claim, guide, tol, live);

SELECT section, COUNT(*) AS checks,
       COUNT(*) FILTER (WHERE status = 'MATCH') AS match,
       COUNT(*) FILTER (WHERE status = 'DIFFERENT') AS different,
       COUNT(*) FILTER (WHERE status = 'INFO') AS info
FROM guide_check_results GROUP BY section ORDER BY MIN(id);
SELECT id, claim, guide_value, live_value, status FROM guide_check_results WHERE status <> 'MATCH' ORDER BY id;

-- Explanations for every DIFFERENT / INFO row (written after looking at the live numbers).
UPDATE guide_check_results SET note = CASE id
 WHEN 'D1b' THEN '623, not 610: the guide''s COALESCE also relabels 13 products whose Portuguese category (pc_gamer, portateis_cozinha) has no row in the translation file. 02_load_clean.sql keeps their Portuguese name, so unknown = the 610 products with no category.'
 WHEN 'O4'  THEN '136.68 is revenue / ALL 99,441 orders (the guide''s own formula). R$138 is revenue / the 98,666 orders that have items (O4b = 137.75).'
 WHEN 'O16c' THEN 'Only AM, AP and RR are at 26-29 days. AC, PA, RO and TO deliver faster, so "the northern states 26-29 days" is true for 3 of the 7.'
 WHEN 'R2'  THEN 'Wrong: late orders are 6.8% of orders but only about 37% of the 1-star orders. Late delivery is over-represented in 1-star reviews, it is not the majority cause.'
 WHEN 'R3'  THEN 'Depends on the baseline. Nov 2017 revenue is 2.3x the average month Jan-Oct 2017 because the business grew all year; against the three months before (Aug-Oct 2017) it is 1.63x, closest to the guide''s 1.5x. Black Friday day itself is 6.0x an average November day. See results/q04_black_friday.csv.'
 WHEN 'T4'  THEN 'The file has 99,224 review rows, one fewer than the guide''s table says (the guide''s own DATA_PROFILE.md says 99,224).'
 WHEN 'S6'  THEN 'Test statistic only; the p-value is computed in checks/stat_tests.py (SQL has no t distribution).'
 WHEN 'S7'  THEN 'Test statistic only; the p-value is computed in checks/stat_tests.py.'
 ELSE note END
WHERE id IN ('D1b','O4','O16c','R2','R3','T4','S6','S7');
UPDATE guide_check_results SET note = 'Delivery days are whole completed days (fraction dropped): the guide''s 12.1 and 8.3 only reproduce that way. With fractional days the average is 12.56.' WHERE id IN ('O15a','O16a');
UPDATE guide_check_results SET note = 'Reproduces when each review row is counted (99,224 rows), not one review per order.' WHERE id IN ('O17a','O17c','O17d') AND status = 'MATCH';

\echo
\echo === Guide checks: summary ===
SELECT COUNT(*) AS checks, COUNT(*) FILTER (WHERE status = 'MATCH') AS match,
       COUNT(*) FILTER (WHERE status = 'DIFFERENT') AS different, COUNT(*) FILTER (WHERE status = 'INFO') AS info
FROM guide_check_results;
SELECT id, section, claim, guide_value, live_value, tolerance, status, note FROM guide_check_results ORDER BY section, id
\g (format=csv) results/guide_checks.csv
