# Zepto Inventory and Pricing Analysis

A PostgreSQL case study on a public Zepto product-listing snapshot. The analysis examines stock availability, listed discounts and the selling-price value of available stock. It also tests whether overlapping category listings distort the totals.

[Read the analysis report (PDF)](reports/zepto-inventory-analysis.pdf)

## Findings

| Question | What the snapshot shows |
| --- | --- |
| Where were stockouts most prevalent? | **453 of 3,731 valid listing rows (12.14%)** were out of stock. Biscuits had the highest observed rate at **28.57%** (42 of 147). Cooking Essentials and Munchies each had 64 out-of-stock rows, and their listing data matched exactly. |
| How much does category overlap affect stock value? | Four groups of categories contained identical listing records. Counting each distinct category profile once lowered the row-based estimate by **49.58%**, from **₹22,43,080.60** to **₹11,31,041.60**. |
| How were products priced and discounted? | The median listed selling price was **₹104**. **31.55%** of listings showed no discount. Fruits & Vegetables had the highest average listed discount (**15.46%** across 93 rows). |

The stock-value measure sums selling price × available quantity for rows explicitly in stock with positive quantities. The snapshot lacks stable product IDs, store identifiers, timestamps and sales data. Use these figures for catalog and data-quality review. A comparison across locations, a replenishment forecast or a revenue estimate would require additional data.

## Reproduce the analysis

Install PostgreSQL and run the following from the repository root. Use a fresh local database called `zepto_analysis`, or reconnect to a database dedicated to this project. The loader replaces the contents of its staging table each time.

```sh
createdb zepto_analysis

psql -X -v ON_ERROR_STOP=1 -d zepto_analysis \
  -f sql/01_load.sql \
  -f sql/02_quality_checks.sql \
  -f sql/03_analysis.sql \
  -f sql/04_category_overlap.sql
```

The loader uses PostgreSQL's `psql` client to read the local CSV. Tested with PostgreSQL 14.

| File | Role |
| --- | --- |
| [`data/zepto_v2.csv`](data/zepto_v2.csv) | Byte-for-byte copy of the upstream CSV, including its original encoding and line endings |
| [`sql/01_load.sql`](sql/01_load.sql) | Loads the source values into a staging table and converts paise to rupees in a view |
| [`sql/02_quality_checks.sql`](sql/02_quality_checks.sql) | Audits missing fields, invalid prices, stock consistency, weights and repeated rows |
| [`sql/03_analysis.sql`](sql/03_analysis.sql) | Measures stockouts and stock value by category and ranks high-MRP stockouts and unit prices |
| [`sql/04_category_overlap.sql`](sql/04_category_overlap.sql) | Compares full category profiles and measures the effect of counting each profile once |
| [`reports/zepto-inventory-analysis.pdf`](reports/zepto-inventory-analysis.pdf) | Findings, sensitivity analysis, methodology and follow-up priorities |

## Dataset and method

Each record is a catalog listing from the snapshot. PostgreSQL assigns a local row ID so individual records can be traced back to the import. The raw CSV contains 3,732 rows. The SQL trims outer spaces in category and product names, excludes one row whose MRP and selling price were both zero, and retains repeated names and listing rows for the main analysis. The exact-row and cross-category comparisons show how those choices affect the metrics.

| Source fields | Interpretation |
| --- | --- |
| `Category`, `name` | Catalog labels and product names, which can repeat across listings |
| `mrp`, `discountedSellingPrice` | Maximum retail price and listed selling price, both recorded in paise |
| `discountPercent` | Listed discount percentage. Reported averages weight each listing equally. |
| `availableQuantity`, `outOfStock` | Recorded quantity and availability flag |
| `weightInGms`, `quantity` | Recorded weight and package-quantity field. Unit-price queries use the weight field for listings recorded at 100 g or more. |
