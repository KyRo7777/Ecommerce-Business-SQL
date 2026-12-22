-- 04_analysis.sql: the business questions of the guide (section 4), one result file per query in results/.
-- Needs 01, 02 and 05 first. Run from the repo root:  psql -d olist -f sql/04_analysis.sql
-- "\g (format=csv) file" sends the result of the query above it to a CSV file.
\set ON_ERROR_STOP on

-- ===================== SALES =====================
-- Q01 Monthly revenue, orders, AOV and month-over-month growth (LAG). Revenue = item prices, AOV = revenue / orders that have items.
WITH m AS (
    SELECT date_trunc('month', purchase_ts)::date AS month, COUNT(*) AS orders, COUNT(*) FILTER (WHERE n_items > 0) AS orders_with_items, SUM(revenue) AS revenue
    FROM order_summary GROUP BY 1
)
SELECT month, orders, ROUND(revenue, 2) AS revenue, ROUND(revenue / NULLIF(orders_with_items, 0), 2) AS aov,
       ROUND(100.0 * (revenue / NULLIF(LAG(revenue) OVER (ORDER BY month), 0) - 1), 1) AS revenue_mom_pct,
       ROUND(100.0 * (orders::numeric / NULLIF(LAG(orders) OVER (ORDER BY month), 0) - 1), 1) AS orders_mom_pct
FROM m ORDER BY month
\g (format=csv) results/q01_monthly_sales.csv

-- Q02 Top categories by revenue and by units (a category shows up if it is top 10 in either list).
WITH c AS (
    SELECT d.category_en AS category, ROUND(SUM(i.price), 2) AS revenue, COUNT(*) AS units, COUNT(DISTINCT i.order_id) AS orders
    FROM order_items i JOIN product_dim d USING (product_id)
    GROUP BY 1
), r AS (
    SELECT *, RANK() OVER (ORDER BY revenue DESC) AS revenue_rank, RANK() OVER (ORDER BY units DESC) AS units_rank FROM c
)
SELECT * FROM r WHERE revenue_rank <= 10 OR units_rank <= 10 ORDER BY revenue_rank
\g (format=csv) results/q02_top_categories.csv

-- Q03a Revenue by customer state.
SELECT customer_state AS state, COUNT(*) AS orders, ROUND(SUM(revenue), 2) AS revenue,
       ROUND(100 * SUM(revenue) / SUM(SUM(revenue)) OVER (), 2) AS revenue_share_pct,
       ROUND(100 * SUM(SUM(revenue)) OVER (ORDER BY SUM(revenue) DESC) / SUM(SUM(revenue)) OVER (), 2) AS cumulative_share_pct
FROM order_summary GROUP BY 1 ORDER BY revenue DESC
\g (format=csv) results/q03a_revenue_by_state.csv

-- Q03b Seller state -> customer state flow (items and revenue).
SELECT s.seller_state, c.customer_state, COUNT(*) AS items, ROUND(SUM(i.price), 2) AS revenue,
       ROUND(100 * SUM(i.price) / SUM(SUM(i.price)) OVER (), 3) AS share_pct
FROM order_items i
JOIN sellers s USING (seller_id)
JOIN orders o USING (order_id)
JOIN customers c USING (customer_id)
GROUP BY 1, 2 ORDER BY revenue DESC
\g (format=csv) results/q03b_state_flow.csv

