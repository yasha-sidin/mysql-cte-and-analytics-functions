USE otus_mysql_window_functions;

WITH RECURSIVE top_store AS (
    SELECT
        store_id,
        COUNT(*) AS sales_count
    FROM sales
    GROUP BY store_id
    ORDER BY sales_count DESC, store_id
    LIMIT 1
),
date_bounds AS (
    SELECT
        CURRENT_DATE - INTERVAL 29 DAY AS start_date,
        CURRENT_DATE AS end_date
),
days AS (
    SELECT
        start_date AS sale_day,
        end_date
    FROM date_bounds

    UNION ALL

    SELECT
        DATE_ADD(sale_day, INTERVAL 1 DAY),
        end_date
    FROM days
    WHERE sale_day < end_date
),
daily_sales AS (
    SELECT
        DATE(s.`date`) AS sale_day,
        SUM(s.sale_amount) AS day_amount
    FROM sales s
    JOIN top_store ts
        ON ts.store_id = s.store_id
    CROSS JOIN date_bounds db
    WHERE s.`date` >= db.start_date
        AND s.`date` < DATE_ADD(db.end_date, INTERVAL 1 DAY)
    GROUP BY DATE(s.`date`)
)
SELECT
    ts.store_id,
    st.address,
    ts.sales_count AS total_store_sales_count,
    d.sale_day,
    COALESCE(ds.day_amount, 0) AS day_amount,
    ROUND(
        AVG(COALESCE(ds.day_amount, 0)) OVER (
            ORDER BY d.sale_day
            ROWS BETWEEN 6 PRECEDING AND CURRENT ROW
        ),
        2
    ) AS moving_avg_7_days
FROM days d
CROSS JOIN top_store ts
JOIN stores st
    ON st.store_id = ts.store_id
LEFT JOIN daily_sales ds
    ON ds.sale_day = d.sale_day
ORDER BY d.sale_day;
