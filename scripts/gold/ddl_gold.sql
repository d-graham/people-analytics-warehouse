/*
DDL Script: Create Gold Views

Script Purpose:
    This script creates views in the 'gold' schema, developed in analysis folders
    Run this script to re-define the DDL structure of 'gold' tables.
*/






/* Q6 Which occupations face the biggest retirement gap over the next five years (priority knowledge transfer and hiring)? */
-- Developed '/analysis/06_retirement_exposure.sql'
SELECT * FROM gold.retirement_exposure_current -- check view created successfully
SELECT * FROM gold.retirement_exposure_5yr -- check view created successfully

CREATE VIEW gold.retirement_exposure_current AS
-- Retirement exposure report: Immediate retirement eligibility
-- Constrained on only non seasonal, full time, permanent employee population
-- Results in 6 to prioritize. The recommendation set is managable at 6.
WITH dimensions AS (
    SELECT occupational_series FROM silver.employment
    UNION
    SELECT occupational_series FROM silver.separations
    UNION
    SELECT occupational_series FROM silver.accessions
),
/* Retirement exposure flags
   Age grain is only available in bands. The bands are expanded ~5 years to include those approaching eligibility.
   Thresholds are approximated as:
     - cond 1 (age 62 + 5 years) and cond 2 (age 60 + 20 years) -> 55-59 and older, with 0 or more service years
     - cond 3 (age 55 + 30 years) -> 50-54 and older, with 25 or more service years
*/ 
retirement_exposure AS (
    SELECT
        *,
        CASE
            WHEN age_bracket IN ('60-64', '65 OR MORE') 
                AND length_of_service_years >= 5 THEN 1
            ELSE 0
        END AS elig_cond_1_2,
        CASE
            WHEN age_bracket IN ('55-59', '60-64', '65 OR MORE') 
                AND length_of_service_years >= 30 THEN 1    
            ELSE 0
        END AS elig_cond_3,
        CASE
            WHEN (age_bracket IN ('60-64', '65 OR MORE') AND length_of_service_years >= 5)
                OR (age_bracket IN ('55-59', '60-64', '65 OR MORE') AND length_of_service_years >= 30)
                THEN 1
            ELSE 0
        END AS any_eligible
    FROM silver.employment
),
emp AS (
    SELECT
        occupational_series,
        COUNT(*) AS emp_ct,
        SUM(any_eligible) AS emp_ret_exp_ct,
        ROUND(100.0 * SUM(any_eligible) / NULLIF(COUNT(*), 0), 1) AS emp_ret_exp_pct
    FROM retirement_exposure
    WHERE department = 'DEPARTMENT OF VETERANS AFFAIRS' AND nsftp_indicator = 'Y'
    GROUP BY occupational_series
),
accessions_grouped AS (
    SELECT
        *,
        CASE
            WHEN accession_category_code IN ('AC', 'AD', 'AE') THEN 'New Hire'
            WHEN accession_category_code IN ('AA', 'AB') THEN 'Transfer In'
            ELSE 'Unexpected Condition'
        END AS accession_group
    FROM silver.accessions
),
acc AS ( 
    SELECT
        occupational_series,
        SUM(CASE WHEN accession_group = 'New Hire' THEN 1 ELSE 0 END) AS acc_ct_new_hire, -- count accession new hire
        SUM(CASE WHEN accession_group = 'Transfer In' THEN 1 ELSE 0 END) AS acc_ct_transfer, -- count accession transfer
        COUNT(*) AS acc_ct_total -- count accession transfer
    FROM accessions_grouped
    WHERE department = 'DEPARTMENT OF VETERANS AFFAIRS' AND nsftp_indicator = 'Y'
    GROUP BY occupational_series
),
-- CTE separations_grouped: Classifies separation categories into separation reason groups for aggregation
separations_grouped AS (
    SELECT
        *,
        CASE
            WHEN drp_indicator = 'Y' THEN 'Structural'
            WHEN separation_category_code IN ('SH', 'SJ') THEN 'Structural'
            WHEN separation_category_code IN ('SD', 'SE', 'SG') AND drp_indicator = 'N' THEN 'Retirement'
            WHEN separation_category_code IN ('SA', 'SB') AND drp_indicator = 'N' THEN 'Transfer Out'
            WHEN separation_category_code IN ('SC') AND drp_indicator = 'N' THEN 'Voluntary'
            WHEN separation_category_code IN ('SL') AND drp_indicator = 'N' THEN 'Other'
            ELSE 'Unexpected Condition'
        END AS separation_group
    FROM silver.separations
),
sep AS (
    SELECT
        occupational_series,
        COUNT(*) AS sep_ct_total,
        SUM(CASE WHEN separation_group = 'Voluntary' THEN 1 ELSE 0 END) AS sep_ct_voluntary,
        SUM(CASE WHEN separation_group = 'Transfer Out' THEN 1 ELSE 0 END) AS sep_ct_transfer
    FROM separations_grouped
    WHERE department = 'DEPARTMENT OF VETERANS AFFAIRS' AND nsftp_indicator = 'Y'
    GROUP BY occupational_series
),
occupational_retirement_report AS (
    SELECT
        d.occupational_series,
        COALESCE(e.emp_ct, 0) AS emp_ct,
        --COALESCE(e.emp_ret_exp_ct, 0) AS emp_ret_exp_ct,
        COALESCE(e.emp_ret_exp_pct, 0) AS emp_ret_exp_pct,
        COALESCE(s.sep_ct_total, 0) AS sep_ct_total,
        ROUND(100.0 * COALESCE(s.sep_ct_voluntary, 0) / NULLIF(e.emp_ct, 0), 1) AS voluntary_rate,
        ROUND(100.0 * COALESCE(a.acc_ct_total, 0) / NULLIF(COALESCE(s.sep_ct_total, 0), 0), 1) AS replacement_ratio
    FROM dimensions AS d -- CTE dimensions provides distinct set of dimensions selected across employment, and separations tables
    LEFT JOIN emp AS e ON d.occupational_series = e.occupational_series
    LEFT JOIN sep AS s ON d.occupational_series = s.occupational_series
    LEFT JOIN acc AS a ON d.occupational_series = a.occupational_series
)
SELECT
    occupational_series,
    emp_ct,
    emp_ret_exp_pct, -- retirement-exposure proxy percent
    sep_ct_total,
    voluntary_rate,
    replacement_ratio,
    CASE
        WHEN emp_ct < 100 THEN '99 Low headcount'
        --WHEN sep_ct_total < 20 THEN '99 <20 exits'
        WHEN emp_ret_exp_pct >= 30 AND replacement_ratio < 100 THEN '01 Priority'
        WHEN emp_ret_exp_pct >= 30 THEN '02 High exposure'
        ELSE '03 Monitor'
    END AS priority_flag
