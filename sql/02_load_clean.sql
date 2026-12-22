-- 02_load_clean.sql: load the CSVs, then apply the cleaning steps of the guide (section 3).
-- Run from the repo root (paths are relative):  psql -d olist -f sql/02_load_clean.sql
\set ON_ERROR_STOP on

-- Load order follows the foreign keys. Timestamps are text in the files; the columns are TIMESTAMP, so COPY parses them (#1).
\copy category_translation FROM 'data/product_category_name_translation.csv' CSV HEADER
\copy customers FROM 'data/olist_customers_dataset.csv' CSV HEADER
\copy sellers FROM 'data/olist_sellers_dataset.csv' CSV HEADER
\copy products FROM 'data/olist_products_dataset.csv' CSV HEADER
\copy orders FROM 'data/olist_orders_dataset.csv' CSV HEADER
\copy order_items FROM 'data/olist_order_items_dataset.csv' CSV HEADER
\copy order_payments FROM 'data/olist_order_payments_dataset.csv' CSV HEADER
\copy order_reviews FROM 'data/olist_order_reviews_dataset.csv' CSV HEADER
-- #2 geolocation is gzipped
\copy geolocation FROM PROGRAM 'gunzip -c data/olist_geolocation_dataset.csv.gz' CSV HEADER

-- #6 misspelt columns
ALTER TABLE products RENAME COLUMN product_name_lenght TO product_name_length;
ALTER TABLE products RENAME COLUMN product_description_lenght TO product_description_length;

-- Indexes on the join keys (primary keys already index order_items(order_id, ...)).
CREATE INDEX ix_items_order    ON order_items (order_id);
CREATE INDEX ix_items_product  ON order_items (product_id);
CREATE INDEX ix_items_seller   ON order_items (seller_id);
CREATE INDEX ix_orders_cust    ON orders (customer_id);
CREATE INDEX ix_orders_purch   ON orders (order_purchase_timestamp);
CREATE INDEX ix_pay_order      ON order_payments (order_id);
CREATE INDEX ix_reviews_order  ON order_reviews (order_id);
CREATE INDEX ix_cust_unique    ON customers (customer_unique_id);

-- #3 customer_id is per order: nothing to change in the data, every customer count below uses customer_unique_id.

-- #4 + #5 product dimension with English category names.
-- The guide's COALESCE(english, 'unknown') would also relabel the 13 products whose Portuguese
-- category has no translation row (pc_gamer, portateis_cozinha...). Those keep their Portuguese name here,
-- so 'unknown' means exactly "the product has no category" (610 products).
DROP TABLE IF EXISTS product_dim;
CREATE TABLE product_dim AS
SELECT p.product_id,
       p.product_category_name,
       COALESCE(t.product_category_name_english, p.product_category_name, 'unknown') AS category_en,
       p.product_name_length, p.product_description_length, p.product_photos_qty,
       p.product_weight_g, p.product_length_cm, p.product_height_cm, p.product_width_cm
FROM products p
LEFT JOIN category_translation t USING (product_category_name);
ALTER TABLE product_dim ADD PRIMARY KEY (product_id);

-- #8 one review per order: the latest answer wins (ties broken by review_id so the result is deterministic).
DROP TABLE IF EXISTS order_reviews_latest;
CREATE TABLE order_reviews_latest AS
SELECT DISTINCT ON (order_id)
       order_id, review_id, review_score, review_comment_title, review_comment_message,
       review_creation_date, review_answer_timestamp
FROM order_reviews
ORDER BY order_id, review_answer_timestamp DESC, review_id;
ALTER TABLE order_reviews_latest ADD PRIMARY KEY (order_id);

-- #10 one row per zip prefix (average coordinates, most common state).
DROP TABLE IF EXISTS geo_zip;
CREATE TABLE geo_zip AS
SELECT geolocation_zip_code_prefix AS zip,
       AVG(geolocation_lat) AS lat,
       AVG(geolocation_lng) AS lng,
       MODE() WITHIN GROUP (ORDER BY geolocation_state) AS state,
       COUNT(*) AS source_rows
FROM geolocation
GROUP BY geolocation_zip_code_prefix;
ALTER TABLE geo_zip ADD PRIMARY KEY (zip);

-- #7, #9 and #11 are handled where they matter: delivery metrics filter delivered orders with a date (05_views_functions.sql),
-- every child table is aggregated to order level before joining (order_summary), review text is never used in numbers.
ANALYZE;

SELECT 'customers' AS tbl, COUNT(*) AS rows FROM customers
UNION ALL SELECT 'orders', COUNT(*) FROM orders
UNION ALL SELECT 'order_items', COUNT(*) FROM order_items
UNION ALL SELECT 'order_payments', COUNT(*) FROM order_payments
UNION ALL SELECT 'order_reviews', COUNT(*) FROM order_reviews
UNION ALL SELECT 'products', COUNT(*) FROM products
UNION ALL SELECT 'sellers', COUNT(*) FROM sellers
UNION ALL SELECT 'category_translation', COUNT(*) FROM category_translation
UNION ALL SELECT 'geolocation', COUNT(*) FROM geolocation
UNION ALL SELECT 'geo_zip', COUNT(*) FROM geo_zip
UNION ALL SELECT 'order_reviews_latest', COUNT(*) FROM order_reviews_latest;
