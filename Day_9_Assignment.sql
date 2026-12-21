
-- =====================================================
-- SET 1: RETAIL ORDER FULFILMENT
-- COMPLETE MYSQL ASSIGNMENT
-- =====================================================

-- 1. DATABASE CREATION
CREATE DATABASE RetailDB;
USE RetailDB;


-- =====================================================
-- 2. TABLE CREATION
-- =====================================================

CREATE TABLE products (
    product_id INT PRIMARY KEY AUTO_INCREMENT,
    product_name VARCHAR(100),
    cost_price DECIMAL(10,2),
    selling_price DECIMAL(10,2),
    supplier_id INT,
    quantity_in_stock INT,
    reorder_level INT
) ENGINE=InnoDB;

CREATE TABLE orders (
    order_id INT PRIMARY KEY AUTO_INCREMENT,
    customer_id INT,
    order_date DATETIME DEFAULT CURRENT_TIMESTAMP,
    status VARCHAR(30) DEFAULT 'Pending'
) ENGINE=InnoDB;

CREATE TABLE order_items (
    order_item_id INT PRIMARY KEY AUTO_INCREMENT,
    order_id INT,
    product_id INT,
    quantity INT,
    unit_price DECIMAL(10,2),
    FOREIGN KEY (order_id) REFERENCES orders(order_id),
    FOREIGN KEY (product_id) REFERENCES products(product_id)
) ENGINE=InnoDB;

CREATE TABLE order_followups (
    followup_id INT PRIMARY KEY AUTO_INCREMENT,
    order_id INT,
    followup_date DATETIME DEFAULT CURRENT_TIMESTAMP,
    remarks VARCHAR(255),
    FOREIGN KEY (order_id) REFERENCES orders(order_id),
    UNIQUE (order_id)
) ENGINE=InnoDB;


-- =====================================================
-- 3. INSERT SAMPLE PRODUCTS
-- =====================================================

INSERT INTO products
(product_name, cost_price, selling_price,
 supplier_id, quantity_in_stock, reorder_level)
VALUES
('Laptop', 35000, 45000, 101, 10, 5),
('Mouse', 300, 500, 102, 4, 10),
('Keyboard', 700, 1000, 103, 20, 5),
('Monitor', 8000, 12000, 104, 3, 5),
('Headphones', 1000, 1500, 105, 15, 5);


-- =====================================================
-- 4. VIEW: vw_order_summary
-- HIDE COST PRICE AND SUPPLIER COLUMNS
-- =====================================================

CREATE VIEW vw_order_summary AS
SELECT
    o.order_id,
    o.customer_id,
    o.order_date,
    o.status,
    oi.product_id,
    p.product_name,
    oi.quantity,
    oi.unit_price,
    (oi.quantity * oi.unit_price) AS total_amount
FROM orders o
JOIN order_items oi
    ON o.order_id = oi.order_id
JOIN products p
    ON oi.product_id = p.product_id;

SELECT * FROM vw_order_summary;


-- =====================================================
-- 5. VIEW: vw_low_stock
-- =====================================================

CREATE VIEW vw_low_stock AS
SELECT
    product_id,
    product_name,
    quantity_in_stock,
    reorder_level
FROM products
WHERE quantity_in_stock <= reorder_level;

SELECT * FROM vw_low_stock;


-- =====================================================
-- 6. UPDATABLE VIEW WITH CHECK OPTION
-- =====================================================

CREATE VIEW vw_available_products AS
SELECT
    product_id,
    product_name,
    selling_price,
    quantity_in_stock
FROM products
WHERE quantity_in_stock > 0
WITH CHECK OPTION;

-- Successful update
UPDATE vw_available_products
SET quantity_in_stock = 15
WHERE product_id = 1;

-- This update should fail because stock cannot be zero
UPDATE vw_available_products
SET quantity_in_stock = 0
WHERE product_id = 1;


-- =====================================================
-- 7. STORED PROCEDURE: sp_place_order
-- IN PARAMETERS, OUT PARAMETER, TRANSACTION,
-- STOCK VALIDATION AND ROLLBACK HANDLER
-- =====================================================

DELIMITER //

