BEGIN;

-- Compare the full original row except its category and generated identifier.
-- Sorting before aggregation makes the comparison independent of CSV row order.
CREATE TEMP TABLE category_profiles ON COMMIT DROP AS
WITH valid_rows AS (
    SELECT
        catalog.category,
        catalog.out_of_stock,
        catalog.available_stock_value_inr,
        to_jsonb(raw) - ARRAY['listing_id', 'category'] AS listing_profile
    FROM zepto.catalog
    JOIN zepto.catalog_raw AS raw USING (listing_id)
)
SELECT
    category,
    array_agg(listing_profile ORDER BY listing_profile) AS listing_profiles,
    count(*) AS listings,
    count(out_of_stock) AS known_stock_rows,
    count(*) FILTER (WHERE out_of_stock) AS out_of_stock_rows,
    sum(available_stock_value_inr) AS stock_value_inr
FROM valid_rows
GROUP BY category;

\echo 'Categories with identical sets of listing rows, including repeat counts'

SELECT
    string_agg(category, ' / ' ORDER BY category) AS categories_with_identical_rows,
    count(*) AS category_count,
    max(listings) AS listings_per_category,
    max(out_of_stock_rows) AS out_of_stock_rows_per_category,
    round(max(stock_value_inr), 2) AS stock_value_inr_per_category
FROM category_profiles
GROUP BY listing_profiles
HAVING count(*) > 1
ORDER BY listings_per_category DESC, categories_with_identical_rows;

\echo 'Sensitivity to counting each distinct category profile once'

WITH ranked_profiles AS (
    SELECT *,
        row_number() OVER (PARTITION BY listing_profiles ORDER BY category) AS profile_copy
    FROM category_profiles
)
SELECT
    count(*) AS source_categories,
    count(*) FILTER (WHERE profile_copy = 1) AS distinct_category_profiles,
    sum(listings) AS source_listings,
    sum(listings) FILTER (WHERE profile_copy = 1) AS listings_after_collapsing_profiles,
    round(100.0 * sum(out_of_stock_rows) / nullif(sum(known_stock_rows), 0), 2)
        AS source_out_of_stock_pct,
    round(100.0 * sum(out_of_stock_rows) FILTER (WHERE profile_copy = 1)
        / nullif(sum(known_stock_rows) FILTER (WHERE profile_copy = 1), 0), 2)
        AS out_of_stock_pct_after_collapsing_profiles,
    round(sum(stock_value_inr), 2) AS source_stock_value_inr,
    round(sum(stock_value_inr) FILTER (WHERE profile_copy = 1), 2)
        AS stock_value_inr_after_collapsing_profiles,
    round(100.0 * sum(stock_value_inr) FILTER (WHERE profile_copy > 1)
        / nullif(sum(stock_value_inr), 0), 2) AS stock_value_reduction_pct
FROM ranked_profiles;

COMMIT;
