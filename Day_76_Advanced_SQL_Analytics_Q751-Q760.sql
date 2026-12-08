
-- ============================================================
-- Day 76: Advanced SQL Analytics
-- Queries: Q751-Q760
-- Database: MySQL 8.0+
--
-- Tables:
-- customers(customer_id, customer_name, city)
-- products(product_id, product_name, category, price, cost_price)
-- orders(order_id, customer_id, order_date, status)
-- order_items(order_id, product_id, quantity, price)
--
-- Revenue = quantity * selling price
-- Profit  = quantity * (selling price - cost price)
-- ============================================================


-- ============================================================
-- Q751: Customers Whose Total Spending Is Greater
-- Than the Average Spending of All Customers
-- Include customers with no orders in the average.
-- ============================================================

WITH customer_spending AS (
    SELECT
        c.customer_id,
        c.customer_name,
        COALESCE(
            SUM(oi.quantity * oi.price),
            0
        ) AS total_spending
    FROM customers c
    LEFT JOIN orders o
        ON c.customer_id = o.customer_id
    LEFT JOIN order_items oi
        ON o.order_id = oi.order_id
    GROUP BY
        c.customer_id,
        c.customer_name
),
average_spending AS (
    SELECT
        AVG(total_spending) AS average_customer_spending
    FROM customer_spending
)
SELECT
    cs.customer_id,
    cs.customer_name,
    ROUND(cs.total_spending, 2) AS total_spending,
    ROUND(a.average_customer_spending, 2)
        AS average_customer_spending
FROM customer_spending cs
CROSS JOIN average_spending a
WHERE cs.total_spending > a.average_customer_spending
ORDER BY cs.total_spending DESC;


-- ============================================================
-- Q752: Top 3 Products by Quantity Sold in Each Category
-- Include ties.
-- ============================================================

WITH product_quantity AS (
    SELECT
        p.product_id,
        p.product_name,
        p.category,
        SUM(oi.quantity) AS total_quantity_sold
    FROM products p
    JOIN order_items oi
        ON p.product_id = oi.product_id
    GROUP BY
        p.product_id,
        p.product_name,
        p.category
),
ranked_products AS (
    SELECT
        *,
        DENSE_RANK() OVER (
            PARTITION BY category
            ORDER BY total_quantity_sold DESC
        ) AS quantity_rank
    FROM product_quantity
)
SELECT
    product_id,
    product_name,
    category,
    total_quantity_sold,
    quantity_rank
FROM ranked_products
WHERE quantity_rank <= 3
ORDER BY category, quantity_rank, product_name;


-- ============================================================
-- Q753: Customer Monthly Revenue, Previous Month Revenue,
-- and Month-over-Month Growth Percentage
-- ============================================================

WITH monthly_revenue AS (
    SELECT
        o.customer_id,
        EXTRACT(YEAR FROM o.order_date) AS order_year,
        EXTRACT(MONTH FROM o.order_date) AS order_month,
        EXTRACT(YEAR FROM o.order_date) * 12
            + EXTRACT(MONTH FROM o.order_date) AS month_index,
        SUM(oi.quantity * oi.price) AS monthly_revenue
    FROM orders o
    JOIN order_items oi
        ON o.order_id = oi.order_id
    GROUP BY
        o.customer_id,
        EXTRACT(YEAR FROM o.order_date),
        EXTRACT(MONTH FROM o.order_date)
),
revenue_comparison AS (
    SELECT
        *,
        LAG(monthly_revenue) OVER (
            PARTITION BY customer_id
            ORDER BY month_index
        ) AS previous_month_revenue,
        LAG(month_index) OVER (
            PARTITION BY customer_id
            ORDER BY month_index
        ) AS previous_month_index
    FROM monthly_revenue
)
SELECT
    customer_id,
    order_year,
    order_month,
    ROUND(monthly_revenue, 2) AS monthly_revenue,
    ROUND(previous_month_revenue, 2)
        AS previous_month_revenue,
    CASE
        WHEN month_index - previous_month_index <> 1
            THEN NULL
        ELSE ROUND(
            (monthly_revenue - previous_month_revenue) * 100.0
            / NULLIF(previous_month_revenue, 0),
            2
        )
    END AS month_over_month_growth_percentage
FROM revenue_comparison
ORDER BY customer_id, month_index;