CREATE PROCEDURE sp_place_order(
    IN p_customer_id INT,
    IN p_items JSON,
    OUT p_order_id INT
)
BEGIN
    DECLARE v_item_count INT DEFAULT 0;
    DECLARE v_updated_count INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET p_order_id = NULL;
        RESIGNAL;
    END;

    START TRANSACTION;

    -- Validate customer
    IF p_customer_id IS NULL OR p_customer_id <= 0 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Invalid customer ID';
    END IF;

    -- Validate JSON input
    IF p_items IS NULL
       OR JSON_TYPE(p_items) <> 'ARRAY'
       OR JSON_LENGTH(p_items) = 0 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Order items cannot be empty';
    END IF;

    -- Validate product IDs and quantities
    IF EXISTS (
        SELECT 1
        FROM JSON_TABLE(
            p_items,
            '$[*]' COLUMNS (
                product_id INT PATH '$.product_id',
                quantity INT PATH '$.quantity'
            )
        ) AS j
        WHERE j.product_id IS NULL
           OR j.quantity IS NULL
           OR j.quantity <= 0
    ) THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Invalid product ID or quantity';
    END IF;

    -- Validate product existence
    IF EXISTS (
        SELECT 1
        FROM JSON_TABLE(
            p_items,
            '$[*]' COLUMNS (
                product_id INT PATH '$.product_id'
            )
        ) AS j
        LEFT JOIN products p
            ON j.product_id = p.product_id
        WHERE p.product_id IS NULL
    ) THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Product does not exist';
    END IF;

    -- Count distinct products
    SELECT COUNT(*)
    INTO v_item_count
    FROM (
        SELECT product_id
        FROM JSON_TABLE(
            p_items,
            '$[*]' COLUMNS (
                product_id INT PATH '$.product_id'
            )
        ) AS j
        GROUP BY product_id
    ) AS x;

    -- Insert order
    INSERT INTO orders(customer_id, status)
    VALUES(p_customer_id, 'Pending');

    SET p_order_id = LAST_INSERT_ID();

    -- Update stock
    UPDATE products p
    JOIN (
        SELECT
            product_id,
            SUM(quantity) AS total_quantity
        FROM JSON_TABLE(
            p_items,
            '$[*]' COLUMNS (
                product_id INT PATH '$.product_id',
                quantity INT PATH '$.quantity'
            )
        ) AS j
        GROUP BY product_id
    ) AS x
    ON p.product_id = x.product_id

    SET p.quantity_in_stock =
        p.quantity_in_stock - x.total_quantity

    WHERE p.quantity_in_stock >= x.total_quantity;

    SET v_updated_count = ROW_COUNT();

    -- Validate stock availability
    IF v_updated_count <> v_item_count THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Insufficient stock';
    END IF;

    -- Insert order items
    INSERT INTO order_items(
        order_id,
        product_id,
        quantity,
        unit_price
    )
    SELECT
        p_order_id,
        j.product_id,
        SUM(j.quantity),
        p.selling_price
    FROM JSON_TABLE(
        p_items,
        '$[*]' COLUMNS (
            product_id INT PATH '$.product_id',
            quantity INT PATH '$.quantity'
        )
    ) AS j
    JOIN products p
        ON j.product_id = p.product_id
    GROUP BY j.product_id, p.selling_price;

    COMMIT;

END //

DELIMITER ;


-- =====================================================
-- 8. EXECUTE sp_place_order
-- =====================================================

SET @order_number = NULL;

CALL sp_place_order(
    101,
    '[{"product_id":1,"quantity":2},
      {"product_id":3,"quantity":1}]',
    @order_number
);

SELECT @order_number AS Generated_Order_Number;


-- =====================================================
-- 9. TEST INSUFFICIENT STOCK
-- =====================================================

SET @order_number = NULL;

CALL sp_place_order(
    102,
    '[{"product_id":2,"quantity":100}]',
    @order_number
);


-- =====================================================
-- 10. STORED FUNCTION: fn_order_total_with_tax
-- =====================================================

DELIMITER //

CREATE FUNCTION fn_order_total_with_tax(
    p_order_id INT
)
RETURNS DECIMAL(12,2)
READS SQL DATA
BEGIN
    DECLARE v_total DECIMAL(12,2) DEFAULT 0;

    SELECT COALESCE(SUM(quantity * unit_price), 0)
    INTO v_total
    FROM order_items
    WHERE order_id = p_order_id;

    RETURN v_total * 1.10;
