/* Q1: What does workforce look like on May 31, and which numbers can be safely put in front of leadership?



*/

-- department, nsftp_indicator, annualized_adjusted_basic_pay


SELECT * FROM silver.employment LIMIT 10;

-- Total employment stats across entire federal workforce
WITH fed_total_stats AS (
    SELECT
        COUNT(*) AS total_ee,
        ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER(), 1) AS pct_of_federal,
        SUM(CASE WHEN nsftp_indicator = 'Y' THEN 1 ELSE 0 END) AS total_nsftp, -- count non-seasonal, full-time, permanent employees
        ROUND(100.0 * SUM(CASE WHEN nsftp_indicator = 'Y' THEN 1 ELSE 0 END) / COUNT(*), 1) AS pct_nsftp,
        SUM(CASE WHEN pay_redacted_flag THEN 1 ELSE 0 END) AS total_redacted,
        ROUND(100.0 * SUM(CASE WHEN pay_redacted_flag THEN 1 ELSE 0 END) / COUNT(*), 1) AS pct_redacted
    FROM silver.employment
) 
SELECT
    total_ee,
    pct_of_federal,
    total_nsftp,
    pct_nsftp,
    total_redacted,
    pct_redacted
FROM fed_total_stats;

-- Stats by department
WITH dept_stats AS (
    SELECT
        department,
        COUNT(*) AS count_ee,
        ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER(), 1) AS pct_of_federal,
        SUM(CASE WHEN nsftp_indicator = 'Y' THEN 1 ELSE 0 END) AS count_nsftp, -- count non-seasonal, full-time, permanent employees
        ROUND(100.0 * SUM(CASE WHEN nsftp_indicator = 'Y' THEN 1 ELSE 0 END) / COUNT(*), 1) AS pct_nsftp,
        SUM(CASE WHEN pay_redacted_flag THEN 1 ELSE 0 END) AS count_redacted,
        ROUND(100.0 * SUM(CASE WHEN pay_redacted_flag THEN 1 ELSE 0 END) / COUNT(*), 1) AS pct_redacted
    FROM silver.employment
    GROUP BY department
) 
SELECT
    department,
    count_ee,
    pct_of_federal,
    count_nsftp,
    pct_nsftp,
    count_redacted,
    pct_redacted,
    CASE
        WHEN pct_redacted < 10.0 THEN 'LOW <10%'
        WHEN pct_redacted < 50.0 THEN 'PARTIAL 10-49%'
        WHEN pct_redacted >= 50.0 THEN 'HIGH >= 50%'
        ELSE 'Check pct_redacted' -- alert for unexpected values outside defined conditions
    END AS redaction_tier
FROM dept_stats
ORDER BY count_ee DESC;



-- Stats by department = Department of Veteran Affairs
WITH dept_stats AS (
    SELECT
        department,
        agency,
        agency_subelement,
        COUNT(*) AS count_ee,
        ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER(), 1) AS pct_of_federal,
        SUM(CASE WHEN nsftp_indicator = 'Y' THEN 1 ELSE 0 END) AS count_nsftp, -- count non-seasonal, full-time, permanent employees
        ROUND(100.0 * SUM(CASE WHEN nsftp_indicator = 'Y' THEN 1 ELSE 0 END) / COUNT(*), 1) AS pct_nsftp,
        SUM(CASE WHEN pay_redacted_flag THEN 1 ELSE 0 END) AS count_redacted,
        ROUND(100.0 * SUM(CASE WHEN pay_redacted_flag THEN 1 ELSE 0 END) / COUNT(*), 1) AS pct_redacted
    FROM silver.employment
    GROUP BY department, agency, agency_subelement
) 
SELECT
    agency_subelement,
    count_ee,
    pct_of_federal,
    count_nsftp,
    pct_nsftp,
    count_redacted,
    pct_redacted,
    CASE
        WHEN pct_redacted < 10.0 THEN 'LOW <10%'
        WHEN pct_redacted < 50.0 THEN 'PARTIAL 10-49%'
        WHEN pct_redacted >= 50.0 THEN 'HIGH >= 50%'
        ELSE 'Check pct_redacted' -- alert for unexpected values outside defined conditions
    END AS redaction_tier
