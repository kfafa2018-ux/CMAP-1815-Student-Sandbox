/* Kimberley Bennett
    CMAP 1815
    Unit 5 
    Safe DML, Transaction Integrity & Staging Lab Assignment*/


--Reference url: https://neon.com/postgresql/tutorial/insert

/*Task 1: Explicit Multi-Row Product Ingestion
Procurement has secured three new inventory items that must be inserted into the products table.

Requirements:
Write an INSERT INTO statement with an explicit column list:
product_name, category, retail_price, wholesale_cost, stock_quantity, is_discontinued.
Insert the following 3 records in a single batch statement:
'Ergonomic High-Back Mesh Chair', 'Furniture', 249.99, 115.00, 25, FALSE
'USB-C 10-in-1 Dual 4K Dock', 'Technology', 129.99, 58.00, 60, FALSE
'Heavy-Duty Cable Conduit (25ft)', 'Office Supplies', 34.50, 12.00, 150, FALSE
Include a RETURNING product_id, product_name, retail_price clause to verify the auto-generated primary keys.*/

--The PostgreSQL INSERT statement allows you to insert a new row into a table.
--Following the referenced we begin this with an INSERT INTO statement with an explicit column list indicated with the 
--column names in parenthesis after the table name.
INSERT INTO products (product_name, category, retail_price, wholesale_cost, stock_quantity, is_discontinued)
--next we supply a list of comma-separated values in parentheses (value1, value2, ...) after the VALUES keyword.
-- The column and value lists must be in the same order.
VALUES --the records from the task are inserted in a single batch statement, separated by commas.
    ('Ergonomic High-Back Mesh Chair', 'Furniture', 249.99, 115.00, 25, FALSE),
    ('USB-C 10-in-1 Dual 4K Dock', 'Technology', 129.99, 58.00, 60, FALSE),
    ('Heavy-Duty Cable Conduit (25ft)', 'Office Supplies', 34.50, 12.00, 150, FALSE)
--The INSERT statement has an optional RETURNING clause that returns the information of the inserted row.
--If you want to return the entire inserted row, you use an asterisk (*) after the RETURNING keyword:
--below we return the product_id, product_name, and retail_price to verify the auto-generated primary keys.
RETURNING product_id, product_name, retail_price;


/*Task 2: Atomic Catalog Upsert (ON CONFLICT)
Vendor data feeds often include both new items and price/stock updates for existing items.

Requirements:
Write an INSERT statement targeting product_id = 2 (or a known product in your database):
product_name: 'Premium Ballpoint Gel Pen (12-Pack)'
retail_price: 18.99
stock_quantity: 200
Implement ON CONFLICT (product_id) DO UPDATE SET:
Update retail_price to EXCLUDED.retail_price.
Update stock_quantity to EXCLUDED.stock_quantity.
Use RETURNING * to display the resulting state of the row.*/

--the ON CONFLICT clause identifies the conflict target which 
--is usually a unique constraint (or a unique index). If the data that you insert violates the constraint, a conflict occurs.
--We begin with an INSERT statement targeting product_id = 2 and the values for product_name, retail_price, and stock_quantity.
INSERT INTO products (product_id, product_name, retail_price, stock_quantity)
--We set our values in the order of the columns specified in the INSERT statement.
VALUES (2, 'Premium Ballpoint Gel Pen (12-Pack)', 18.99, 200)
--The ON CONFLICT clause identifies the conflict target which is usually a unique constraint (or a unique index). 
--If the data that you insert violates the constraint, a conflict occurs.
--We specify the conflict target as product_id and use DO UPDATE SET to update the retail_price and stock_quantity
-- to the values from the EXCLUDED row.
ON CONFLICT (product_id)
--the DO UPDATE instructs PostgreSQL to update existing rows or do nothing
-- rather than aborting the entire operation when a conflict occurs.
--here we use the EXCLUDED keyword to refer to the row that would have been inserted had there been no conflict.
DO UPDATE SET 
    retail_price = EXCLUDED.retail_price,
    stock_quantity = EXCLUDED.stock_quantity