-- Q04 Black Friday (Fri 2017-11-24) against normal periods. Each row has its own baseline; the guide's "about 1.5x" depends on which one.
WITH d AS (SELECT purchase_ts::date AS day, SUM(revenue) AS rev FROM order_summary GROUP BY 1),
     m AS (SELECT date_trunc('month', day)::date AS month, SUM(rev) AS rev FROM d GROUP BY 1),
     x AS (
       SELECT 1 AS k, 'Nov 2017 vs average month Jan-Oct 2017' AS comparison,
              (SELECT rev FROM m WHERE month = '2017-11-01') AS value, (SELECT AVG(rev) FROM m WHERE month BETWEEN '2017-01-01' AND '2017-10-01') AS baseline
       UNION ALL SELECT 2, 'Nov 2017 vs average month Aug-Oct 2017',
              (SELECT rev FROM m WHERE month = '2017-11-01'), (SELECT AVG(rev) FROM m WHERE month BETWEEN '2017-08-01' AND '2017-10-01')
       UNION ALL SELECT 3, 'Nov 2017 vs Dec 2017 (the month after)',
              (SELECT rev FROM m WHERE month = '2017-11-01'), (SELECT rev FROM m WHERE month = '2017-12-01')
       UNION ALL SELECT 4, 'Black Friday day (2017-11-24) vs average day 1-23 Nov 2017',
              (SELECT rev FROM d WHERE day = '2017-11-24'), (SELECT AVG(rev) FROM d WHERE day BETWEEN '2017-11-01' AND '2017-11-23')
       UNION ALL SELECT 5, 'Black Friday week (20-26 Nov) vs average of the 4 weeks before',
              (SELECT SUM(rev) FROM d WHERE day BETWEEN '2017-11-20' AND '2017-11-26'), (SELECT SUM(rev) / 4 FROM d WHERE day BETWEEN '2017-10-23' AND '2017-11-19')
     )
SELECT comparison, ROUND(value, 2) AS revenue, ROUND(baseline, 2) AS baseline_revenue, ROUND(value / baseline, 2) AS ratio FROM x ORDER BY k
\g (format=csv) results/q04_black_friday.csv

-- ===================== CUSTOMERS =====================
-- Q05 New vs returning customers per month (first order = MIN(purchase_ts) OVER (PARTITION BY customer_unique_id)).
WITH o AS (
    SELECT customer_unique_id, date_trunc('month', purchase_ts)::date AS month,
           date_trunc('month', MIN(purchase_ts) OVER (PARTITION BY customer_unique_id))::date AS first_month
    FROM order_summary
)
SELECT month,
       COUNT(DISTINCT customer_unique_id) FILTER (WHERE first_month = month) AS new_customers,
       COUNT(DISTINCT customer_unique_id) FILTER (WHERE first_month < month) AS returning_customers,
       ROUND(100.0 * COUNT(DISTINCT customer_unique_id) FILTER (WHERE first_month < month) / COUNT(DISTINCT customer_unique_id), 2) AS returning_pct
FROM o GROUP BY 1 ORDER BY 1
\g (format=csv) results/q05_new_vs_returning.csv

-- Q06 Repeat-purchase rate: customers by number of orders.
WITH c AS (SELECT customer_unique_id, COUNT(*) AS orders FROM order_summary GROUP BY 1)
SELECT CASE WHEN orders >= 5 THEN '5+' ELSE orders::text END AS orders_per_customer,
       COUNT(*) AS customers, ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct_of_customers
FROM c GROUP BY 1 ORDER BY 1
\g (format=csv) results/q06_repeat_purchase.csv

-- Q07 Cohort retention: first-order month x months since (long format).
WITH f AS (SELECT customer_unique_id, MIN(date_trunc('month', purchase_ts))::date AS cohort FROM order_summary GROUP BY 1),
     a AS (SELECT DISTINCT s.customer_unique_id, f.cohort, date_trunc('month', s.purchase_ts)::date AS month
           FROM order_summary s JOIN f USING (customer_unique_id)),
     sz AS (SELECT cohort, COUNT(*) AS cohort_size FROM f GROUP BY 1)
SELECT a.cohort,
       (EXTRACT(YEAR FROM age(a.month, a.cohort)) * 12 + EXTRACT(MONTH FROM age(a.month, a.cohort)))::int AS months_since,
       COUNT(*) AS active_customers, sz.cohort_size,
       ROUND(100.0 * COUNT(*) / sz.cohort_size, 2) AS retention_pct
FROM a JOIN sz USING (cohort)
GROUP BY a.cohort, 2, sz.cohort_size ORDER BY 1, 2
\g (format=csv) results/q07_cohort_retention.csv

