-- 05_views_functions.sql: reusable objects (view order_summary, function seller_scorecard).
-- Run order for the whole project: 01, 02, 05, 03, 04 (tests and analysis read these views). See run_all.sh.
\set ON_ERROR_STOP on

-- One row per order (99,441 rows, including the 775 orders without items).
-- Every child table is aggregated to order level BEFORE the join, so items x payments cannot fan out (#9).
--   revenue         = SUM(price) of the items, freight = SUM(freight_value), order_total = revenue + freight
--   paid            = SUM(payment_value), may differ from order_total (installment interest, vouchers)
--   delivery_days   = whole completed days (fraction dropped) from purchase time to delivery time (delivered orders with a date only, #7)
--   is_late         = delivered date later than the estimated date (compared by date, as the estimate has no time of day)
DROP VIEW IF EXISTS order_summary CASCADE;
CREATE VIEW order_summary AS
WITH items AS (
    SELECT order_id,
           COUNT(*)                      AS n_items,
           COUNT(DISTINCT seller_id)     AS n_sellers,
           SUM(price)                    AS revenue,
           SUM(freight_value)            AS freight
    FROM order_items
    GROUP BY order_id
), pay AS (
    SELECT order_id,
           SUM(payment_value)                                        AS paid,
           COUNT(*)                                                  AS n_payments,
           COUNT(DISTINCT payment_type)                              AS n_payment_types,
           MAX(payment_installments)                                 AS max_installments,
           (ARRAY_AGG(payment_type ORDER BY payment_sequential))[1]  AS first_payment_type
    FROM order_payments
    GROUP BY order_id
)
SELECT o.order_id,
       o.customer_id,
       c.customer_unique_id,
       c.customer_state,
       o.order_status,
       o.order_purchase_timestamp                                   AS purchase_ts,
       COALESCE(i.n_items, 0)                                       AS n_items,
       COALESCE(i.n_sellers, 0)                                     AS n_sellers,
       COALESCE(i.revenue, 0)                                       AS revenue,
       COALESCE(i.freight, 0)                                       AS freight,
       COALESCE(i.revenue, 0) + COALESCE(i.freight, 0)              AS order_total,
       p.paid,
       p.n_payments,
       p.n_payment_types,
       p.max_installments,
       p.first_payment_type,
       r.review_score,
       (o.order_status = 'delivered' AND o.order_delivered_customer_date IS NOT NULL) AS is_delivered,
       CASE WHEN o.order_status = 'delivered' AND o.order_delivered_customer_date IS NOT NULL
            THEN FLOOR(EXTRACT(EPOCH FROM (o.order_delivered_customer_date - o.order_purchase_timestamp)) / 86400.0)::int END AS delivery_days,
       CASE WHEN o.order_status = 'delivered' AND o.order_delivered_customer_date IS NOT NULL
            THEN o.order_delivered_customer_date::date > o.order_estimated_delivery_date::date END AS is_late
FROM orders o
JOIN customers c USING (customer_id)
LEFT JOIN items i USING (order_id)
LEFT JOIN pay p USING (order_id)
LEFT JOIN order_reviews_latest r USING (order_id);

-- One row per seller: orders that contain the seller's items, revenue of those items,
-- average review of those orders, share of the seller's delivered orders that were late.
CREATE OR REPLACE FUNCTION seller_scorecard(p_seller text)
RETURNS TABLE (seller_id text, orders bigint, revenue numeric, avg_review numeric, late_pct numeric)
LANGUAGE sql STABLE AS $$
    WITH s AS (
        SELECT oi.order_id, SUM(oi.price) AS rev
        FROM order_items oi
        WHERE oi.seller_id = p_seller
        GROUP BY oi.order_id
    )
    SELECT p_seller,
           COUNT(*),
           ROUND(SUM(s.rev), 2),
           ROUND(AVG(os.review_score), 2),
           ROUND(100.0 * COUNT(*) FILTER (WHERE os.is_late) / NULLIF(COUNT(*) FILTER (WHERE os.is_delivered), 0), 2)
    FROM s
    JOIN order_summary os ON os.order_id = s.order_id;
$$;

-- Smoke test: the busiest seller.
SELECT * FROM seller_scorecard((SELECT seller_id FROM order_items GROUP BY seller_id ORDER BY COUNT(*) DESC LIMIT 1));
SELECT COUNT(*) AS order_summary_rows, ROUND(SUM(revenue), 2) AS revenue, ROUND(SUM(freight), 2) AS freight FROM order_summary;
