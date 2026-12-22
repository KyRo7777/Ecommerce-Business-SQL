-- 01_schema.sql: the 9-table Olist schema (primary keys, foreign keys, checks).
-- Run from the repo root:  psql -d olist -f sql/01_schema.sql
\set ON_ERROR_STOP on
DROP TABLE IF EXISTS order_reviews, order_payments, order_items, orders, products, sellers,
                     customers, geolocation, category_translation CASCADE;

CREATE TABLE customers (
    customer_id              text PRIMARY KEY,          -- one id per ORDER, not per person
    customer_unique_id       text NOT NULL,             -- the person: use this for customer counts
    customer_zip_code_prefix integer,
    customer_city            text,
    customer_state           char(2)
);

CREATE TABLE sellers (
    seller_id              text PRIMARY KEY,
    seller_zip_code_prefix integer,
    seller_city            text,
    seller_state           char(2)
);

CREATE TABLE category_translation (
    product_category_name         text PRIMARY KEY,
    product_category_name_english text NOT NULL
);

CREATE TABLE products (
    product_id                 text PRIMARY KEY,
    product_category_name      text,                    -- Portuguese, NULL for 610 products
    product_name_lenght        numeric,                 -- misspelt in the source, renamed in 02
    product_description_lenght numeric,                 -- misspelt in the source, renamed in 02
    product_photos_qty         numeric,
    product_weight_g           numeric,
    product_length_cm          numeric,
    product_height_cm          numeric,
    product_width_cm           numeric
);

CREATE TABLE geolocation (                              -- NOT unique per zip prefix
    geolocation_zip_code_prefix integer,
    geolocation_lat             double precision,
    geolocation_lng             double precision,
    geolocation_city            text,
    geolocation_state           char(2)
);

CREATE TABLE orders (
    order_id                      text PRIMARY KEY,
    customer_id                   text NOT NULL REFERENCES customers (customer_id),
    order_status                  text NOT NULL,
    order_purchase_timestamp      timestamp NOT NULL,
    order_approved_at             timestamp,
    order_delivered_carrier_date  timestamp,
    order_delivered_customer_date timestamp,
    order_estimated_delivery_date timestamp NOT NULL
);

CREATE TABLE order_items (
    order_id            text    NOT NULL REFERENCES orders (order_id),
    order_item_id       integer NOT NULL,
    product_id          text    NOT NULL REFERENCES products (product_id),
    seller_id           text    NOT NULL REFERENCES sellers (seller_id),
    shipping_limit_date timestamp,
    price               numeric(10,2) NOT NULL,
    freight_value       numeric(10,2) NOT NULL,
    PRIMARY KEY (order_id, order_item_id)
);

CREATE TABLE order_payments (
    order_id             text    NOT NULL REFERENCES orders (order_id),
    payment_sequential   integer NOT NULL,
    payment_type         text    NOT NULL,
    payment_installments integer NOT NULL,
    payment_value        numeric(10,2) NOT NULL,
    PRIMARY KEY (order_id, payment_sequential)
);

CREATE TABLE order_reviews (                            -- review_id repeats across orders, order_id repeats across reviews
    review_id               text    NOT NULL,
    order_id                text    NOT NULL REFERENCES orders (order_id),
    review_score            smallint NOT NULL CHECK (review_score BETWEEN 1 AND 5),
    review_comment_title    text,
    review_comment_message  text,
    review_creation_date    timestamp,
    review_answer_timestamp timestamp,
    PRIMARY KEY (review_id, order_id)
);
