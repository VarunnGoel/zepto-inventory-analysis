\echo 'Import audit and quality checks'

SELECT
    count(*) AS source_rows,
    (SELECT count(*) FROM zepto.catalog) AS valid_listings,
    count(*) - (SELECT count(*) FROM zepto.catalog) AS excluded_rows,
    count(DISTINCT btrim(category)) AS categories,
    count(*) FILTER (
        WHERE nullif(btrim(category), '') IS NULL OR nullif(btrim(product_name), '') IS NULL
            OR mrp_paise IS NULL OR selling_price_paise IS NULL OR discount_pct IS NULL
            OR available_quantity IS NULL OR weight_grams IS NULL OR out_of_stock IS NULL
            OR package_quantity IS NULL
    ) AS rows_with_missing_fields,
    count(*) FILTER (
        WHERE mrp_paise <= 0 OR selling_price_paise <= 0 OR selling_price_paise > mrp_paise
    ) AS rows_with_invalid_prices,
    count(*) FILTER (
        WHERE product_name <> btrim(product_name) OR category <> btrim(category)
    ) AS rows_with_outer_spaces,
    count(*) FILTER (WHERE weight_grams <= 0) AS rows_with_nonpositive_weight,
    count(*) FILTER (WHERE package_quantity <= 0) AS rows_with_nonpositive_package_quantity,
    count(*) FILTER (
        WHERE out_of_stock IS NOT NULL AND available_quantity IS NOT NULL
            AND (available_quantity < 0 OR out_of_stock <> (available_quantity = 0))
    ) AS rows_with_stock_conflicts,
    count(*) FILTER (
        WHERE abs(discount_pct - 100.0 * (mrp_paise - selling_price_paise)
            / nullif(mrp_paise, 0)) > 1
    ) AS rows_with_discount_gap_over_one_point
FROM zepto.catalog_raw;

\echo 'Normalized name repetition'

WITH names AS (
    SELECT
        lower(product_name) AS normalized_name,
        count(*) AS listings,
        count(DISTINCT category) AS categories
    FROM zepto.catalog
    GROUP BY lower(product_name)
)
SELECT
    count(*) AS distinct_names,
    count(*) FILTER (WHERE listings > 1) AS names_on_multiple_rows,
    count(*) FILTER (WHERE categories > 1) AS names_in_multiple_categories
FROM names;

\echo 'Sensitivity to removing exact copies of source rows'

WITH repeated_rows AS (
    SELECT
        listing_id,
        row_number() OVER (
            PARTITION BY category, product_name, mrp_paise, discount_pct,
                available_quantity, selling_price_paise, weight_grams, out_of_stock,
                package_quantity
            ORDER BY listing_id
        ) AS copy_number
    FROM zepto.catalog_raw
)
SELECT
    count(*) FILTER (WHERE copy_number > 1) AS excess_exact_copies,
    round(100.0 * count(*) FILTER (WHERE out_of_stock) / count(out_of_stock), 2)
        AS observed_out_of_stock_pct,
    round(100.0 * count(*) FILTER (WHERE out_of_stock AND copy_number = 1)
        / nullif(count(out_of_stock) FILTER (WHERE copy_number = 1), 0), 2)
        AS out_of_stock_pct_without_exact_copies,
    round(sum(available_stock_value_inr), 2) AS stock_value_inr,
    round(sum(available_stock_value_inr) FILTER (WHERE copy_number = 1), 2)
        AS stock_value_inr_without_exact_copies
FROM zepto.catalog
JOIN repeated_rows USING (listing_id);
