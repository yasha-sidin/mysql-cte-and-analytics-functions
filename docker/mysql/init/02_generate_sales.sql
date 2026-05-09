SET NAMES utf8mb4;

USE otus_mysql_window_functions;

DROP PROCEDURE IF EXISTS generate_sales_data;

DELIMITER //

CREATE PROCEDURE generate_sales_data()
BEGIN
    DECLARE top_store_sales_count INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    SET top_store_sales_count = 70000 + FLOOR(RAND() * 5001);

    DELETE FROM sales;
    DELETE FROM stores;

    INSERT INTO stores
        (store_id, address)
    VALUES
        (1, 'Moscow, Tverskaya 1'),
        (2, 'Moscow, Arbat 10'),
        (3, 'Moscow, Lenina 15'),
        (4, 'Saint Petersburg, Nevsky 20'),
        (5, 'Kazan, Bauman 7'),
        (6, 'Novosibirsk, Krasny 11'),
        (7, 'Yekaterinburg, Mira 3'),
        (8, 'Nizhny Novgorod, Bolshaya 8'),
        (9, 'Samara, Polevaya 5'),
        (10, 'Rostov-on-Don, Sadovaya 12');

    INSERT INTO sales
        (sale_id, store_id, `date`, sale_amount)
    WITH RECURSIVE numbers AS (
        SELECT 0 AS n

        UNION ALL

        SELECT n + 1
        FROM numbers
        WHERE n < 99999
    )
    SELECT
        n + 1 AS sale_id,
        CASE
            WHEN n < top_store_sales_count THEN 1
            ELSE 2 + FLOOR(RAND() * 9)
            END AS store_id,
        TIMESTAMPADD(
            SECOND,
            -FLOOR(RAND() * 63072000),
            CURRENT_TIMESTAMP
        ) AS `date`,
        ROUND(50 + RAND() * 9950, 2) AS sale_amount
    FROM numbers
    ORDER BY n;

    COMMIT;
END//

DELIMITER ;

CALL generate_sales_data();