FROM occupational_retirement_report
ORDER BY priority_flag, emp_ret_exp_pct DESC, occupational_series;


CREATE VIEW gold.retirement_exposure_5yr AS
-- Retirement exposure report: Within 5 years of retirement
-- Constrained on only non seasonal, full time, permanent employee population
WITH dimensions AS (
    SELECT occupational_series FROM silver.employment
    UNION
    SELECT occupational_series FROM silver.separations
    UNION
    SELECT occupational_series FROM silver.accessions
),
/* Retirement exposure flags
   Age grain is only available in bands. The bands are expanded ~5 years to include those approaching eligibility.
   Thresholds are approximated as:
     - cond 1 (age 62 + 5 years) and cond 2 (age 60 + 20 years) -> 55-59 and older, with 0 or more service years
     - cond 3 (age 55 + 30 years) -> 50-54 and older, with 25 or more service years
*/ 
retirement_exposure AS (
    SELECT
        *,
        CASE
            WHEN age_bracket IN ('55-59', '60-64', '65 OR MORE') 
                AND length_of_service_years >= 0 THEN 1
            ELSE 0
        END AS elig_cond_1_2,
        CASE
            WHEN age_bracket IN ('50-54', '55-59', '60-64', '65 OR MORE') 
                AND length_of_service_years >= 25 THEN 1    
            ELSE 0
        END AS elig_cond_3,
        CASE
            WHEN (age_bracket IN ('55-59', '60-64', '65 OR MORE') AND length_of_service_years >= 0)
                OR (age_bracket IN ('50-54', '55-59', '60-64', '65 OR MORE') AND length_of_service_years >= 25)
                THEN 1
            ELSE 0
        END AS any_eligible
    FROM silver.employment
),
emp AS (
    SELECT
        occupational_series,
        COUNT(*) AS emp_ct,
        SUM(any_eligible) AS emp_ret_exp_ct,
        ROUND(100.0 * SUM(any_eligible) / NULLIF(COUNT(*), 0), 1) AS emp_ret_exp_pct
    FROM retirement_exposure
    WHERE department = 'DEPARTMENT OF VETERANS AFFAIRS' AND nsftp_indicator = 'Y'
    GROUP BY occupational_series
),
accessions_grouped AS (
    SELECT
        *,
        CASE
            WHEN accession_category_code IN ('AC', 'AD', 'AE') THEN 'New Hire'
            WHEN accession_category_code IN ('AA', 'AB') THEN 'Transfer In'
            ELSE 'Unexpected Condition'
        END AS accession_group
    FROM silver.accessions
),
acc AS ( 
    SELECT
        occupational_series,
        SUM(CASE WHEN accession_group = 'New Hire' THEN 1 ELSE 0 END) AS acc_ct_new_hire, -- count accession new hire
        SUM(CASE WHEN accession_group = 'Transfer In' THEN 1 ELSE 0 END) AS acc_ct_transfer, -- count accession transfer
        COUNT(*) AS acc_ct_total -- count accession transfer
    FROM accessions_grouped
    WHERE department = 'DEPARTMENT OF VETERANS AFFAIRS' AND nsftp_indicator = 'Y'
    GROUP BY occupational_series
),
-- CTE separations_grouped: Classifies separation categories into separation reason groups for aggregation
separations_grouped AS (
    SELECT
        *,
        CASE
            WHEN drp_indicator = 'Y' THEN 'Structural'
            WHEN separation_category_code IN ('SH', 'SJ') THEN 'Structural'
            WHEN separation_category_code IN ('SD', 'SE', 'SG') AND drp_indicator = 'N' THEN 'Retirement'
            WHEN separation_category_code IN ('SA', 'SB') AND drp_indicator = 'N' THEN 'Transfer Out'
            WHEN separation_category_code IN ('SC') AND drp_indicator = 'N' THEN 'Voluntary'
            WHEN separation_category_code IN ('SL') AND drp_indicator = 'N' THEN 'Other'
            ELSE 'Unexpected Condition'
        END AS separation_group
    FROM silver.separations
),
sep AS (
    SELECT
        occupational_series,
        COUNT(*) AS sep_ct_total,
        SUM(CASE WHEN separation_group = 'Voluntary' THEN 1 ELSE 0 END) AS sep_ct_voluntary,
        SUM(CASE WHEN separation_group = 'Transfer Out' THEN 1 ELSE 0 END) AS sep_ct_transfer
    FROM separations_grouped
    WHERE department = 'DEPARTMENT OF VETERANS AFFAIRS' AND nsftp_indicator = 'Y'
    GROUP BY occupational_series
),
occupational_retirement_report AS (
    SELECT
        d.occupational_series,
        COALESCE(e.emp_ct, 0) AS emp_ct,
        --COALESCE(e.emp_ret_exp_ct, 0) AS emp_ret_exp_ct,
        COALESCE(e.emp_ret_exp_pct, 0) AS emp_ret_exp_pct,
        COALESCE(s.sep_ct_total, 0) AS sep_ct_total,
        ROUND(100.0 * COALESCE(s.sep_ct_voluntary, 0) / NULLIF(e.emp_ct, 0), 1) AS voluntary_rate,
        ROUND(100.0 * COALESCE(a.acc_ct_total, 0) / NULLIF(COALESCE(s.sep_ct_total, 0), 0), 1) AS replacement_ratio
    FROM dimensions AS d -- CTE dimensions provides distinct set of dimensions selected across employment, and separations tables
    LEFT JOIN emp AS e ON d.occupational_series = e.occupational_series
    LEFT JOIN sep AS s ON d.occupational_series = s.occupational_series
    LEFT JOIN acc AS a ON d.occupational_series = a.occupational_series
)
SELECT
    occupational_series,
    emp_ct,
    emp_ret_exp_pct, -- retirement-exposure proxy percent
    sep_ct_total,
    voluntary_rate,
    replacement_ratio,
    CASE
        WHEN emp_ct < 100 THEN '99 Low headcount'
        --WHEN sep_ct_total < 20 THEN '99 <20 exits'
        WHEN emp_ret_exp_pct >= 30 AND replacement_ratio < 100 THEN '01 Priority'
        WHEN emp_ret_exp_pct >= 30 THEN '02 High exposure'
        ELSE '03 Monitor'
    END AS priority_flag
FROM occupational_retirement_report
ORDER BY priority_flag, emp_ret_exp_pct DESC, occupational_series;