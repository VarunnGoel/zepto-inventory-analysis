-- Run with psql from the repository root.
-- Reloads the snapshot atomically. The raw table keeps the source units and values.
BEGIN;

CREATE SCHEMA IF NOT EXISTS zepto;

CREATE TABLE IF NOT EXISTS zepto.catalog_raw (
    listing_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    category text,
    product_name text,
    mrp_paise integer,
    discount_pct numeric,
    available_quantity integer,
    selling_price_paise integer,
    weight_grams integer,
    out_of_stock boolean,
    package_quantity integer
);

TRUNCATE zepto.catalog_raw RESTART IDENTITY;

\copy zepto.catalog_raw (category, product_name, mrp_paise, discount_pct, available_quantity, selling_price_paise, weight_grams, out_of_stock, package_quantity) FROM 'data/zepto_v2.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8')

CREATE OR REPLACE VIEW zepto.catalog AS
SELECT
    listing_id,
    btrim(category) AS category,
    btrim(product_name) AS product_name,
    mrp_paise / 100.0 AS mrp_inr,
    selling_price_paise / 100.0 AS selling_price_inr,
    discount_pct,
    available_quantity,
    weight_grams,
    out_of_stock,
    CASE
        WHEN out_of_stock IS FALSE AND available_quantity > 0
            THEN selling_price_paise * available_quantity::bigint / 100.0
        WHEN out_of_stock IS TRUE AND available_quantity = 0 THEN 0
    END AS available_stock_value_inr
FROM zepto.catalog_raw
WHERE nullif(btrim(category), '') IS NOT NULL
    AND nullif(btrim(product_name), '') IS NOT NULL
    AND mrp_paise > 0
    AND selling_price_paise BETWEEN 1 AND mrp_paise;

COMMIT;