--Finally, we use RETURNING * to display the resulting state of the row after the upsert operation.
RETURNING *;



/*Task 3: Safe Compensation Adjustment with Pre-Validation
Corporate HR has authorized a 5% bonus adjustment for all active employees in the 'Operations' department earning less than $70,000.

Requirements:
Pre-Validation: Write a SELECT query that displays employee_id, first_name, last_name, department, and salary for this targeted group.
Safe Update: Write an UPDATE statement that increases their salary by 5% (rounded to 2 decimal places).
Use RETURNING employee_id, first_name, salary AS new_salary to audit the change.*/

--We begin with a pre-validation SELECT query to display employee_id, first_name, last_name, department,
-- and salary for the targeted group.
--pre-validation is when you check the data before making any changes to ensure that you are updating the correct records.
SELECT employee_id, first_name, last_name, department, salary
FROM employees
WHERE department = 'Operations'
  AND is_active = TRUE
  AND salary < 70000.00;

--Next, we write a safe UPDATE statement that increases their salary by 5% (rounded to 2 decimal places).
--The PostgreSQL UPDATE statement allows you to update data in one or more columns of one or more rows in a table.
UPDATE employees
--specify columns and their new values after SET keyword. 
--The columns that do not appear in the SET clause retain their original values.
SET salary = ROUND(salary * 1.05, 2)
--We use the same WHERE clause as in the pre-validation SELECT query to ensure that we are updating the correct records.
WHERE department = 'Operations'
  AND is_active = TRUE
  AND salary < 70000.00
--Finally, we use RETURNING employee_id, first_name, salary AS new_salary to audit the change and verify that the update was successful.
RETURNING employee_id, first_name, salary AS new_salary;


/*Task 4: Transaction Sandbox & Safe Rollback Verification
You must verify that an emergency purge routine works as expected without permanently destroying live data.

Requirements:
Start a transaction using BEGIN;.
Execute a DELETE targeting all discontinued products (is_discontinued = TRUE).
Run a SELECT COUNT(*) to verify the remaining count inside the transaction.
Immediately abort the transaction using ROLLBACK;.
Run a SELECT COUNT(*) outside the transaction to prove that all discontinued records were preserved.*/

--Checking the count of products before starting the transaction to have a baseline for comparison.
/*Note: I did this because when I ran the query it showed 43 rows BEFORE the Rollback and 42 AFTER the Rollback it might be because I have to hit run on connection when 
I run the queries  and the runs the entire lab all over again but shows the results separately so please just make note of why
I added this extra SELECT statement */
SELECT COUNT(*) AS total_products_before_transaction FROM products;


--We verify that an emergency purge routine works as expected without permanently destroying
-- live data by starting a transaction using BEGIN;
--To start an explicit transaction, we use the BEGIN statement. This marks the start of a transaction block.
BEGIN;
--Next, we execute a DELETE statement targeting all discontinued products (is_discontinued = TRUE).
--The DELETE statement removes one or more rows from a table based on a specified condition.
DELETE FROM products
WHERE is_discontinued = TRUE;   

--We run a SELECT COUNT(*) to verify the remaining count inside the transaction.
--The SELECT COUNT(*) statement counts the number of rows in the products table after the DELETE operation
SELECT COUNT(*) AS remaining_products FROM products;    

--Immediately abort the transaction using ROLLBACK;.
--The ROLLBACK statement undoes all changes made in the current transaction and ends the transaction block.
ROLLBACK;
/*note: if we had wanted to permanently delete the records, we would have used COMMIT instead of ROLLBACK*/

--Finally, we run a SELECT COUNT(*) outside the transaction to prove that all discontinued records were preserved.
SELECT COUNT(*) AS total_products_after_rollback FROM products;




