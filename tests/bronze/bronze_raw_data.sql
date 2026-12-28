/* Bronze data exploration

Data: Employment, May 2026 v2 (2,025,993 records)
Grain: One active employee record as of month-end (EHRI Status snapshot)
Observations:
    - Personally identifying information is suppressed from the employment data
      No employee id exists, facts such as age are grouped into age bands, in many cases salary or location fields are redacted
    - Identical rows exist, these represent different people (verified by review of count field)
    - Clean nested hierarchy exists in order of department -> agency -> agency_subelement
    - REDACTED fields vary by department, e.g. Department of Defense is 100% readacted, while Department of Veteran Affairs ~25% of population and 1% redacted
    - Department of Veteran Affairs may be useful to focus on for large number of records with low rate of redactions
    - nsftp_indicator field may be useful, it designates an employee is non-seasonal, full time, permanent employee. May be worth considering in metrics developed.
Design Implications:
    - Suppression of personal information raises concerns about accuracy of metrics developed on salary or other redacted fields
      I assume that redactions may represent highest comp individuals in many cases, thus measure of average may not be representative of actual population
      With respect to grouped fields and redactions, business questions around workforce planning are probably good candidates for this analysis


Data: Accessions, May 2026 v2 (22,700 records)
Grain: one accession action in the month (new hire or transfer in)
Observations:
    - Without an identifying employee id field cannot check for records appearing in employment, accession, and separation files
      Assuming each is a unique record
    - There exist action effective dates prior to May 2026, this appears reasonable as it may be routine for delay between event and reporting by agency
    - Departments and agencies appear reasonably consistent against employment data

Data Separations, May 2026 v2 (17,105 records)
Grain: one separation action in the month (exit from federal service)
Observations:
    - Without an identifying employee id field cannot check for records appearing in employment, accession, and separation files
      Assuming each is a unique record
    - There exist action effective dates prior to May 2026, this appears reasonable as it may be routine for delay between event and reporting by agency
    - Departments and agencies appear reasonably consistent against employment data

*/


SELECT COUNT(*) FROM bronze.employment
SELECT COUNT(*) FROM bronze.accessions
SELECT COUNT(*) FROM bronze.separations

SELECT * FROM bronze.employment LIMIT 1000;


-- Understanding hierarchy within employment data
-- Fields department, agency, and agency_subelement exists
-- Looking at a sense of the relationship and of how clean this info is in the data

SELECT
DISTINCT department,
COUNT(*) AS count_department
FROM bronze.employment
GROUP BY department
ORDER BY COUNT(*) DESC

-- Spot check a single department to see how agency and agency_subelement data looks
SELECT *
FROM bronze.employment
WHERE department = 'DEPARTMENT OF VETERANS AFFAIRS'
LIMIT 1000;

-- Verified agency is not simply repeating department
SELECT *
FROM bronze.employment
WHERE department <> agency
LIMIT 1000;


SELECT department, agency, COUNT(*) AS row_count
FROM bronze.employment
GROUP BY department, agency
ORDER BY department, agency;

-- Verified each agency belongs to exactly one department, therefore hierarchy exists: department > agency > agency_subelement
-- If query returns 0 records then each agency appears in exactly 1 department
SELECT agency,
COUNT(DISTINCT department) AS distinct_departments,
STRING_AGG(DISTINCT department, ', ' ORDER BY department) AS departments
FROM bronze.employment
GROUP BY agency
HAVING COUNT(DISTINCT department) > 1
ORDER BY distinct_departments DESC;

-- Viewing hierarchy on assumed department > agency > agency_subelement
-- Appears to validate a clean nested hierarchy within this months file
SELECT department, agency, agency_subelement, COUNT(*) AS row_count
FROM bronze.employment
GROUP BY department, agency, agency_subelement
ORDER BY department, agency, agency_subelement;

