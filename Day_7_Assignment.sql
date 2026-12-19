-- advanced_reports.sql
-- Logistics Shipment Analysis
-- MySQL 8.4 compatible
--
-- ASSUMED TABLE STRUCTURE
-- hubs(hub_id, hub_name, city)
-- carriers(carrier_id, carrier_name)
-- customers(customer_id, customer_name, city, country)
-- employees(employee_id, employee_name, supervisor_id, hub_id)
-- shipments(shipment_id, customer_id, carrier_id, origin_hub_id,
--           destination_hub_id, shipped_at, expected_delivery_date,
--           delivered_at, shipping_cost)
-- delivery_events(event_id, shipment_id, event_type, event_time)
--
-- Assumptions:
-- 1. A shipment is delayed when delivered_at is later than expected_delivery_date.
-- 2. Delay is measured in whole calendar days using DATEDIFF().
-- 3. "Shipped to every hub" means the customer has at least one shipment
--    whose destination_hub_id matches every row in hubs.
-- 4. Queries are written for MySQL 8.4.

USE logistics_db;

-- =========================================================
-- PART 1: TEN BUSINESS QUESTIONS USING JOINS
-- =========================================================

-- Q1. Show shipments delayed by more than two days, with carrier and customer.
-- Join choice: INNER JOIN because only shipments with matching carrier/customer
-- details are required.
SELECT
    s.shipment_id,
    c.customer_name,
    cr.carrier_name,
    s.expected_delivery_date,
    s.delivered_at,
    DATEDIFF(s.delivered_at, s.expected_delivery_date) AS delay_days
FROM shipments AS s
INNER JOIN carriers AS cr
    ON cr.carrier_id = s.carrier_id
INNER JOIN customers AS c
    ON c.customer_id = s.customer_id
WHERE s.delivered_at IS NOT NULL
  AND DATEDIFF(s.delivered_at, s.expected_delivery_date) > 2;


-- Q2. List every hub and the number of outbound shipments from each hub,
-- including hubs with zero outbound shipments.
-- Join choice: LEFT JOIN keeps every hub even when no shipment matches.
SELECT
    h.hub_id,
    h.hub_name,
    COUNT(s.shipment_id) AS outbound_shipment_count
FROM hubs AS h
LEFT JOIN shipments AS s
    ON s.origin_hub_id = h.hub_id
GROUP BY h.hub_id, h.hub_name
ORDER BY h.hub_id;


-- Q3. List all shipments and their destination hub names, including shipments
-- whose destination hub record is missing.
-- Join choice: LEFT JOIN keeps all shipments.
SELECT
    s.shipment_id,
    s.destination_hub_id,
    h.hub_name AS destination_hub
FROM shipments AS s
LEFT JOIN hubs AS h
    ON h.hub_id = s.destination_hub_id;


-- Q4. Show all hubs and any shipments arriving at them, including hubs
-- that have no incoming shipments.
-- Join choice: RIGHT JOIN keeps every row from the right-side hubs table.
SELECT
    h.hub_id,
    h.hub_name,
    s.shipment_id,
    s.shipped_at
FROM shipments AS s
RIGHT JOIN hubs AS h
    ON h.hub_id = s.destination_hub_id
ORDER BY h.hub_id, s.shipment_id;


-- Q5. Display each employee with their supervisor's name.
-- Join choice: SELF JOIN because employee and supervisor are rows in
-- the same employees table. LEFT JOIN also keeps employees without supervisors.
SELECT
    e.employee_id,
    e.employee_name,
    sup.employee_name AS supervisor_name
FROM employees AS e
LEFT JOIN employees AS sup
    ON sup.employee_id = e.supervisor_id;


-- Q6. Show each shipment with its origin hub, destination hub and carrier.
-- Join choice: INNER JOIN because the report requires matching records
-- for all three referenced entities.
SELECT
    s.shipment_id,
    origin.hub_name AS origin_hub,
    destination.hub_name AS destination_hub,
    cr.carrier_name
FROM shipments AS s
INNER JOIN hubs AS origin
    ON origin.hub_id = s.origin_hub_id
