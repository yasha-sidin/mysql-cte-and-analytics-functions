SET NAMES utf8mb4;

CREATE DATABASE IF NOT EXISTS otus_mysql_window_functions
    CHARACTER SET utf8mb4
    COLLATE utf8mb4_0900_ai_ci;

USE otus_mysql_window_functions;

SET FOREIGN_KEY_CHECKS = 0;
DROP TABLE IF EXISTS sales;
DROP TABLE IF EXISTS stores;
SET FOREIGN_KEY_CHECKS = 1;

CREATE TABLE stores (
    store_id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    address VARCHAR(50) NOT NULL
);

CREATE TABLE sales (
    sale_id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    store_id BIGINT UNSIGNED NOT NULL,
    `date` TIMESTAMP NOT NULL,
    sale_amount DECIMAL(10,2) NOT NULL,
    CONSTRAINT fk__sales__stores
        FOREIGN KEY (store_id)
        REFERENCES stores (store_id),
    CONSTRAINT chk__sales__sale_amount_positive
        CHECK (sale_amount > 0)
);

CREATE INDEX ix_sales_store_date
    ON sales (store_id, `date`);

CREATE INDEX ix_sales_date
    ON sales (`date`);
