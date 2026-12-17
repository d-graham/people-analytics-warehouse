/* Bronze tests

Q1 department, nsftp_indicator, annualized_adjusted_basic_pay

*/


SELECT * FROM bronze.accessions LIMIT 10;



-- Check for NULLs
-- Expectation: No results
SELECT department
FROM bronze.accessions
WHERE department IS NULL;

SELECT nsftp_indicator
FROM bronze.accessions
WHERE nsftp_indicator IS NULL;

SELECT agency
FROM bronze.accessions
WHERE agency IS NULL;

SELECT agency_subelement
FROM bronze.accessions
WHERE agency_subelement IS NULL;

SELECT occupational_category
FROM bronze.accessions
WHERE occupational_category IS NULL;

SELECT occupational_group
FROM bronze.accessions
WHERE occupational_group IS NULL;

SELECT occupational_series
FROM bronze.accessions
WHERE occupational_series IS NULL;

-- NULL exists (1 record)
-- Okay, case falls outside planned metrics. No cleanup transformation applied.
SELECT grade
FROM bronze.accessions
WHERE grade IS NULL;

-- Review record with NULL grade
-- Okay, case falls outside planned metrics. No cleanup transformation applied.
--SELECT * FROM bronze.accessions WHERE grade IS NULL;

SELECT flsa_category
FROM bronze.accessions
WHERE flsa_category IS NULL;

-- NULLs exist (17 records)
-- Okay, case falls outside planned metrics. No cleanup transformation applied.
-- Specifically cases are isolated to Department of Energy, analysis plans to focus on Department of VA so shouldn't cause issue
SELECT flsa_category_code
FROM bronze.accessions
WHERE flsa_category_code IS NULL;

-- Review records with NULL flsa_category_code
-- Okay, case falls outside planned metrics. No cleanup transformation applied.
SELECT * FROM bronze.accessions WHERE flsa_category_code IS NULL;

-- annualized_adjusted_basic_pay includes both NULLs and literal value 'REDACTED'
-- Created a pay_redacted_flag extracted from annualized_adjusted_basic_pay column,
-- excluding true NULLs from the redacted flag because they may represent other data considerations
SELECT annualized_adjusted_basic_pay
FROM bronze.accessions
WHERE annualized_adjusted_basic_pay IS NULL;

-- Check columns for unwanted spaces
-- Expectation: No results
SELECT department
FROM bronze.accessions
WHERE department != TRIM(department);

SELECT nsftp_indicator
FROM bronze.accessions
WHERE nsftp_indicator != TRIM(nsftp_indicator);

-- Stopped here satisfied with general sense of the data quality from accessions tests, simply applied TRIM to relevant fields in the load_silver layer

-- Check distinct values to assess similar values that require remapping
-- Expectation: Low cardinality fields
SELECT DISTINCT department
FROM bronze.accessions
ORDER BY department;

SELECT DISTINCT nsftp_indicator
FROM bronze.accessions
ORDER BY nsftp_indicator;

-- Includes INVALID sentinel values
SELECT DISTINCT occupational_category
FROM bronze.accessions
ORDER BY occupational_category;

-- Includes INVALID sentinel values
SELECT DISTINCT occupational_group
FROM bronze.accessions
ORDER BY occupational_group;

-- Includes INVALID sentinel values
SELECT DISTINCT occupational_series
FROM bronze.accessions
ORDER BY occupational_series;

-- Includes REDACTED and '*' associated with INVALID sentinel values
-- Fine, treat by metric to determine whether cleanup precision needed
SELECT DISTINCT grade
FROM bronze.accessions
ORDER BY grade;

SELECT DISTINCT flsa_category
FROM bronze.accessions
ORDER BY flsa_category;

SELECT DISTINCT flsa_category_code
FROM bronze.accessions
ORDER BY flsa_category_code;