INNER JOIN hubs AS destination
    ON destination.hub_id = s.destination_hub_id
INNER JOIN carriers AS cr
    ON cr.carrier_id = s.carrier_id;


-- Q7. Find customers who have never created a shipment.
-- Join choice: LEFT JOIN plus IS NULL identifies customers with no match.
SELECT
    c.customer_id,
    c.customer_name
FROM customers AS c
LEFT JOIN shipments AS s
    ON s.customer_id = c.customer_id
WHERE s.shipment_id IS NULL;


-- Q8. Show delivery events with shipment and carrier details.
-- Join choice: INNER JOIN because only events linked to an existing shipment
-- and carrier are included.
SELECT
    de.event_id,
    de.event_type,
    de.event_time,
    s.shipment_id,
    cr.carrier_name
FROM delivery_events AS de
INNER JOIN shipments AS s
    ON s.shipment_id = de.shipment_id
INNER JOIN carriers AS cr
    ON cr.carrier_id = s.carrier_id;


-- Q9. List employees working at each hub, while retaining hubs with
-- no employees assigned.
-- Join choice: LEFT JOIN keeps all hubs.
SELECT
    h.hub_id,
    h.hub_name,
    e.employee_id,
    e.employee_name
FROM hubs AS h
LEFT JOIN employees AS e
    ON e.hub_id = h.hub_id
ORDER BY h.hub_id, e.employee_id;


-- Q10. Show pairs of different shipments sent by the same customer.
-- Join choice: SELF JOIN compares rows in shipments. The less-than condition
-- prevents duplicate mirrored pairs and a shipment matching itself.
SELECT
    s1.customer_id,
    s1.shipment_id AS shipment_one,
    s2.shipment_id AS shipment_two
FROM shipments AS s1
INNER JOIN shipments AS s2
    ON s1.customer_id = s2.customer_id
   AND s1.shipment_id < s2.shipment_id;


-- =========================================================
-- PART 2: IN, EXISTS, ANY AND ALL
-- =========================================================

-- Q11. Find customers who have shipped to every hub.
-- EXISTS checks whether a matching shipment exists for each hub.
-- NOT EXISTS ... NOT EXISTS is the relational "for every hub" pattern.
SELECT
    c.customer_id,
    c.customer_name
FROM customers AS c
WHERE NOT EXISTS (
    SELECT 1
    FROM hubs AS h
    WHERE NOT EXISTS (
        SELECT 1
        FROM shipments AS s
        WHERE s.customer_id = c.customer_id
          AND s.destination_hub_id = h.hub_id
    )
);


-- Q12. Find customers who have shipped to at least one hub in the selected
-- group of hubs. Replace the IDs with the hub IDs relevant to your data.
-- IN compares destination_hub_id with a subquery result.
SELECT DISTINCT
    c.customer_id,
    c.customer_name
FROM customers AS c
WHERE c.customer_id IN (
    SELECT s.customer_id
    FROM shipments AS s
    WHERE s.destination_hub_id IN (1, 2, 3)
);


-- Q13. Find carriers whose average delivery delay is greater than the
-- overall average delivery delay across all delivered shipments.
-- The inner query calculates the overall average delay in days.
SELECT
    cr.carrier_id,
    cr.carrier_name,
    AVG(DATEDIFF(s.delivered_at, s.expected_delivery_date)) AS avg_delay_days
FROM carriers AS cr
INNER JOIN shipments AS s
    ON s.carrier_id = cr.carrier_id
WHERE s.delivered_at IS NOT NULL
GROUP BY cr.carrier_id, cr.carrier_name
HAVING AVG(DATEDIFF(s.delivered_at, s.expected_delivery_date)) >
       (
           SELECT AVG(DATEDIFF(delivered_at, expected_delivery_date))
           FROM shipments
           WHERE delivered_at IS NOT NULL
       );


-- Q14. Find shipments whose shipping cost is greater than ANY shipment
-- cost from the same origin hub. This returns shipments costing more than
-- at least one other shipment from that hub.
SELECT
    s.shipment_id,
    s.origin_hub_id,
    s.shipping_cost