-- ============================================================
-- Q754: Customers Who Purchased in at Least
-- 4 Consecutive Calendar Months
-- ============================================================

WITH customer_months AS (
    SELECT DISTINCT
        customer_id,
        EXTRACT(YEAR FROM order_date) * 12
            + EXTRACT(MONTH FROM order_date) AS month_index
    FROM orders
),
numbered_months AS (
    SELECT
        customer_id,
        month_index,
        ROW_NUMBER() OVER (
            PARTITION BY customer_id
            ORDER BY month_index
        ) AS row_num
    FROM customer_months
),
month_groups AS (
    SELECT
        customer_id,
        month_index,
        month_index - row_num AS group_id
    FROM numbered_months
),
consecutive_periods AS (
    SELECT
        customer_id,
        group_id,
        COUNT(*) AS consecutive_months,
        MIN(month_index) AS starting_month_index,
        MAX(month_index) AS ending_month_index
    FROM month_groups
    GROUP BY customer_id, group_id
)
SELECT
    c.customer_id,
    c.customer_name,
    cp.consecutive_months,
    cp.starting_month_index,
    cp.ending_month_index
FROM consecutive_periods cp
JOIN customers c
    ON cp.customer_id = c.customer_id
WHERE cp.consecutive_months >= 4
ORDER BY c.customer_id, cp.starting_month_index;


-- ============================================================
-- Q755: Products Whose Profit Is Greater Than
-- Their Category's Average Product Profit
-- ============================================================

WITH product_profit AS (
    SELECT
        p.product_id,
        p.product_name,
        p.category,
        SUM(
            oi.quantity * (oi.price - p.cost_price)
        ) AS total_profit
    FROM products p
    JOIN order_items oi
        ON p.product_id = oi.product_id
    GROUP BY
        p.product_id,
        p.product_name,
        p.category
),
category_comparison AS (
    SELECT
        *,
        AVG(total_profit) OVER (
            PARTITION BY category
        ) AS category_average_profit
    FROM product_profit
)
SELECT
    product_id,
    product_name,
    category,
    ROUND(total_profit, 2) AS total_profit,
    ROUND(category_average_profit, 2)
        AS category_average_profit
FROM category_comparison
WHERE total_profit > category_average_profit
ORDER BY category, total_profit DESC;


-- ============================================================
-- Q756: Each Category's Percentage Contribution
-- to Total Company Profit
-- ============================================================

WITH category_profit AS (
    SELECT
        p.category,
        SUM(
            oi.quantity * (oi.price - p.cost_price)
        ) AS total_profit
    FROM products p
    JOIN order_items oi
        ON p.product_id = oi.product_id
    GROUP BY p.category
),
profit_contribution AS (
    SELECT
        category,
        total_profit,
        SUM(total_profit) OVER () AS company_total_profit
    FROM category_profit
)
SELECT
    category,
    ROUND(total_profit, 2) AS total_profit,
    ROUND(company_total_profit, 2) AS company_total_profit,
    ROUND(
        total_profit * 100.0
        / NULLIF(company_total_profit, 0),
        2
    ) AS profit_contribution_percentage
FROM profit_contribution
ORDER BY total_profit DESC;


-- ============================================================
-- Q757: Customers Whose Latest Order Value Is Greater
-- Than Their First Order Value
-- ============================================================

WITH order_values AS (
    SELECT
        o.customer_id,
        o.order_id,
        o.order_date,
        SUM(oi.quantity * oi.price) AS order_value
    FROM orders o
    JOIN order_items oi
        ON o.order_id = oi.order_id
    GROUP BY
        o.customer_id,
        o.order_id,
        o.order_date
),
ranked_orders AS (
    SELECT
        *,
        ROW_NUMBER() OVER (
            PARTITION BY customer_id
            ORDER BY order_date, order_id
        ) AS first_order_rank,
        ROW_NUMBER() OVER (
            PARTITION BY customer_id
            ORDER BY order_date DESC, order_id DESC
        ) AS latest_order_rank
    FROM order_values
),
customer_comparison AS (
    SELECT
        customer_id,
        MAX(
            CASE
                WHEN first_order_rank = 1
                THEN order_value
            END
        ) AS first_order_value,
        MAX(
            CASE
                WHEN latest_order_rank = 1
                THEN order_value
            END
        ) AS latest_order_value
    FROM ranked_orders
    GROUP BY customer_id
)
SELECT
    customer_id,
    ROUND(first_order_value, 2) AS first_order_value,
    ROUND(latest_order_value, 2) AS latest_order_value