FROM dept_stats
WHERE department = 'DEPARTMENT OF VETERANS AFFAIRS'
ORDER BY count_ee DESC;


SELECT * FROM silver.employment LIMIT 10;

-- Exploring Department of Veterans Affairs further
-- Looking into occupational_category and occupational_group
WITH dept_stats AS (
    SELECT
        department,
        occupational_category,
        occupational_group,
        COUNT(*) AS count_ee,
        SUM(CASE WHEN nsftp_indicator = 'Y' THEN 1 ELSE 0 END) AS count_nsftp, -- count non-seasonal, full-time, permanent employees
        ROUND(100.0 * SUM(CASE WHEN nsftp_indicator = 'Y' THEN 1 ELSE 0 END) / COUNT(*), 1) AS pct_nsftp,
        SUM(CASE WHEN pay_redacted_flag THEN 1 ELSE 0 END) AS count_redacted,
        ROUND(100.0 * SUM(CASE WHEN pay_redacted_flag THEN 1 ELSE 0 END) / COUNT(*), 1) AS pct_redacted
    FROM silver.employment
    GROUP BY department, occupational_category, occupational_group
) 
SELECT
    occupational_category,
    occupational_group,
    count_ee,
    count_nsftp,
    pct_nsftp,
    count_redacted,
    pct_redacted,
    CASE
        WHEN pct_redacted < 10.0 THEN 'LOW <10%'
        WHEN pct_redacted < 50.0 THEN 'PARTIAL 10-49%'
        WHEN pct_redacted >= 50.0 THEN 'HIGH >= 50%'
        ELSE 'Check pct_redacted' -- alert for unexpected values outside defined conditions
    END AS redaction_tier
FROM dept_stats
WHERE department = 'DEPARTMENT OF VETERANS AFFAIRS'
ORDER BY occupational_category, occupational_group, count_ee DESC;


-- Exploring Department of Veterans Affairs further
-- Looking into occupational_category and occupational_group, adding in the additional grains for flsa_category and grade
WITH dept_stats AS (
    SELECT
        department,
        occupational_category,
        occupational_group,
        flsa_category,
        grade,
        COUNT(*) AS count_ee,
        SUM(CASE WHEN nsftp_indicator = 'Y' THEN 1 ELSE 0 END) AS count_nsftp, -- count non-seasonal, full-time, permanent employees
        ROUND(100.0 * SUM(CASE WHEN nsftp_indicator = 'Y' THEN 1 ELSE 0 END) / COUNT(*), 1) AS pct_nsftp,
        SUM(CASE WHEN pay_redacted_flag THEN 1 ELSE 0 END) AS count_redacted,
        ROUND(100.0 * SUM(CASE WHEN pay_redacted_flag THEN 1 ELSE 0 END) / COUNT(*), 1) AS pct_redacted
    FROM silver.employment
    GROUP BY department, occupational_category, occupational_group, grade, flsa_category
) 
SELECT
    occupational_category,
    occupational_group,
    flsa_category,
    grade,
    count_ee,
    count_nsftp,
    pct_nsftp,
    count_redacted,
    pct_redacted,
    CASE
        WHEN pct_redacted < 10.0 THEN 'LOW <10%'
        WHEN pct_redacted < 50.0 THEN 'PARTIAL 10-49%'
        WHEN pct_redacted >= 50.0 THEN 'HIGH >= 50%'
        ELSE 'Check pct_redacted' -- alert for unexpected values outside defined conditions
    END AS redaction_tier
FROM dept_stats
WHERE department = 'DEPARTMENT OF VETERANS AFFAIRS'
ORDER BY occupational_category, occupational_group, grade, flsa_category, count_ee DESC;