FROM shipments AS s
WHERE s.shipping_cost > ANY (
    SELECT s2.shipping_cost
    FROM shipments AS s2
    WHERE s2.origin_hub_id = s.origin_hub_id
      AND s2.shipment_id <> s.shipment_id
);


-- Q15. Find shipments whose shipping cost is greater than ALL shipment
-- costs from the same origin hub. This identifies the most expensive
-- shipment(s) per hub. (Ties are retained.)
SELECT
    s.shipment_id,
    s.origin_hub_id,
    s.shipping_cost
FROM shipments AS s
WHERE s.shipping_cost >= ALL (
    SELECT s2.shipping_cost
    FROM shipments AS s2
    WHERE s2.origin_hub_id = s.origin_hub_id
      AND s2.shipment_id <> s.shipment_id
);


-- =========================================================
-- PART 3: REWRITE TWO SUBQUERIES AS JOINS
-- =========================================================

-- Q16A. Subquery version: customers who have at least one shipment.
SELECT
    c.customer_id,
    c.customer_name
FROM customers AS c
WHERE c.customer_id IN (
    SELECT s.customer_id
    FROM shipments AS s
);


-- Q16B. JOIN version of Q16A.
-- DISTINCT avoids repeating a customer who has multiple shipments.
SELECT DISTINCT
    c.customer_id,
    c.customer_name
FROM customers AS c
INNER JOIN shipments AS s
    ON s.customer_id = c.customer_id;


-- Q17A. Subquery version: shipments whose carrier is based on the
-- carrier_id stored in the carrier table and has a matching carrier record.
SELECT
    s.shipment_id,
    s.carrier_id,
    s.shipping_cost
FROM shipments AS s
WHERE s.carrier_id IN (
    SELECT cr.carrier_id
    FROM carriers AS cr
    WHERE cr.carrier_name LIKE 'A%'
);


-- Q17B. JOIN version of Q17A.
SELECT
    s.shipment_id,
    s.carrier_id,
    s.shipping_cost
FROM shipments AS s
INNER JOIN carriers AS cr
    ON cr.carrier_id = s.carrier_id
WHERE cr.carrier_name LIKE 'A%';


-- =========================================================
-- PART 4: NESTED SUBQUERY
-- =========================================================

-- Q18. Return the second-highest distinct shipping cost per hub.
-- The nested subquery counts distinct costs greater than the current cost.
-- A row is second-highest when exactly one distinct cost is higher.
SELECT
    h.hub_id,
    h.hub_name,
    s.shipping_cost AS second_highest_shipping_cost
FROM hubs AS h
INNER JOIN shipments AS s
    ON s.origin_hub_id = h.hub_id
WHERE 1 = (
    SELECT COUNT(DISTINCT s2.shipping_cost)
    FROM shipments AS s2
    WHERE s2.origin_hub_id = s.origin_hub_id
      AND s2.shipping_cost > s.shipping_cost
)
ORDER BY h.hub_id;


-- =========================================================
-- PART 5: OPTIONAL PERFORMANCE CHECKS
-- =========================================================

-- Compare Q16A with Q16B and Q17A with Q17B using EXPLAIN.
-- Run each EXPLAIN separately and compare the execution plans.
EXPLAIN
SELECT c.customer_id, c.customer_name
FROM customers AS c
WHERE c.customer_id IN (
    SELECT s.customer_id
    FROM shipments AS s
);

EXPLAIN
SELECT DISTINCT c.customer_id, c.customer_name
FROM customers AS c
INNER JOIN shipments AS s
    ON s.customer_id = c.customer_id;

-- Suggested indexes (create only if equivalent indexes do not already exist):
-- CREATE INDEX idx_shipments_customer ON shipments(customer_id);
-- CREATE INDEX idx_shipments_carrier ON shipments(carrier_id);
-- CREATE INDEX idx_shipments_origin_hub ON shipments(origin_hub_id);
-- CREATE INDEX idx_shipments_destination_hub ON shipments(destination_hub_id);
-- CREATE INDEX idx_shipments_expected_delivered
--     ON shipments(expected_delivery_date, delivered_at);
