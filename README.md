# mysql-cte-and-analytics-functions

Домашнее задание по оконным функциям в MySQL. В проекте поднимается MySQL,
создаются таблицы `stores` и `sales`, затем хранимая процедура генерирует 10
магазинов и 100000 продаж за последние 2 года. Продажи распределены
неравномерно: магазин `store_id = 1` случайно получает от 70% до 75% продаж, а
остаток случайно распределяется между остальными магазинами.

## Этап 1. Запуск стенда

```sh
docker compose up -d
```

Проверка статуса контейнера:

```sh
docker compose ps
```

Подключение внутри контейнера:

```sh
docker compose exec mysql mysql --default-character-set=utf8mb4 -u otus -p otus_mysql_window_functions
```

Параметры для подключения с хоста:

```text
host: 127.0.0.1
port: 3306
database: otus_mysql_window_functions
user: otus
password: otus_password
```

Если volume уже был создан раньше и нужно заново применить схему с генерацией,
проще пересоздать стенд:

```sh
docker compose down -v
docker compose up -d
```

## Этап 2. Схема и генерация данных

В файле `docker/mysql/init/01_schema.sql` создаются две таблицы из задания:
`stores` и `sales`. Поле даты называется ``date``, как в условии, поэтому в
запросах оно обернуто в обратные кавычки.

Дополнительно созданы индексы:

- `ix_sales_store_date` по `(store_id, date)` - помогает запросам, где продажи
  выбираются по магазину и периоду;
- `ix_sales_date` по `date` - помогает фильтровать продажи по датам.

В файле `docker/mysql/init/02_generate_sales.sql` создана процедура
`generate_sales_data()`. Она:

1. очищает таблицы;
2. вставляет 10 магазинов с явными `store_id` от `1` до `10`;
3. генерирует 100000 продаж через рекурсивные CTE;
4. случайно выбирает для магазина `1` от 70000 до 75000 продаж;
5. оставшиеся продажи случайно распределяет между магазинами `2`-`10`;
6. проставляет дату в диапазоне последних двух лет;
7. генерирует сумму продажи от 50 до 10000.

Внутри процедуры явно открывается транзакция через `START TRANSACTION`. Если при
генерации возникает ошибка, обработчик делает `ROLLBACK` и пробрасывает ошибку
дальше через `RESIGNAL`. Это важно, потому что хранимая процедура в MySQL сама
по себе не означает одну транзакцию: при включенном `autocommit` отдельные
DML-операции фиксируются отдельно.

В `compose.yaml` для MySQL передана настройка
`--cte-max-recursion-depth=100000`. Она нужна, чтобы рекурсивный CTE мог
сгенерировать 100000 строк одним понятным диапазоном `0..99999`.

Проверка количества строк и распределения продаж:

```mysql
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
```

![Проверка сгенерированных данных](snapshots/01-check-generated-data.png)

## Этап 3. Нарастающий итог продаж по месяцам

Запрос лежит в `sql/02_cumulative_monthly_sales.sql`.

Сначала CTE `month_bounds` находит первый и последний месяц в продажах.
Рекурсивный CTE `months` строит календарь месяцев между этими датами. Это нужно,
чтобы не терять месяцы без продаж: они будут показаны с суммой `0`, а
нарастающий итог просто перенесется дальше.

Затем CTE `monthly_sales` считает сумму продаж по магазину и месяцу. В финальном
запросе магазины соединяются с календарем месяцев, а оконная функция
`SUM(...) OVER (...)` считает накопленную сумму внутри каждого магазина.

```mysql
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
```

![Нарастающий итог продаж по месяцам](snapshots/02-cumulative-monthly-sales.png)

## Этап 4. 7-дневное скользящее среднее

Запрос лежит в `sql/03_top_store_7_day_moving_average.sql`.

Под "самым плодовитым магазином" здесь считается магазин с максимальным
количеством продаж, а не с максимальной суммой продаж. Для сгенерированных
данных это магазин `1`.

Под "последним месяцем" взяты последние 30 календарных дней, включая текущий
день. CTE `days` строит полный календарь этих дней. Это важно для скользящего
среднего: если в какой-то день продаж нет, день все равно участвует в расчете с
суммой `0`.

Оконная функция:

```mysql
AVG(COALESCE(ds.day_amount, 0)) OVER (
    ORDER BY d.sale_day
    ROWS BETWEEN 6 PRECEDING AND CURRENT ROW
)
```

берет текущий день и шесть предыдущих строк календаря. Для первых шести дней
окно короче, потому что перед ними еще нет полного набора из семи дней.

```mysql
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
```

![7-дневное скользящее среднее](snapshots/03-top-store-7-day-moving-average.png)

## Граничные случаи

Для нарастающего итога учтено:

- месяцы без продаж не пропадают из результата, потому что строится календарь
  месяцев и используется `LEFT JOIN`;
- сумма в пустом месяце заменяется на `0` через `COALESCE`;
- накопление идет отдельно по каждому магазину через `PARTITION BY st.store_id`;
- месяцы упорядочены по настоящей дате `month_start`, а не по строковому
  названию месяца;
- если продаж в таблице нет совсем, CTE `months` не создаст строк и запрос
  вернет пустой результат без ошибочного накопления.

Для скользящего среднего учтено:

- дни без продаж не пропадают, потому что строится календарь последних 30 дней;
- сумма в день без продаж заменяется на `0`, чтобы среднее не завышалось;
- первые шесть дней считаются по фактическому доступному окну, а не требуют
  искусственных дат до начала периода;
- граница конца периода задана как `< end_date + INTERVAL 1 DAY`, поэтому
  продажи текущего дня попадают полностью;
- при равенстве количества продаж у нескольких магазинов выбирается магазин с
  меньшим `store_id`, чтобы результат был детерминированным.
