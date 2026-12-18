-- SQLBook: Code
-- Kimberley Bennett
-- CMAP 1815
-- Module 6
-- Query Modularity, CTEs & Window Functions

/*Lab Overview
In this lab, you assume the role of Senior Analytics Engineer for Global Logistics & Supply. The business intelligence team requires advanced analytical reporting: refactoring legacy nested subqueries into modular pipelines, computing employee compensation variance without collapsing rows, identifying top performers per department, building a cumulative financial ledger, and implementing an automated record deduplication routine.

All work must be conducted in PostgreSQL 16.

Deliverables & Submission Guidelines
Create a script named lab6_submission.sql.
Follow standard SQL formatting: UPPERCASE keywords, snake_case aliases.
Every analytical calculation must be labeled with an informative column alias.
Test execution in psql:
psql -U postgres -d postgres -f lab6_submission.sql*/

-- Resource url: https://neon.com/postgresql/tutorial/cte

/*Task 1: Refactoring Legacy Nested Subqueries into Modular CTEs
A legacy report contains an unreadable nested subquery in the FROM clause:

SELECT * FROM (
    SELECT department, AVG(salary) AS avg_sal
    FROM employees
    WHERE is_active = TRUE
    GROUP BY department
) sub WHERE avg_sal > 65000.00;
Requirements:
Refactor this query into a Common Table Expression named active_dept_averages.
Include department, headcount (count of active staff), and avg_salary (rounded to 2 decimal places).
Filter in the main query for departments with avg_salary > 65000.00.
Sort by avg_salary in descending order.*/

/* Common Table Expressions (CTE) allows you to create a temporary result set within a query. A CTE helps 
you enhance the readability of a complex query by breaking it down into smaller and more reusable parts*/

WITH active_dept_averages AS (
    --a step is name AS ( query ) in the WITH list. Any other AS is just a nickname for a column or table.
    SELECT
    --selecting my columns and conducting the claculations necessary
        department,
        COUNT(*) AS headcount,
        ROUND(AVG(salary), 2) AS avg_salary
    FROM employees
    --The purpose of this inner filter is to remove inactive employees before grouping
    WHERE is_active = TRUE
    GROUP BY department
)
SELECT
    department,
    headcount,
    avg_salary--calling the calculation just done in the inner filter
FROM active_dept_averages--calling the CTE
WHERE avg_salary > 65000.00--the outer filter can now find the active employees with avg_salary > 65000.00 
ORDER BY avg_salary DESC;

--This is more readable, easier to debug, and easier to call the CTE later in the program rather than having to find, copy & paste 
--a subquery



/*Task 2: Individual Compensation Variance via Window Functions
Management needs to compare each employee's salary against their department's average, without collapsing the 50 employee records.

Requirements:
From employees, project employee_id, first_name, last_name, department, and salary.
Use AVG(salary) OVER(PARTITION BY department) to calculate dept_avg_salary rounded to 2 decimal places.
Calculate salary_variance: the employee's salary minus dept_avg_salary.
Calculate company_avg_salary using AVG(salary) OVER() across the entire table.
Order results by department alphabetically, and salary_variance descending.*/

/*Similar to an aggregate function, a window function operates on a set of rows.
 However, it does not reduce the number of rows returned by the query.
The term window describes the set of rows on which the window function operates.
 A window function returns values from the rows in a window.*/

--Creating the CTE
WITH dept_stats AS (
    SELECT
        employee_id,
        first_name,
        last_name,
        department,
        salary,
        --calculating the average salary inside the CTE
        --Any function followed by OVER is being used as a window function.
        ROUND(AVG(salary) OVER (PARTITION BY department), 2) AS dept_avg_salary,
        AVG(salary) OVER () AS company_avg_salary
    FROM employees
)
SELECT
    employee_id,
    first_name,
    last_name,
    department,
    salary,
    --pulling the calculation from the CTE to find salary variance
    dept_avg_salary,
    salary - dept_avg_salary AS salary_variance,
    company_avg_salary
FROM dept_stats
ORDER BY department ASC, salary_variance DESC;







/*Task 3: Top-N Departmental Earner Filter (CTE + Window Ranking)
HR wants to identify the top 2 highest earners in each department. If employees tie for a rank, no rank numbers should be skipped.

Requirements:
Write a CTE named ranked_department_salaries.
Use DENSE_RANK() OVER(PARTITION BY department ORDER BY salary DESC) to compute salary_rank.
In the outer query, filter for salary_rank <= 2.
Order by department and salary_rank.*/

--Creating the CTE first
WITH ranked_department_salaries AS(
    SELECT 
        employee_id,
        first_name,
        last_name,
        department,
        salary,
        ----Rank employees by salary within each department (ties share a rank, no numbers skipped) 
        DENSE_RANK() OVER(PARTITION BY department ORDER BY salary DESC) AS salary_rank
    FROM employees
)
SELECT *
--calling the CTE
FROM ranked_department_salaries
--filtering salary rank
WHERE salary_rank <= 2
ORDER BY department, salary_rank;

/*Task 4: Cumulative Financial Ledger (Running Totals)
Finance requires a daily cumulative revenue tracking report.

Requirements:
From orders, project order_id, order_date, and total_amount.
Calculate cumulative_revenue: running total of total_amount ordered by order_date and order_id.
Calculate running_order_count: running count of orders.
Calculate moving_avg_3_orders: 3-order moving average using ROWS BETWEEN 2 PRECEDING AND CURRENT ROW, rounded to 2 decimal places.
Order by order_date, order_id.*/

--No CTE needed: the window functions are independent and nothing filters or builds on their results,
-- so a single SELECT is clearer than adding an extra layer.
SELECT
    order_id,
    order_date,
    total_amount,
    -- cumulative_revenue: running total of total_amount, in order_date then order_id sequence
    SUM(total_amount) OVER (
        ORDER BY order_date, order_id
    ) AS cumulative_revenue,
    -- running_order_count: number of orders so far, in the same sequence
    COUNT(*) OVER (
        ORDER BY order_date, order_id
    ) AS running_order_count,
    -- moving_avg_3_orders: average of the current order and the 2 before it
    ROUND(
        AVG(total_amount) OVER (
            ORDER BY order_date, order_id
            ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
        ), 2
    ) AS moving_avg_3_orders
FROM orders
ORDER BY order_date, order_id;






/*Task 5: Golden Record Deduplication Pattern
Data pipelines often ingest multiple records per entity. Management needs a query that isolates each customer's single most recent order.

Requirements:
Write a CTE named ranked_customer_orders.
Project order_id, customer_id, order_date, and total_amount.
Use ROW_NUMBER() OVER(PARTITION BY customer_id ORDER BY order_date DESC, order_id DESC) to assign recency_rank.
In the main query, filter for recency_rank = 1.
Output customer_id, order_id AS latest_order_id, order_date AS latest_order_date, and total_amount AS latest_order_amount.
Order by customer_id.*/



-- Creating the CTE
WITH ranked_customer_orders AS (
    SELECT
        order_id,
        customer_id,
        order_date,
        total_amount,
        -- recency_rank: 1 = the customer's most recent order (order_id breaks ties on the same date)
        ROW_NUMBER() OVER (
            PARTITION BY customer_id
            ORDER BY order_date DESC, order_id DESC
        ) AS recency_rank
    FROM orders
)
SELECT
    customer_id,
    -- aliases rename the columns as the task requires
    order_id AS latest_order_id,
    order_date AS latest_order_date,
    total_amount AS latest_order_amount
FROM ranked_customer_orders
-- keep only each customer's most recent order
WHERE recency_rank = 1
ORDER BY customer_id;