/*Task 5: Staging & Data Scrubbing Pipeline (TEMP TABLE)
A third-party partner provides a raw batch feed with unformatted currency symbols and extra whitespace.

Requirements:
Create a CREATE TEMPORARY TABLE stage_partner_feed with:
raw_sku VARCHAR(50)
raw_item_name VARCHAR(100)
raw_price_str VARCHAR(50)
raw_qty_str VARCHAR(50)
Insert the following 3 dirty rows:
('PART-001', ' Industrial Label Maker ', ' $79.99 ', ' 45 ')
('PART-002', 'Label Tape Cartridge 3-Pack', '$19.50', '200')
('PART-ERR', 'Damaged Packaging Return', 'N/A', 'UNKNOWN')
Write a cleaning SELECT query that:
Trims whitespace from raw_item_name.
Removes $ and trims raw_price_str, casting it to NUMERIC(10,2).
Trims and casts raw_qty_str to INT.
Filters out non-numeric invalid rows using regex (raw_price_str ~ '^\s*\$?[0-9]+(\.[0-9]+)?\s*$').
Document with a comment how this cleaned staging data would be promoted into the live products table.*/

/*In PostgreSQL, a temporary table is a table that exists only during a database session. It is created 
and used within a single database session and is automatically dropped at the end of the session.*/

--In this task, we create a temporary table named stage_partner_feed to stage and clean the
-- raw data provided by a third-party partner.

CREATE TEMPORARY TABLE stage_partner_feed (
    --We define the columns of the temporary table with appropriate data types.
    -- VARCHAR(n) can store up to n characters.
    -- If you attempt to store a string that has more than n characters, PostgreSQL will issue an error.
    raw_sku VARCHAR(50),
    raw_item_name VARCHAR(100),
    raw_price_str VARCHAR(50),
    raw_qty_str VARCHAR(50)
);

--Next, we insert the provided dirty rows into the temporary table using an INSERT INTO statement.
--dirty rows mean that the data is not clean and may contain formatting issues, extra whitespace, or invalid values.
INSERT INTO stage_partner_feed (raw_sku, raw_item_name, raw_price_str, raw_qty_str)
VALUES
--the dirty data below will cause errors if not cleaned because they contain formatting issues such as extra whitespace or invalid characters.
    ('PART-001', ' Industrial Label Maker ', ' $79.99 ', '  45 '),
    ('PART-002', 'Label Tape Cartridge 3-Pack', '$19.50', '200'),
    ('PART-ERR', 'Damaged Packaging Return', 'N/A', 'UNKNOWN');

--We write a cleaning SELECT query to clean and filter the data in the temporary table.
SELECT 
    raw_sku,
    --trim means to remove any leading or trailing whitespace from the string.
    TRIM(raw_item_name) AS clean_item_name,
    --We remove the $ symbol from raw_price_str, trim any whitespace,
    -- and cast it to NUMERIC(10,2) for proper numeric representation.
    --CAST ADDS a new data type to a value, allowing you to convert between different data types.
    -- In this case, we are converting the cleaned price string to a numeric type with 10 digits total and 2 decimal places.
    --REPLACE function is used to replace all occurrences of a specified substring within a string with another substring.
    CAST(REPLACE(TRIM(raw_price_str), '$', '') AS NUMERIC(10,2)) AS clean_price,
    --We trim and cast raw_qty_str to INT.
    CAST(TRIM(raw_qty_str) AS INT) AS clean_qty
FROM stage_partner_feed
--We filter out non-numeric invalid rows using regex (raw_price_str ~ '^\s*\$?[0-9]+(\.[0-9]+)?\s*$').
WHERE raw_price_str ~ '^\s*\$?[0-9]+(\.[0-9]+)?\s*$';

/*The cleaned data can then be inserted into the live products table using an 
INSERT INTO ... SELECT statement and CAST to the appropriate data types.*/