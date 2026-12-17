/* Bronze tests

Q1 department, nsftp_indicator, annualized_adjusted_basic_pay

*/


SELECT * FROM bronze.separations LIMIT 10;



-- Check for NULLs
-- Expectation: No results
SELECT department
FROM bronze.separations
WHERE department IS NULL;

SELECT nsftp_indicator
FROM bronze.separations
WHERE nsftp_indicator IS NULL;

SELECT agency
FROM bronze.separations
WHERE agency IS NULL;

SELECT agency_subelement
FROM bronze.separations
WHERE agency_subelement IS NULL;

SELECT occupational_category
FROM bronze.separations
WHERE occupational_category IS NULL;

SELECT occupational_group
FROM bronze.separations
WHERE occupational_group IS NULL;

SELECT occupational_series
FROM bronze.separations
WHERE occupational_series IS NULL;

-- Includes NULL values (245 records)
SELECT grade
FROM bronze.separations
WHERE grade IS NULL;

-- Closer look at the NULL values (245 records)
-- A record within department of VA focus, mostly distributed outside of areas of focus for this analysis.
-- Ok, no transformation in load_silver, keep in mind when building calculations using grade to consider how NULL impacts output
--SELECT * FROM bronze.separations WHERE grade IS NULL ORDER BY agency;

SELECT flsa_category
FROM bronze.separations
WHERE flsa_category IS NULL;

-- NULLs exist with same pattern as in accessions file, mostly weithin Department of Energy
-- Okay, keep in mind if building a metric using flsa_category_code, no transformations in load_silver
SELECT flsa_category_code
FROM bronze.separations
WHERE flsa_category_code IS NULL;

-- Closer look at the NULL values (20)
-- SELECT * FROM bronze.separations WHERE flsa_category_code IS NULL ORDER BY agency;

-- annualized_adjusted_basic_pay includes both NULLs and literal value 'REDACTED'
-- Created a pay_redacted_flag extracted from annualized_adjusted_basic_pay column,
-- excluding true NULLs from the redacted flag because they may represent other data considerations
SELECT annualized_adjusted_basic_pay
FROM bronze.separations
WHERE annualized_adjusted_basic_pay IS NULL;

-- Check columns for unwanted spaces
-- Expectation: No results
SELECT department
FROM bronze.separations
WHERE department != TRIM(department);

SELECT nsftp_indicator
FROM bronze.separations
WHERE nsftp_indicator != TRIM(nsftp_indicator);

-- Satisfied with general quality not seeing unwanted spaces, for simplicity just added TRIM() to load_silver transformations and stopped checking for scope of this analysis

-- Check distinct values to assess similar values that require remapping
-- Expectation: Low cardinality fields
SELECT DISTINCT department
FROM bronze.separations
ORDER BY department;

SELECT DISTINCT nsftp_indicator
FROM bronze.separations
ORDER BY nsftp_indicator;

-- Includes 'NO DATA REPORTED' values, no transformation performed
SELECT DISTINCT occupational_category
FROM bronze.separations
ORDER BY occupational_category;

-- Includes INVALID and 'NO DATA REPORTED' sentinel values, no transformations performed
SELECT DISTINCT occupational_group
FROM bronze.separations
ORDER BY occupational_group;

-- Includes INVALID and 'NO DATA REPORTED' sentinel values, no transformations performed
SELECT DISTINCT occupational_series
FROM bronze.separations
ORDER BY occupational_series;

-- Includes REDACTED sentinel values
-- Fine, treat by metric to determine whether cleanup precision needed
SELECT DISTINCT grade
FROM bronze.separations
ORDER BY grade;

-- Includes 'NO DATA REPORTED' sentinel values
-- Fine, treat by metric to determine whether cleanup precision needed
SELECT DISTINCT flsa_category
FROM bronze.separations
ORDER BY flsa_category;

SELECT DISTINCT flsa_category_code
FROM bronze.separations
ORDER BY flsa_category_code;