END //

DELIMITER ;


-- =====================================================
-- 11. USE FUNCTION INSIDE SELECT
-- =====================================================

SELECT
    order_id,
    fn_order_total_with_tax(order_id) AS Total_With_Tax
FROM orders;


-- =====================================================
-- 12. SIGNAL SQLSTATE '45000'
-- BUSINESS ERROR HANDLING
-- =====================================================

DELIMITER //

CREATE PROCEDURE sp_validate_customer(
    IN p_customer_id INT
)
BEGIN
    IF p_customer_id IS NULL OR p_customer_id <= 0 THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Business Error: Invalid Customer ID';

    END IF;

    SELECT 'Customer ID is valid' AS Message;
END //

DELIMITER ;


-- Test valid customer
CALL sp_validate_customer(101);

-- Test invalid customer
CALL sp_validate_customer(-1);


-- =====================================================
-- 13. CURSOR PROCEDURE
-- FIND ORDERS PENDING FOR MORE THAN 3 DAYS
-- =====================================================

DELIMITER //

CREATE PROCEDURE sp_pending_order_followup()
BEGIN
    DECLARE v_order_id INT;
    DECLARE v_finished INT DEFAULT 0;

    DECLARE order_cursor CURSOR FOR
        SELECT order_id
        FROM orders
        WHERE status = 'Pending'
        AND order_date < NOW() - INTERVAL 3 DAY;

    DECLARE CONTINUE HANDLER FOR NOT FOUND
        SET v_finished = 1;

    START TRANSACTION;

    OPEN order_cursor;

    read_loop: LOOP

        FETCH order_cursor INTO v_order_id;

        IF v_finished = 1 THEN
            LEAVE read_loop;
        END IF;

        INSERT INTO order_followups(
            order_id,
            remarks
        )
        VALUES(
            v_order_id,
            'Follow-up required: Order pending for more than 3 days'
        )
        ON DUPLICATE KEY UPDATE
            remarks = VALUES(remarks);

    END LOOP;

    CLOSE order_cursor;

    COMMIT;

END //

DELIMITER ;


-- =====================================================
-- 14. EXECUTE CURSOR PROCEDURE
-- =====================================================

CALL sp_pending_order_followup();

SELECT * FROM order_followups;


-- =====================================================
-- 15. SET-BASED ALTERNATIVE TO CURSOR
-- =====================================================

INSERT INTO order_followups(
    order_id,
    remarks
)
SELECT
    order_id,
    'Follow-up required: Order pending for more than 3 days'
FROM orders
WHERE status = 'Pending'
AND order_date < NOW() - INTERVAL 3 DAY
ON DUPLICATE KEY UPDATE
    remarks = VALUES(remarks);


-- =====================================================
-- 16. INSERT SAMPLE OLD ORDERS FOR CURSOR TESTING
-- =====================================================

INSERT INTO orders(
    customer_id,
    order_date,
    status
)
VALUES
(201, NOW() - INTERVAL 5 DAY, 'Pending'),
(202, NOW() - INTERVAL 4 DAY, 'Pending'),
(203, NOW() - INTERVAL 1 DAY, 'Pending'),
(204, NOW() - INTERVAL 6 DAY, 'Shipped');


-- Execute cursor again
CALL sp_pending_order_followup();


-- Verify follow-up records
SELECT
    o.order_id,
    o.customer_id,
    o.status,
    o.order_date,
    f.remarks
FROM orders o
LEFT JOIN order_followups f
    ON o.order_id = f.order_id;


-- =====================================================
-- 17. FINAL VERIFICATION
-- =====================================================

SELECT * FROM products;

SELECT * FROM orders;

SELECT * FROM order_items;

SELECT * FROM order_followups;

SELECT * FROM vw_order_summary;

SELECT * FROM vw_low_stock;

SELECT * FROM vw_available_products;

SHOW PROCEDURE STATUS
WHERE Db = 'RetailDB';

SHOW FUNCTION STATUS
WHERE Db = 'RetailDB';


-- =====================================================
-- END OF RETAIL ORDER FULFILMENT ASSIGNMENT
-- =====================================================
