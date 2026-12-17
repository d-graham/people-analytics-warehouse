/* Bronze tests

Q1 department, nsftp_indicator, annualized_adjusted_basic_pay

*/


SELECT * FROM bronze.employment LIMIT 10;

-- Duplicates rows exist, identical rows are expected in the public OPM Federal Workforce Data files
-- No employee identifier provided mean it is impossible to determine whether identical rows represent the same
-- individual or different people who share the same attributes.
-- Duplicates are retained (do not de-duplicate) so that headcount and rate calculations remain accurate.
SELECT COUNT(*) AS total_rows,
    COUNT(*) - COUNT(DISTINCT (employment.*)) AS duplicate_rows
FROM bronze.employment;

-- Closer look at duplicates visibly examining full records of a limited number of cases
SELECT *
FROM (
    SELECT
        *,
        COUNT(*) OVER (PARTITION BY employment.*) AS full_row_duplicate_count
    FROM bronze.employment
) sub
WHERE full_row_duplicate_count > 1
LIMIT 10;

-- Check for NULLs
-- Expectation: No results
SELECT department
FROM bronze.employment
WHERE department IS NULL;

SELECT nsftp_indicator
FROM bronze.employment
WHERE nsftp_indicator IS NULL;

SELECT agency
FROM bronze.employment
WHERE agency IS NULL;

SELECT agency_subelement
FROM bronze.employment
WHERE agency_subelement IS NULL;

SELECT occupational_category
FROM bronze.employment
WHERE occupational_category IS NULL;

SELECT occupational_group
FROM bronze.employment
WHERE occupational_group IS NULL;

SELECT occupational_series
FROM bronze.employment
WHERE occupational_series IS NULL;

SELECT grade
FROM bronze.employment
WHERE grade IS NULL;

SELECT flsa_category
FROM bronze.employment
WHERE flsa_category IS NULL;

SELECT flsa_category_code
FROM bronze.employment
WHERE flsa_category_code IS NULL;

-- annualized_adjusted_basic_pay includes both NULLs and literal value 'REDACTED'
-- Created a pay_redacted_flag extracted from annualized_adjusted_basic_pay column,
-- excluding true NULLs from the redacted flag because they may represent other data considerations
SELECT annualized_adjusted_basic_pay
FROM bronze.employment
WHERE annualized_adjusted_basic_pay IS NULL;

-- Check columns for unwanted spaces
-- Expectation: No results
SELECT department
FROM bronze.employment
WHERE department != TRIM(department);

SELECT nsftp_indicator
FROM bronze.employment
WHERE nsftp_indicator != TRIM(nsftp_indicator);

SELECT agency
FROM bronze.employment
WHERE agency != TRIM(agency);

SELECT agency_subelement
FROM bronze.employment
WHERE agency_subelement != TRIM(agency_subelement);

SELECT occupational_category
FROM bronze.employment
WHERE occupational_category != TRIM(occupational_category);

SELECT occupational_group
FROM bronze.employment
WHERE occupational_group != TRIM(occupational_group);

SELECT occupational_series
FROM bronze.employment
WHERE occupational_series != TRIM(occupational_series);

SELECT grade
FROM bronze.employment
WHERE grade != TRIM(grade);

SELECT flsa_category
FROM bronze.employment
WHERE flsa_category != TRIM(flsa_category);

SELECT flsa_category_code
FROM bronze.employment
WHERE flsa_category_code != TRIM(flsa_category_code);


-- Check distinct values to assess similar values that require remapping
-- Expectation: Low cardinality fields
SELECT DISTINCT department
FROM bronze.employment
ORDER BY department;

SELECT DISTINCT nsftp_indicator
FROM bronze.employment
ORDER BY nsftp_indicator;

-- Includes INVALID sentinel values
SELECT DISTINCT occupational_category
FROM bronze.employment
ORDER BY occupational_category;

-- Includes INVALID sentinel values
SELECT DISTINCT occupational_group
FROM bronze.employment
ORDER BY occupational_group;

-- Includes INVALID sentinel values
SELECT DISTINCT occupational_series
FROM bronze.employment
ORDER BY occupational_series;

-- Includes REDACTED and '*' associated with INVALID sentinel values
-- Fine, treat by metric to determine whether cleanup precision needed
SELECT DISTINCT grade
FROM bronze.employment
ORDER BY grade;

-- Includes INVALID sentinel values
-- Fine, treat by metric to determine whether cleanup precision needed
SELECT DISTINCT flsa_category
FROM bronze.employment
ORDER BY flsa_category;

SELECT DISTINCT flsa_category_code
FROM bronze.employment
ORDER BY flsa_category_code;


