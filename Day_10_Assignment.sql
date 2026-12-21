
-- =========================================================
-- SET 1: RETAIL PRICE CHANGE AUDIT
-- COMPLETE MYSQL ASSIGNMENT
-- =========================================================

-- 1. CREATE DATABASE

CREATE DATABASE RetailPriceAudit;

USE RetailPriceAudit;


-- =========================================================
-- 2. CREATE PRODUCT TABLE
-- =========================================================

CREATE TABLE products (
    product_id INT PRIMARY KEY AUTO_INCREMENT,
    product_name VARCHAR(100),
    cost_price DECIMAL(10,2) NOT NULL,
    product_price DECIMAL(10,2) NOT NULL
);


-- =========================================================
-- 3. INSERT SAMPLE PRODUCTS
-- =========================================================

INSERT INTO products
(product_name, cost_price, product_price)
VALUES
('Laptop', 35000, 45000),
('Mouse', 300, 500),
('Keyboard', 700, 1000),
('Monitor', 8000, 12000),
('Headphones', 1000, 1500);


-- Display products

SELECT * FROM products;


-- =========================================================
-- 4. CREATE PRICE AUDIT TABLE
-- =========================================================

CREATE TABLE price_audit (
    audit_id INT PRIMARY KEY AUTO_INCREMENT,
    product_id INT,
    old_price DECIMAL(10,2),
    new_price DECIMAL(10,2),
    changed_by VARCHAR(255),
    changed_at DATETIME DEFAULT CURRENT_TIMESTAMP,

    FOREIGN KEY (product_id)
    REFERENCES products(product_id)
);


-- =========================================================
-- 5. BEFORE UPDATE TRIGGER
-- REJECT PRICE BELOW COST
-- =========================================================

DELIMITER //

CREATE TRIGGER trg_check_product_price
BEFORE UPDATE ON products
FOR EACH ROW
BEGIN

    IF NEW.product_price < NEW.cost_price THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
        'Error: Product price cannot be below cost price';

    END IF;

END //

DELIMITER ;


-- =========================================================
-- 6. AFTER UPDATE TRIGGER
-- RECORD OLD PRICE, NEW PRICE, USER AND TIME
-- =========================================================

DELIMITER //

CREATE TRIGGER trg_price_change_audit
AFTER UPDATE ON products
FOR EACH ROW
BEGIN

    IF OLD.product_price <> NEW.product_price THEN

        INSERT INTO price_audit (
            product_id,
            old_price,
            new_price,
            changed_by,
            changed_at
        )

        VALUES (
            OLD.product_id,
            OLD.product_price,
            NEW.product_price,
            USER(),
            NOW()
        );

    END IF;

END //

DELIMITER ;


-- =========================================================
-- 7. TEST 1: SINGLE-ROW UPDATE
-- =========================================================

UPDATE products
SET product_price = 48000
WHERE product_id = 1;


-- Verify product price

SELECT * FROM products
WHERE product_id = 1;


-- Verify audit record

SELECT * FROM price_audit;


-- =========================================================
-- 8. TEST 2: MULTI-ROW UPDATE
-- =========================================================

UPDATE products
SET product_price = product_price + 100
WHERE product_id IN (2, 3, 4);


-- Verify updated products

SELECT * FROM products;


-- Verify audit history

SELECT * FROM price_audit;


-- =========================================================
-- 9. TEST 3: REJECT PRICE BELOW COST
-- =========================================================

UPDATE products
SET product_price = 30000
WHERE product_id = 1;


-- Expected error:
-- Error: Product price cannot be below cost price


-- Verify price remains unchanged

SELECT * FROM products
WHERE product_id = 1;


-- =========================================================
-- 10. TEST 4: MULTI-ROW UPDATE WITH INVALID PRICE
-- =========================================================

UPDATE products
SET product_price = 100
WHERE product_id IN (2, 3);


-- Expected:
-- The update is rejected because product 2 or 3
-- would have a selling price below its cost price.


-- Verify products

SELECT * FROM products;


-- Verify audit table

SELECT * FROM price_audit;


-- =========================================================
-- 11. DISPLAY AUDIT HISTORY WITH PRODUCT NAMES
-- =========================================================

SELECT
    a.audit_id,
    a.product_id,
    p.product_name,
    a.old_price,
    a.new_price,
    a.changed_by,
    a.changed_at
FROM price_audit a
JOIN products p
    ON a.product_id = p.product_id
ORDER BY a.audit_id;


-- =========================================================
-- 12. LIST ALL TRIGGERS IN THE DATABASE
-- USING INFORMATION_SCHEMA
-- =========================================================

SELECT
    TRIGGER_NAME,
    EVENT_MANIPULATION,
    EVENT_OBJECT_TABLE,
    ACTION_TIMING,
    ACTION_STATEMENT
FROM information_schema.TRIGGERS
WHERE TRIGGER_SCHEMA = 'RetailPriceAudit';


-- =========================================================
-- 13. SHOW TRIGGER DEFINITIONS
-- =========================================================

SHOW TRIGGERS FROM RetailPriceAudit;


-- =========================================================
-- 14. DISPLAY FINAL PRODUCT AND AUDIT DETAILS
-- =========================================================

SELECT * FROM products;

SELECT * FROM price_audit;


-- =========================================================
-- END OF RETAIL PRICE CHANGE AUDIT ASSIGNMENT
-- =========================================================
