USE otus_mysql_window_functions;

SELECT
    (SELECT COUNT(*) FROM stores) AS stores_count,
    (SELECT COUNT(*) FROM sales) AS sales_count,
    (SELECT MIN(`date`) FROM sales) AS first_sale_at,
    (SELECT MAX(`date`) FROM sales) AS last_sale_at;

SELECT
    s.store_id,
    st.address,
    COUNT(*) AS sales_count,
    ROUND(COUNT(*) * 100 / SUM(COUNT(*)) OVER (), 2) AS sales_percent
FROM sales s
JOIN stores st
    ON st.store_id = s.store_id
GROUP BY s.store_id, st.address
ORDER BY sales_count DESC, s.store_id;