FROM customer_comparison
WHERE latest_order_value > first_order_value
ORDER BY latest_order_value DESC;


-- ============================================================
-- Q758: Average Number of Days Between Consecutive
-- Purchases for Each Customer
-- MySQL 8.0+
-- ============================================================

WITH purchase_dates AS (
    SELECT DISTINCT
        customer_id,
        order_date
    FROM orders
),
purchase_gaps AS (
    SELECT
        customer_id,
        order_date,
        LAG(order_date) OVER (
            PARTITION BY customer_id
            ORDER BY order_date
        ) AS previous_purchase_date
    FROM purchase_dates
),
gap_calculation AS (
    SELECT
        customer_id,
        DATEDIFF(
            order_date,
            previous_purchase_date
        ) AS gap_days
    FROM purchase_gaps
    WHERE previous_purchase_date IS NOT NULL
)
SELECT
    customer_id,
    COUNT(*) AS purchase_intervals,
    ROUND(AVG(gap_days), 2) AS average_gap_days
FROM gap_calculation
GROUP BY customer_id
ORDER BY average_gap_days, customer_id;


-- ============================================================
-- Q759: Best-Selling Product in Each Month
-- Based on Total Quantity Sold. Include ties.
-- ============================================================

WITH monthly_product_sales AS (
    SELECT
        p.product_id,
        p.product_name,
        EXTRACT(YEAR FROM o.order_date) AS order_year,
        EXTRACT(MONTH FROM o.order_date) AS order_month,
        SUM(oi.quantity) AS total_quantity_sold
    FROM orders o
    JOIN order_items oi
        ON o.order_id = oi.order_id
    JOIN products p
        ON oi.product_id = p.product_id
    GROUP BY
        p.product_id,
        p.product_name,
        EXTRACT(YEAR FROM o.order_date),
        EXTRACT(MONTH FROM o.order_date)
),
ranked_products AS (
    SELECT
        *,
        DENSE_RANK() OVER (
            PARTITION BY order_year, order_month
            ORDER BY total_quantity_sold DESC
        ) AS monthly_rank
    FROM monthly_product_sales
)
SELECT
    product_id,
    product_name,
    order_year,
    order_month,
    total_quantity_sold,
    monthly_rank
FROM ranked_products
WHERE monthly_rank = 1
ORDER BY order_year, order_month, product_name;


-- ============================================================
-- Q760: Complete Category Performance Dashboard
-- Include Categories With No Sales
-- ============================================================

WITH category_metrics AS (
    SELECT
        p.category,
        COUNT(DISTINCT p.product_id) AS total_products,
        COALESCE(SUM(oi.quantity), 0) AS total_quantity_sold,
        COALESCE(
            SUM(oi.quantity * oi.price),
            0
        ) AS total_revenue,
        COALESCE(
            SUM(oi.quantity * p.cost_price),
            0
        ) AS total_cost,
        COALESCE(
            SUM(
                oi.quantity * (oi.price - p.cost_price)
            ),
            0
        ) AS total_profit
    FROM products p
    LEFT JOIN order_items oi
        ON p.product_id = oi.product_id
    GROUP BY p.category
),
category_analysis AS (
    SELECT
        *,
        total_profit * 100.0
            / NULLIF(total_revenue, 0)
            AS profit_margin_percentage,

        SUM(total_revenue) OVER ()
            AS company_total_revenue,

        DENSE_RANK() OVER (
            ORDER BY total_revenue DESC
        ) AS revenue_rank
    FROM category_metrics
)
SELECT
    category,
    total_products,
    total_quantity_sold,
    ROUND(total_revenue, 2) AS total_revenue,
    ROUND(total_cost, 2) AS total_cost,
    ROUND(total_profit, 2) AS total_profit,
    ROUND(profit_margin_percentage, 2)
        AS profit_margin_percentage,
    ROUND(
        total_revenue * 100.0
        / NULLIF(company_total_revenue, 0),
        2
    ) AS revenue_contribution_percentage,
    revenue_rank
FROM category_analysis
ORDER BY revenue_rank, category;


-- ============================================================
-- END OF DAY 76
-- Completed: Q751-Q760
-- Total Progress: 760 / 1000 = 76%
-- Remaining: 240 queries
-- ============================================================