-- Q08 RFM with NTILE(5). Snapshot = day after the last order. Only orders with items that were not canceled/unavailable.
-- Recency and monetary use NTILE(5). Frequency cannot: 97% of customers have exactly 1 order, so NTILE would split identical
-- customers into different scores at random. Frequency is banded instead: 1 order = 1, 2 orders = 3, 3+ orders = 5.
WITH base AS (
    SELECT customer_unique_id, MAX(purchase_ts)::date AS last_order, COUNT(*) AS frequency, SUM(revenue) AS monetary
    FROM order_summary WHERE n_items > 0 AND order_status NOT IN ('canceled', 'unavailable')
    GROUP BY 1
), snap AS (SELECT MAX(order_purchase_timestamp)::date + 1 AS d FROM orders),
scored AS (
    SELECT b.*, snap.d - b.last_order AS recency_days,
           NTILE(5) OVER (ORDER BY snap.d - b.last_order DESC) AS r_score,
           NTILE(5) OVER (ORDER BY b.monetary)                 AS m_score,
           CASE WHEN b.frequency = 1 THEN 1 WHEN b.frequency = 2 THEN 3 ELSE 5 END AS f_score
    FROM base b CROSS JOIN snap
), seg AS (
    SELECT *, CASE WHEN f_score >= 3 AND r_score >= 4 THEN '1 Loyal and recent'
                   WHEN f_score >= 3                  THEN '2 Loyal but lapsing'
                   WHEN r_score >= 4 AND m_score >= 4 THEN '3 Big recent one-timers'
                   WHEN r_score >= 4                  THEN '4 Recent one-timers'
                   WHEN r_score <= 2 AND m_score >= 4 THEN '5 Big lapsed one-timers'
                   WHEN r_score <= 2                  THEN '6 Lapsed one-timers'
                   ELSE '7 Middle' END AS segment
    FROM scored
)
SELECT segment, COUNT(*) AS customers, ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS customer_pct,
       ROUND(SUM(monetary), 2) AS revenue, ROUND(100 * SUM(monetary) / SUM(SUM(monetary)) OVER (), 2) AS revenue_pct,
       ROUND(AVG(recency_days), 0) AS avg_recency_days, ROUND(AVG(frequency), 2) AS avg_orders, ROUND(AVG(monetary), 2) AS avg_spend
FROM seg GROUP BY 1 ORDER BY 1
\g (format=csv) results/q08_rfm_segments.csv

-- ===================== PAYMENTS =====================
-- Q09a Share by payment type (payment records, orders that used the type, value).
SELECT payment_type, COUNT(*) AS payment_records, ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS record_pct,
       COUNT(DISTINCT order_id) AS orders, ROUND(SUM(payment_value), 2) AS value,
       ROUND(100 * SUM(payment_value) / SUM(SUM(payment_value)) OVER (), 2) AS value_pct,
       ROUND(AVG(payment_installments), 2) AS avg_installments
FROM order_payments GROUP BY 1 ORDER BY payment_records DESC
\g (format=csv) results/q09a_payment_types.csv

-- Q09b Average installments (credit card) by order value band.
WITH o AS (SELECT order_id, CASE WHEN revenue < 50 THEN '1 under R$50' WHEN revenue < 100 THEN '2 R$50-100' WHEN revenue < 200 THEN '3 R$100-200'
                                  WHEN revenue < 500 THEN '4 R$200-500' ELSE '5 R$500+' END AS price_band
           FROM order_summary WHERE n_items > 0)
SELECT o.price_band, COUNT(DISTINCT o.order_id) AS orders,
       COUNT(*) FILTER (WHERE p.payment_type = 'credit_card') AS credit_card_payments,
       ROUND(AVG(p.payment_installments) FILTER (WHERE p.payment_type = 'credit_card'), 2) AS avg_installments,
       ROUND(100.0 * COUNT(*) FILTER (WHERE p.payment_type = 'credit_card' AND p.payment_installments > 1)
             / NULLIF(COUNT(*) FILTER (WHERE p.payment_type = 'credit_card'), 0), 1) AS pct_in_installments
FROM o JOIN order_payments p USING (order_id) GROUP BY 1 ORDER BY 1
\g (format=csv) results/q09b_installments_by_band.csv