/* Deeper exploration of dimension hierarchy, to assess reasonableness of backfill for missing data

Observed there exist 'NO DATA PROVIDED' sentinel values in the separations file for occupational_category where occupational_series is provided. Raises
idea that may be able to backfill some of this data. Examining for suitability to better understand hierarchy.

Expectation is that two nested clean hierarchies probably exist.
    1. Organizational hierarchy as department > agency > agency_subelement
    2. Occupational hierarchy as occupational_category > occupational_group > occupational_series

Conclusions:
    1. Organizational hierarchy
        - Department -> Agency: one-to-many. An agency maps to exactly one department, so department can be backfilled from agency with high confidence.
        - Agency -> Agency_subelement: many-to-many. No reliable backfill in either direction from these two dimensions alone.
    2. Occupational hierarchy
        - Occupational_category -> Occupational_group: many-to-many. No reliable backfill in either direction from these two dimensions alone.
        - Occupational_group -> Occupational_series: many-to-many. Special case where only a single occ_series has many occ_group, light cleanup possible.
*/


-- 1a. Organization hierarchy (top level): Department to Agency relationship

-- Dimension parent-to-child relationship
-- Result: One department for each agency, can potentially backfill missing department data from agency
SELECT agency,
    COUNT(DISTINCT department) AS department_count
FROM bronze.employment
GROUP BY agency
ORDER BY department_count DESC, agency;

-- Dimension child-to-parent relationship
-- Result: At least one department has multiple agencies (Department of Defense), cannot conclude agency from department
SELECT department,
    COUNT(DISTINCT agency) AS agency_count
FROM bronze.employment
GROUP BY department
ORDER BY agency_count DESC, department;

-- Visually inspecting a department with more than one agency
SELECT DISTINCT department, agency
FROM bronze.employment
WHERE department = 'DEPARTMENT OF DEFENSE'

-- 1b. Organization hierarchy (2nd level): Agency to Agency_subelement relationship

-- Dimension parent-to-child relationship
-- Result: Many agency for some agency_subelement, cannot conclude agency from agency_subelement
SELECT agency_subelement,
    COUNT(DISTINCT agency) AS agency_count
FROM bronze.employment
GROUP BY agency_subelement
ORDER BY agency_count DESC, agency_subelement;

-- Visually inspect cases where agency_subelement exists in many agency
SELECT DISTINCT agency, agency_subelement
FROM bronze.employment
WHERE agency_subelement = 'OFFICE OF THE INSPECTOR GENERAL'

-- Dimension child-to-parent relationship
-- Result: At least one agency has multiple agency_subelement (Department of Treasury), cannot conclude agency_subelement from agency
SELECT agency,
    COUNT(DISTINCT agency_subelement) AS agency_subelement_count
FROM bronze.employment
GROUP BY agency
ORDER BY agency_subelement_count DESC, agency;

-- Visually inspecting a department with more than one agency
SELECT DISTINCT agency, agency_subelement
FROM bronze.employment
WHERE agency = 'DEPARTMENT OF TREASURY'

-- 2a. Occupational hierarchy (top level): occupational_category to occupational_group relationship

-- Dimension parent-to-child relationship
-- Result: Many occupational_category for some occupational_group, not a good candidate to backfill missing data without other columns involved
SELECT occupational_group,
    COUNT(DISTINCT occupational_category) AS occ_cat_count
FROM bronze.employment
GROUP BY occupational_group
ORDER BY occ_cat_count DESC, occupational_group;

-- Dimension child-to-parent relationship
-- Result: Many occupational_group for some occupational_categories, cannot conclude occupational_group from occupational_category
SELECT occupational_category,
    COUNT(DISTINCT occupational_group) AS occ_group_count
FROM bronze.employment
GROUP BY occupational_category
ORDER BY occ_group_count DESC, occupational_category;

-- 2b. Occupational hierarchy (2nd level): occupational_group to occupational_series relationship

-- Dimension parent-to-child relationship
-- Result: Many occupational_group for one occupational_series
-- Special case, only ELECTRICIAN stands out as having more than one occupational_group. Light cleanup to backfill with this.
SELECT occupational_series,
    COUNT(DISTINCT occupational_group) AS occ_grp_count
FROM bronze.employment
GROUP BY occupational_series
ORDER BY occ_grp_count DESC, occupational_series;

-- Dimension child-to-parent relationship
-- Result: Many occupational_series for some occupational_group, cannot conclude occupational_series from occupational_group
SELECT occupational_group,
    COUNT(DISTINCT occupational_series) AS occ_ser_count
FROM bronze.employment
GROUP BY occupational_group
ORDER BY occ_ser_count DESC, occupational_group;

/* Exploring REDACTED values */

