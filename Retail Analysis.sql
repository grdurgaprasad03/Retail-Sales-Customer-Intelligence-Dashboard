CREATE DATABASE IF NOT EXISTS retail_analytics;
USE retail_analytics;

CREATE TABLE staging_transactions (
    invoice_no   VARCHAR(50),
    stock_code   VARCHAR(50),
    description  VARCHAR(255),
    quantity     VARCHAR(50),
    invoice_date VARCHAR(50),
    price        VARCHAR(50),
    customer_id  VARCHAR(50),
    country      VARCHAR(100)
);

LOAD DATA INFILE 'C:/ProgramData/MySQL/MySQL Server 8.0/Uploads/OnlineRetail.csv'
INTO TABLE staging_transactions
CHARACTER SET latin1
FIELDS TERMINATED BY ','
ENCLOSED BY '"'
LINES TERMINATED BY '\r\n'
IGNORE 1 ROWS
(invoice_no,
 stock_code,
 description,
 quantity,
 invoice_date,
 price,
 customer_id,
 country);

SELECT COUNT(*) AS total_rows FROM staging_transactions;

SELECT * FROM staging_transactions LIMIT 5;

CREATE TABLE customers (
    customer_id INT PRIMARY KEY,
    country VARCHAR(100),
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE products (
    product_id INT AUTO_INCREMENT PRIMARY KEY,
    stock_code VARCHAR(50) UNIQUE,
    description VARCHAR(255),
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE orders (
    order_id INT AUTO_INCREMENT PRIMARY KEY,
    invoice_no VARCHAR(50),
    customer_id INT,
    invoice_date DATETIME,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,

    FOREIGN KEY (customer_id)
    REFERENCES customers(customer_id)
);

CREATE TABLE order_items (
    order_item_id INT AUTO_INCREMENT PRIMARY KEY,
    order_id INT,
    product_id INT,
    quantity INT,
    price DECIMAL(10,2),
    FOREIGN KEY (order_id)
    REFERENCES orders(order_id),
    FOREIGN KEY (product_id)
    REFERENCES products(product_id)
);


CREATE VIEW clean_transactions AS
SELECT
    TRIM(invoice_no)                                   AS invoice_no,
    TRIM(stock_code)                                   AS stock_code,
    TRIM(description)                                  AS description,
    CAST(quantity AS SIGNED)                           AS quantity,
    CAST(price AS DECIMAL(10,2))                       AS price,
    CAST(NULLIF(TRIM(customer_id), '') AS UNSIGNED)    AS customer_id,
    STR_TO_DATE(invoice_date, '%m/%d/%Y %H:%i')        AS invoice_date,
    TRIM(country)                                      AS country
FROM staging_transactions
WHERE stock_code IS NOT NULL
  AND TRIM(stock_code) != ''
  AND quantity REGEXP '^-?[0-9]+$'
  AND price REGEXP '^[0-9]+(\\.[0-9]+)?$';
    
    
SELECT * FROM clean_transactions LIMIT 5;


INSERT INTO customers (customer_id, country)
SELECT
    customer_id,
    MAX(country)
FROM clean_transactions
WHERE customer_id IS NOT NULL
GROUP BY customer_id;

INSERT INTO products (stock_code, description)
SELECT
    stock_code,
    MAX(description)
FROM clean_transactions
WHERE stock_code IS NOT NULL
GROUP BY stock_code;

INSERT INTO orders (
    invoice_no,
    customer_id,
    invoice_date
)
SELECT
    invoice_no,
    MAX(customer_id),
    MAX(invoice_date)
FROM clean_transactions
WHERE customer_id IS NOT NULL
GROUP BY invoice_no;

INSERT IGNORE INTO order_items (
    order_id,
    product_id,
    quantity,
    price
)
SELECT
    o.order_id,
    p.product_id,
    ct.quantity,
    ct.price
FROM clean_transactions ct
JOIN products p
    ON ct.stock_code = p.stock_code
JOIN orders o
    ON ct.invoice_no = o.invoice_no;
    CREATE INDEX idx_orders_customer_id
ON orders(customer_id);


CREATE INDEX idx_orders_invoice_date
ON orders(invoice_date);

CREATE INDEX idx_orders_invoice_no
ON orders(invoice_no);

CREATE INDEX idx_order_items_product_id
ON order_items(product_id);

CREATE INDEX idx_order_items_order_id
ON order_items(order_id);


SELECT COUNT(*) AS customers_count
FROM customers;

SELECT COUNT(*) AS products_count
FROM products;

SELECT COUNT(*) AS orders_count
FROM orders;

SELECT COUNT(*) AS order_items_count
FROM order_items;

SELECT 
    ROUND(SUM(quantity * price), 2) AS total_revenue
FROM order_items;

SELECT 
    ROUND(SUM(oi.quantity * oi.price) / COUNT(DISTINCT o.order_id), 2)
    AS avg_order_value
FROM orders o
JOIN order_items oi
ON o.order_id = oi.order_id;

SELECT
    DATE_FORMAT(o.invoice_date, '%Y-%m') AS month,
    ROUND(SUM(oi.quantity * oi.price), 2) AS revenue
FROM orders o
JOIN order_items oi
ON o.order_id = oi.order_id
GROUP BY month
ORDER BY month;

SELECT
    p.description,
    SUM(oi.quantity) AS total_quantity_sold
FROM order_items oi
JOIN products p
ON oi.product_id = p.product_id
GROUP BY p.description
ORDER BY total_quantity_sold DESC
LIMIT 10;

SELECT
    c.customer_id,
    ROUND(SUM(oi.quantity * oi.price), 2) AS total_spent,
    RANK() OVER (
        ORDER BY SUM(oi.quantity * oi.price) DESC
    ) AS customer_rank
FROM customers c
JOIN orders o
ON c.customer_id = o.customer_id
JOIN order_items oi
ON o.order_id = oi.order_id
GROUP BY c.customer_id;

SELECT
    DATE(o.invoice_date) AS order_date,
    ROUND(SUM(oi.quantity * oi.price), 2) AS daily_revenue,
    ROUND(
        SUM(SUM(oi.quantity * oi.price))
        OVER (ORDER BY DATE(o.invoice_date)),
        2
    ) AS running_revenue
FROM orders o
JOIN order_items oi
ON o.order_id = oi.order_id
GROUP BY DATE(o.invoice_date)
ORDER BY order_date;

SELECT
    c.customer_id,
    DATEDIFF(
        MAX(o.invoice_date),
        MIN(o.invoice_date)
    ) AS recency,
    COUNT(DISTINCT o.order_id) AS frequency,
    ROUND(SUM(oi.quantity * oi.price), 2) AS monetary
FROM customers c
JOIN orders o
ON c.customer_id = o.customer_id
JOIN order_items oi
ON o.order_id = oi.order_id
GROUP BY c.customer_id
ORDER BY monetary DESC;