-- Noticed overlooked occupational_series dimension , exploring granularity at that level compared with other occupation columns
WITH dept_stats AS (
    SELECT
        department,
        occupational_category,
        occupational_group,
        occupational_series,
        COUNT(*) AS count_ee,
        SUM(CASE WHEN nsftp_indicator = 'Y' THEN 1 ELSE 0 END) AS count_nsftp, -- count non-seasonal, full-time, permanent employees
        ROUND(100.0 * SUM(CASE WHEN nsftp_indicator = 'Y' THEN 1 ELSE 0 END) / COUNT(*), 1) AS pct_nsftp,
        SUM(CASE WHEN pay_redacted_flag THEN 1 ELSE 0 END) AS count_redacted,
        ROUND(100.0 * SUM(CASE WHEN pay_redacted_flag THEN 1 ELSE 0 END) / COUNT(*), 1) AS pct_redacted
    FROM silver.employment
    GROUP BY department, occupational_category, occupational_group, occupational_series
) 
SELECT
    occupational_category,
    occupational_group,
    occupational_series,
    count_ee,
    count_nsftp,
    pct_nsftp,
    count_redacted,
    pct_redacted,
    CASE
        WHEN pct_redacted < 10.0 THEN 'LOW <10%'
        WHEN pct_redacted < 50.0 THEN 'PARTIAL 10-49%'
        WHEN pct_redacted >= 50.0 THEN 'HIGH >= 50%'
        ELSE 'Check pct_redacted' -- alert for unexpected values outside defined conditions
    END AS redaction_tier
FROM dept_stats
WHERE department = 'DEPARTMENT OF VETERANS AFFAIRS'
ORDER BY occupational_category, occupational_group, occupational_series, count_ee DESC;


-- Going to pull in flsa_category as a column to describe headcount also, checking values within the field
-- There exist flsa_category 'INVALID' sentinel values (20 records). These are retained as-is, to be mindful of if a clean split is needed later.
SELECT DISTINCT flsa_category_code FROM silver.employment;
SELECT * FROM silver.employment WHERE flsa_category_code = '*';

-- Pulling grade back in along side occupational_series (1420 rows)
-- Query at this level of hierarchy is pretty good detailed look into the Department of VA headcount
-- *pct_flsa_exempt column includes diminimus number of 'INVALID' sentinel values (20 records)
WITH dept_stats AS (
    SELECT
        department,
        occupational_category,
        occupational_group,
        occupational_series,
        grade,
        COUNT(*) AS count_ee,
        SUM(CASE WHEN flsa_category_code = 'E' THEN 1 ELSE 0 END) AS count_flsa_exempt, -- count flsa exempt
        ROUND(100.0 * SUM(CASE WHEN flsa_category_code = 'E' THEN 1 ELSE 0 END) / COUNT(*), 1) AS pct_flsa_exempt,
        SUM(CASE WHEN nsftp_indicator = 'Y' THEN 1 ELSE 0 END) AS count_nsftp, -- count non-seasonal, full-time, permanent employees
        ROUND(100.0 * SUM(CASE WHEN nsftp_indicator = 'Y' THEN 1 ELSE 0 END) / COUNT(*), 1) AS pct_nsftp,
        SUM(CASE WHEN pay_redacted_flag THEN 1 ELSE 0 END) AS count_redacted,
        ROUND(100.0 * SUM(CASE WHEN pay_redacted_flag THEN 1 ELSE 0 END) / COUNT(*), 1) AS pct_redacted
    FROM silver.employment
    GROUP BY department, occupational_category, occupational_group, occupational_series, grade
) 
SELECT
    occupational_category,
    occupational_group,
    occupational_series,
    grade,
    count_ee,
    count_flsa_exempt,
    pct_flsa_exempt,
    count_nsftp,
    pct_nsftp,
    count_redacted,
    pct_redacted,
    CASE
        WHEN pct_redacted < 10.0 THEN 'LOW <10%'
        WHEN pct_redacted < 50.0 THEN 'PARTIAL 10-49%'
        WHEN pct_redacted >= 50.0 THEN 'HIGH >= 50%'
        ELSE 'Check pct_redacted' -- alert for unexpected values outside defined conditions
    END AS redaction_tier
FROM dept_stats
WHERE department = 'DEPARTMENT OF VETERANS AFFAIRS'
ORDER BY occupational_category, occupational_group, occupational_series, grade DESC, count_ee DESC;