-- Q09c Orders paid with 2+ payment methods (distinct payment types), and the most common combinations.
SELECT combo, COUNT(*) AS orders, ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct_of_orders
FROM (SELECT order_id, STRING_AGG(DISTINCT payment_type, ' + ' ORDER BY payment_type) AS combo FROM order_payments GROUP BY 1) x
GROUP BY 1 ORDER BY orders DESC
\g (format=csv) results/q09c_payment_combos.csv

-- ===================== DELIVERY AND SATISFACTION =====================
-- Q10 Delivery days by customer state: average and median (PERCENTILE_CONT), late %.
SELECT customer_state AS state, COUNT(*) AS delivered_orders, ROUND(AVG(delivery_days), 2) AS avg_days,
       PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY delivery_days) AS median_days,
       ROUND(100.0 * AVG(is_late::int), 2) AS late_pct
FROM order_summary WHERE is_delivered GROUP BY 1 ORDER BY avg_days
\g (format=csv) results/q10_delivery_by_state.csv

-- Q11a Late % by purchase month.
SELECT date_trunc('month', purchase_ts)::date AS month, COUNT(*) AS delivered_orders,
       COUNT(*) FILTER (WHERE is_late) AS late_orders, ROUND(100.0 * AVG(is_late::int), 2) AS late_pct
FROM order_summary WHERE is_delivered GROUP BY 1 ORDER BY 1
\g (format=csv) results/q11a_late_by_month.csv

-- Q11b Late % by state and month (long format).
SELECT customer_state AS state, date_trunc('month', purchase_ts)::date AS month, COUNT(*) AS delivered_orders,
       ROUND(100.0 * AVG(is_late::int), 2) AS late_pct
FROM order_summary WHERE is_delivered GROUP BY 1, 2 ORDER BY 1, 2
\g (format=csv) results/q11b_late_by_state_month.csv

-- Q12a Review score: late vs on-time (delivered orders with a review, latest review per order).
SELECT CASE WHEN is_late THEN 'late' ELSE 'on time' END AS delivery, COUNT(*) AS orders, ROUND(AVG(review_score), 3) AS avg_review,
       ROUND(100.0 * AVG((review_score <= 2)::int), 2) AS pct_1_2_stars, ROUND(100.0 * AVG((review_score = 1)::int), 2) AS pct_1_star,
       ROUND(100.0 * AVG((review_score = 5)::int), 2) AS pct_5_stars
FROM order_summary WHERE is_delivered AND review_score IS NOT NULL GROUP BY 1 ORDER BY 1 DESC
\g (format=csv) results/q12a_review_late_vs_ontime.csv

-- Q12b Review score distribution (latest review per order).
SELECT review_score, COUNT(*) AS orders, ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct,
       COUNT(*) FILTER (WHERE is_late) AS late_orders, ROUND(100.0 * COUNT(*) FILTER (WHERE is_late) / COUNT(*), 2) AS late_pct_within_score
FROM order_summary WHERE review_score IS NOT NULL GROUP BY 1 ORDER BY 1
\g (format=csv) results/q12b_review_distribution.csv

-- Q12c Review score by delivery delay bucket (days after the estimated date).
SELECT CASE WHEN d <= -7 THEN '1 a week or more early' WHEN d <= 0 THEN '2 on time (0-6 days early)' WHEN d <= 3 THEN '3 1-3 days late'
            WHEN d <= 7 THEN '4 4-7 days late' ELSE '5 more than 7 days late' END AS delay_bucket,
       COUNT(*) AS orders, ROUND(AVG(review_score), 2) AS avg_review, ROUND(100.0 * AVG((review_score <= 2)::int), 1) AS pct_1_2_stars
FROM (SELECT o.order_delivered_customer_date::date - o.order_estimated_delivery_date::date AS d, s.review_score
      FROM orders o JOIN order_summary s USING (order_id) WHERE s.is_delivered AND s.review_score IS NOT NULL) x
GROUP BY 1 ORDER BY 1
\g (format=csv) results/q12c_review_by_delay.csv

