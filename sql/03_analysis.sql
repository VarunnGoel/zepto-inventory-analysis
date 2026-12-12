\echo 'Overall price, discount and availability'

SELECT
    count(*) AS listings,
    count(DISTINCT category) AS categories,
    count(*) FILTER (WHERE out_of_stock IS FALSE) AS in_stock_rows,
    count(*) FILTER (WHERE out_of_stock) AS out_of_stock_rows,
    round(100.0 * count(*) FILTER (WHERE out_of_stock) / count(out_of_stock), 2)
        AS out_of_stock_pct,
    sum(available_quantity) FILTER (WHERE out_of_stock IS FALSE AND available_quantity > 0)
        AS available_units,
    round(sum(available_stock_value_inr), 2) AS available_stock_value_inr,
    round(percentile_cont(0.5) WITHIN GROUP (ORDER BY selling_price_inr)::numeric, 2)
        AS median_selling_price_inr,
    round(avg(discount_pct), 2) AS avg_listed_discount_pct,
    count(*) FILTER (WHERE discount_pct = 0) AS zero_discount_rows,
    round(100.0 * count(*) FILTER (WHERE discount_pct = 0) / count(discount_pct), 2)
        AS zero_discount_pct
FROM zepto.catalog;

\echo 'Category stock, listed discounts and share of available stock value'

WITH category_totals AS (
    SELECT
        category,
        count(*) AS listings,
        count(*) FILTER (WHERE out_of_stock) AS out_of_stock_rows,
        count(out_of_stock) AS known_stock_rows,
        avg(discount_pct) AS avg_listed_discount_pct,
        sum(available_stock_value_inr) AS available_stock_value_inr,
        count(*) FILTER (WHERE out_of_stock AND mrp_inr > 300)
            AS out_of_stock_with_mrp_over_300
    FROM zepto.catalog
    GROUP BY category
)
SELECT
    category,
    listings,
    out_of_stock_rows,
    round(100.0 * out_of_stock_rows / nullif(known_stock_rows, 0), 2) AS out_of_stock_pct,
    round(avg_listed_discount_pct, 2) AS avg_listed_discount_pct,
    round(available_stock_value_inr, 2) AS available_stock_value_inr,
    round(100.0 * available_stock_value_inr
        / nullif(sum(available_stock_value_inr) OVER (), 0), 2) AS stock_value_share_pct,
    out_of_stock_with_mrp_over_300
FROM category_totals
ORDER BY available_stock_value_inr DESC NULLS LAST, category;

\echo 'Discounts by availability'

SELECT
    out_of_stock,
    count(discount_pct) AS listings_with_discount,
    round(avg(discount_pct), 2) AS avg_listed_discount_pct,
    count(*) FILTER (WHERE discount_pct >= 20) AS rows_with_discount_at_least_20,
    round(100.0 * count(*) FILTER (WHERE discount_pct >= 20)
        / nullif(count(discount_pct), 0), 2) AS pct_with_discount_at_least_20
FROM zepto.catalog
WHERE out_of_stock IS NOT NULL
GROUP BY out_of_stock
ORDER BY out_of_stock;

\echo 'Highest-MRP out-of-stock listings within each category'

WITH ranked AS (
    SELECT
        listing_id,
        category,
        product_name,
        mrp_inr,
        selling_price_inr,
        row_number() OVER (
            PARTITION BY category ORDER BY mrp_inr DESC, listing_id
        ) AS category_rank
    FROM zepto.catalog
    WHERE out_of_stock AND mrp_inr > 300
)
SELECT
    category, category_rank, listing_id, product_name,
    round(mrp_inr, 2) AS mrp_inr,
    round(selling_price_inr, 2) AS selling_price_inr
FROM ranked
WHERE category_rank <= 3
ORDER BY category, category_rank;

\echo 'In-stock price per 100 g within categories (recorded weights of at least 100 g)'

WITH unit_prices AS (
    SELECT
        listing_id, category, product_name, weight_grams, selling_price_inr,
        100 * selling_price_inr / weight_grams AS price_per_100g_inr
    FROM zepto.catalog
    WHERE out_of_stock IS FALSE AND available_quantity > 0 AND weight_grams >= 100
),
ranked AS (
    SELECT *,
        row_number() OVER (
            PARTITION BY category ORDER BY price_per_100g_inr, listing_id
        ) AS category_rank
    FROM unit_prices
)
SELECT
    category, category_rank, listing_id, product_name, weight_grams,
    round(selling_price_inr, 2) AS selling_price_inr,
    round(price_per_100g_inr, 2) AS price_per_100g_inr
FROM ranked
WHERE category_rank <= 3
ORDER BY category, category_rank;