-- At high level seeing 'REDACTED' data entries for some columns. Looking for a better understanding of redaction patterns by department.
-- DOD has 100% redaction
-- Department of Veteran Affairs has large total count of records (~445k) and only 1% redacted. Maybe good for focused analysis.
SELECT
    department,
    SUM(CASE WHEN annualized_adjusted_basic_pay = 'REDACTED' THEN 1
        ELSE 0
    END) AS redacted_pay_count,
    COUNT(*) AS total_count,
    ROUND(100 * SUM(CASE WHEN annualized_adjusted_basic_pay = 'REDACTED' THEN 1
                    ELSE 0
                END)
                / NULLIF(COUNT(*), 0),
                2
    ) AS redacted_pct
FROM bronze.employment
GROUP BY department
ORDER BY COUNT(*) DESC;


SELECT *
FROM bronze.employment
WHERE annualized_adjusted_basic_pay <> 'REDACTED'
LIMIT 1000;

SELECT COUNT(annualized_adjusted_basic_pay)
FROM bronze.employment
WHERE annualized_adjusted_basic_pay = 'REDACTED';


-- Verifying count column lists 1 for all records
-- This verifies that duplicate rows represent a unique employee with similar status as opposed to collapsing on a single row with a count greater than 1
SELECT DISTINCT count
FROM bronze.employment
LIMIT 100;

-- Checking values in nsftp_indicator column, potentially useful to identify non-seasonal, full time, permanent employees
SELECT nsftp_indicator, COUNT(*) AS count_nsftp
FROM bronze.employment
GROUP BY nsftp_indicator

-- Checking values in age_bracket, considering retirement eligibility approximations
SELECT age_bracket, COUNT(*) AS count_age_bracket
FROM bronze.employment
GROUP BY age_bracket

SELECT * FROM bronze.employment LIMIT 10;

-- Checking cardinality of occupational_category
SELECT occupational_category, COUNT(*) AS count_occupational_cat
FROM bronze.employment
GROUP BY occupational_category;

/* Accessions file exploration
*/
SELECT * FROM bronze.accessions LIMIT 100;

-- Checking effective date of accessions for reasonableness
-- There exist dates prior to May 2026 on the file, without any future dated accessions
SELECT 
    DISTINCT personnel_action_effective_date_yyyymm AS distinct_personnel_action_effective_date_yyyymm,
    COUNT(*) AS total_count
FROM bronze.accessions
GROUP BY DISTINCT personnel_action_effective_date_yyyymm
ORDER BY personnel_action_effective_date_yyyymm;

-- Exploring effective date of accessions prior to May 2026 for reasonableness
-- Per data.opm.gov/get-data/data-downloads the effective date reflects "personnel actions that have been processed for employees each month"
-- It appears agencies routinely submit actions with lag, and corrections or late entries are common. This appears in evidence in the May 2026 file.
SELECT *
FROM bronze.accessions
WHERE personnel_action_effective_date_yyyymm < '202605'
ORDER BY personnel_action_effective_date_yyyymm


SELECT COUNT(*) FROM bronze.accessions;

SELECT
age_bracket,
COUNT(*)
FROM bronze.accessions
GROUP BY age_bracket;

SELECT
duty_station_country,
COUNT(*)
FROM bronze.accessions
GROUP BY duty_station_country;

SELECT
occupational_series,
COUNT(*)
FROM bronze.accessions
GROUP BY occupational_series
ORDER BY COUNT(*) DESC;


/* Separations file exploration
*/
SELECT * FROM bronze.separations LIMIT 100;


-- Check nsftp_indicator values
SELECT nsftp_indicator, COUNT(*) AS count_nsftp_indicator
FROM bronze.separations
GROUP BY nsftp_indicator;

-- Exploring separation_category values
SELECT separation_category, COUNT(*) AS count_separation_cat
FROM bronze.separations
GROUP BY separation_category;

-- Further exploring separation_category by nsftp_indicator
SELECT separation_category, nsftp_indicator, COUNT(*) AS count_separation_cat
FROM bronze.separations
GROUP BY separation_category, nsftp_indicator
ORDER BY nsftp_indicator, separation_category;

