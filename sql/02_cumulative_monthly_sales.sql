USE otus_mysql_window_functions;

WITH RECURSIVE month_bounds AS (
    SELECT
        CAST(DATE_FORMAT(MIN(`date`), '%Y-%m-01') AS DATE) AS min_month,
        CAST(DATE_FORMAT(MAX(`date`), '%Y-%m-01') AS DATE) AS max_month
    FROM sales
),
months AS (
    SELECT
        min_month AS month_start,
        max_month
    FROM month_bounds
    WHERE min_month IS NOT NULL

    UNION ALL

    SELECT
        DATE_ADD(month_start, INTERVAL 1 MONTH),
        max_month
    FROM months
    WHERE month_start < max_month
),
monthly_sales AS (
    SELECT
        store_id,
        CAST(DATE_FORMAT(`date`, '%Y-%m-01') AS DATE) AS month_start,
        SUM(sale_amount) AS month_amount
    FROM sales
    GROUP BY
        store_id,
        CAST(DATE_FORMAT(`date`, '%Y-%m-01') AS DATE)
)
SELECT
    st.store_id,
    st.address,
    m.month_start,
    COALESCE(ms.month_amount, 0) AS month_amount,
    SUM(COALESCE(ms.month_amount, 0)) OVER (
        PARTITION BY st.store_id
        ORDER BY m.month_start
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS running_total
FROM stores st
CROSS JOIN months m
LEFT JOIN monthly_sales ms
    ON ms.store_id = st.store_id
    AND ms.month_start = m.month_start
ORDER BY st.store_id, m.month_start;