-- ===================== SELLERS =====================
CREATE TEMP TABLE seller_stats AS
WITH so AS (SELECT seller_id, order_id, SUM(price) AS rev FROM order_items GROUP BY 1, 2)
SELECT so.seller_id, s.seller_state, COUNT(*) AS orders, SUM(so.rev) AS revenue, AVG(os.review_score) AS avg_review,
       100.0 * COUNT(*) FILTER (WHERE os.is_late) / NULLIF(COUNT(*) FILTER (WHERE os.is_delivered), 0) AS late_pct
FROM so JOIN sellers s USING (seller_id) JOIN order_summary os USING (order_id)
GROUP BY 1, 2;

-- Q13a Top 20 sellers by revenue (DENSE_RANK).
SELECT DENSE_RANK() OVER (ORDER BY revenue DESC) AS revenue_rank, seller_id, seller_state, orders, ROUND(revenue, 2) AS revenue,
       ROUND(avg_review, 2) AS avg_review, ROUND(late_pct, 2) AS late_pct
FROM seller_stats ORDER BY revenue_rank LIMIT 20
\g (format=csv) results/q13a_top_sellers.csv

-- Q13b Revenue share by seller decile (decile 1 = top 10% of sellers by revenue).
SELECT decile, COUNT(*) AS sellers, ROUND(SUM(revenue), 2) AS revenue, ROUND(100 * SUM(revenue) / SUM(SUM(revenue)) OVER (), 2) AS revenue_share_pct,
       ROUND(100 * SUM(SUM(revenue)) OVER (ORDER BY decile) / SUM(SUM(revenue)) OVER (), 2) AS cumulative_share_pct
FROM (SELECT revenue, NTILE(10) OVER (ORDER BY revenue DESC) AS decile FROM seller_stats) x GROUP BY 1 ORDER BY 1
\g (format=csv) results/q13b_seller_deciles.csv

-- Q14 Risk list: sellers with average review < 3 and more than 50 orders.
SELECT seller_id, seller_state, orders, ROUND(revenue, 2) AS revenue, ROUND(avg_review, 2) AS avg_review, ROUND(late_pct, 2) AS late_pct
FROM seller_stats WHERE avg_review < 3 AND orders > 50 ORDER BY avg_review
\g (format=csv) results/q14_seller_risk_list.csv

-- ===================== INTEGRITY INVESTIGATIONS (guide section 5A) =====================
-- Q15 The orders with no items, by status.
SELECT o.order_status, COUNT(*) AS orders_without_items FROM orders o
WHERE NOT EXISTS (SELECT 1 FROM order_items i WHERE i.order_id = o.order_id) GROUP BY 1 ORDER BY 2 DESC
\g (format=csv) results/q15_orders_without_items.csv

-- Q16a Orders where payments differ from items + freight by more than R$1, grouped by likely cause.
SELECT CASE WHEN paid > order_total AND max_installments > 1 THEN 'paid more, in installments (interest)'
            WHEN paid > order_total                         THEN 'paid more, single payment'
            WHEN n_payment_types > 1                        THEN 'paid less, mixed payment types (voucher)'
            ELSE 'paid less, one payment type' END AS cause,
       COUNT(*) AS orders, ROUND(SUM(paid - order_total), 2) AS net_difference
FROM order_summary WHERE n_items > 0 AND paid IS NOT NULL AND ABS(paid - order_total) > 1 GROUP BY 1 ORDER BY 2 DESC
\g (format=csv) results/q16a_payment_mismatch_causes.csv

-- Q16b The 10 largest payment differences.
SELECT order_id, order_status, ROUND(order_total, 2) AS items_plus_freight, paid, ROUND(paid - order_total, 2) AS difference,
       n_payment_types, max_installments, first_payment_type
FROM order_summary WHERE n_items > 0 AND paid IS NOT NULL AND ABS(paid - order_total) > 1 ORDER BY ABS(paid - order_total) DESC LIMIT 10
\g (format=csv) results/q16b_payment_mismatch_top10.csv

-- Q17 Orders by status.
SELECT order_status, COUNT(*) AS orders, ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct FROM orders GROUP BY 1 ORDER BY 2 DESC
\g (format=csv) results/q17_order_status.csv

\echo Analysis done: 25 result files written to results/