-- Check values in length_of_service_years on the separations file, assessing suitability of workforce metrics around early-attrition
-- Reasonable distribution of length_of_service_years, some nulls visible
SELECT length_of_service_years::numeric, COUNT(*) AS count_length_of_service_years
FROM bronze.separations
GROUP BY length_of_service_years
ORDER BY length_of_service_years::numeric;

-- Checking effective date of separations for reasonableness
-- There exist dates prior to May 2026 on the file, without any future dated separations
SELECT 
    DISTINCT personnel_action_effective_date_yyyymm AS distinct_personnel_action_effective_date_yyyymm,
    COUNT(*) AS total_count
FROM bronze.separations
GROUP BY DISTINCT personnel_action_effective_date_yyyymm
ORDER BY personnel_action_effective_date_yyyymm;

-- Exploring effective date of separations prior to May 2026 for reasonableness
-- Similar to accessions file effective dates prior to May 2026 exist and appear routine, reflecting lag in notification by agencies
-- Anecdotally this seems reasonable as there exist cases an individual has separated but notification lags, e.g. not returning to work w/o notice
SELECT *
FROM bronze.separations
WHERE personnel_action_effective_date_yyyymm < '202605'
ORDER BY personnel_action_effective_date_yyyymm


/* Checking fields across data files
*/

-- Check for any department in the accessions file not in the employment file
-- No departments returned, all departments in the employment file
SELECT
department,
COUNT(*) AS acc_count_rows
FROM bronze.accessions
WHERE department NOT IN (
    SELECT DISTINCT department
    FROM bronze.employment
)
GROUP BY department


-- Check for any department in the separation file not in the employment file
-- No departments returned, all departments in the employment file
SELECT
department,
COUNT(*) AS sep_count_rows
FROM bronze.separations
WHERE department NOT IN (
    SELECT DISTINCT department
    FROM bronze.employment
)
GROUP BY department


-- Checking agency across files
SELECT
agency,
COUNT(*) AS acc_count_rows
FROM bronze.accessions
WHERE agency NOT IN (
    SELECT DISTINCT agency
    FROM bronze.employment
)
GROUP BY agency

SELECT
agency,
COUNT(*) AS sep_count_rows
FROM bronze.separations
WHERE agency NOT IN (
    SELECT DISTINCT agency
    FROM bronze.employment
)
GROUP BY agency

-- Considering the codes within appointment_type and their relation to nsftp_indicator
-- Do not see a clear relation between nsftp_indicator and 'Permanent' or 'Nonpermanent' values in appoointment_type
-- There exist sentinel values 'INVALID' (279) in appointment type, no nulls seen
SELECT
appointment_type,
nsftp_indicator,
COUNT(*)
FROM bronze.employment
GROUP BY nsftp_indicator, appointment_type;

-- Closer look at the INVALID sentinel values
SELECT *
FROM bronze.employment
WHERE appointment_type = 'INVALID';

-- Considering relation between appointment_not_to_exceed_date on accessions and the nsftp_indicator
SELECT *
FROM bronze.accessions
WHERE appointment_not_to_exceed_date IS NOT NULL;

-- There exist 4 accessions with an appointment_not_to_exceed_date, and nsftp_indicator 'Y'
-- Two are in department of veterans affairs, may come into play with workforce retirement analysis
SELECT *
FROM bronze.accessions
WHERE appointment_not_to_exceed_date IS NOT NULL AND nsftp_indicator = 'Y';

-- There also exists NULL cases (954) with nsftp_indicator 'N'
-- Suspect this may be reasonable indicator that there is not consistency in appointment_not_to_exceed_date use for seasonal, temp, or non-permanent ees
SELECT *
FROM bronze.accessions
WHERE appointment_not_to_exceed_date IS NULL AND nsftp_indicator = 'N';


-- Continuing exploration of appoint_not_to_exceed_date on the separations file
SELECT *
FROM bronze.separations
WHERE appointment_not_to_exceed_date IS NOT NULL;

-- There exist cases here also, with separations it would be reasonable for separation for reasons other than the date. Seems fine.
SELECT *
FROM bronze.separations
WHERE appointment_not_to_exceed_date IS NOT NULL AND nsftp_indicator = 'Y';

SELECT *
FROM bronze.accessions
WHERE appointment_not_to_exceed_date IS NULL AND nsftp_indicator = 'N';