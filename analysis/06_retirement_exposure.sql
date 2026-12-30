/* Q6: Which occupations face the biggest retirement gap over the next five years, and where do we start knowledge transfer and hiring?

Next steps:
- Build queries to look over age bands and service and consider reasonable proxy for retirement eligibility criteria
- Document decisions for retirement eligibility criteria, age, and service
- Build out initial analysis logic
- Borrow from 05_replacement_by_occupation query as it is already close to output needed for this analysis


Retirement eligibility, proxy for FERS eligibility:
  - decision: What eligibility criteria can we build here?
  - further context: FERS (Federal Employees Retirement System) is the primary retirement plan for most federal civilian employees hired after 1983.
    Eligibility for an immediate unreduced annuity is based on age + years of creditable service. The primary eligibility criteria are:
      * Age 62 with 5 years
      * Age 60 with 20 years
      * Minimum Retirement Age (MRA) with 30 years
        (MRA ranges from 55-57 depending on birth year, commonly 56-57 for current workforce)

Minimum Retirement Age (MRA):
  - decision: Assume 55 for minimum retirement age (MRA)
  - further context: For eligibility criteria based on MRA the age can range from 55-57 is based on workforce. We are interested in the oldest
    cases within the workforce, thus it reasons that they are the cohort with the oldest birth date and likely to meet age-55 criteria. This is also
    the more conservative estimate when it is better to plan than to be surprised by higher retirement rates than expected.

Retirement eligibility within 5 years, condition 1 and 2:
  - decision: Select condition 1 on age 55-59 or greater, with (5 - 5 = 0) any length of service years. Condition 2 fits entirely within this selection.
  - further context: The age_brackets constrain data on closest relevant bands: 55-59, 60-64, 65+ or more
    The grain for service is known at the row level, age is bucketed. Interpolating the age portion does not produce a clean join condition.
    Therefore within the constraints of this analysis it is better to collapse conditions 1 and 2 on the 55-59 or greater age band.
    Without the age differentiation condition 2 fits entirely within the condition 1 service selection.

Retirement eligibility within 5 years, condition 3:
  - decision: Select for condition 3 is age 50-54 or greater, with (30 - 5 = 25) 25 length of service years.
  - further context: Closest fit of minimum retirement age (MRA) to the age_buckets grain in available data.


Length of service is a proxy for creditable service (includes civilian federal service and qualifying military service where applicable). Any calculation
of final FERS eligibility would be confirmed by individual review of age and service records. This analysis uses the public-file fields given as a suitable
proxy for analysis scope.

Personal information is suppressed within OPM Federal Workforce Data. Age bands are provided.

Replacement ratio:
  - decision: Assume the May 2026 total inflow / total outflow replacement ratio (from Q5) as a directional proxy for recent replacement behavior
  - further context: Single month headcount inflow and outflow can be highly variable. Within the scope of this single-snapshot project the May ratio is
    the available signal and is used only for relative ranking alongside retirement exposure.
  
  
Separations, length_of_service_years NULL values:
  - decision: excluding NULL length_of_service_years from service band metrics
  - further context: There are 34 rows (of ~17k) in separations data with NULL length of service. Because this is a small number <1% excluding these records.

Employment, length_of_service_years outliers:
  - decision: leaving outliers in the data selected for this analysis metrics, small number in count aggregations
  - further context: Within employment file seeing 3 outliers greater than 70 years of service, largest value being 79.6. Big numbers in there.

Notes to clean up:
“Retirement exposure is estimated with a FERS-style proxy using age-band lower bounds and length of service (approximating 62/5, 60/20, and MRA/30). 
Exact eligibility would require precise birth dates and official service computation dates, which are not in the public file.”

-----
Q6 (Decision): "Which occupations face the biggest retirement gap over the next five years, and where do we start knowledge transfer and hiring?"

Stakeholder → decision: CHCO → the top-10 occupation list in the workforce plan, each assigned an action (knowledge-transfer pilot, targeted hiring, or monitor).

Metrics:
pct_ret_eligible_5y: share of on-board employees whose FERS status in 5 years is ELIGIBLE. This is the conservative floor. pct_ret_eligible_5y_upper adds POSSIBLY. (Rules are in the silver decision log: 62+5, 60+20, MRA+30, using the bracket's lower age bound.)
voluntary_rate_pct (current pull).
hires_per_separation (replacement).
gap_risk_score = the average of three percentile ranks among VA series with ≥1,000 NSFTP: exposure ↑, pull ↑, and replacement ↓ (inverted).

Sensitivity: the score recomputed without pull, and without replacement.

Edge cases: special-provision occupations (law enforcement, firefighters, air traffic) retire earlier than modeled, so they are under-flagged; note them. Ties and series near the size threshold also need care.

Technique: transparent multi-criteria ranking (percent_rank, NTILE quartiles) with a sensitivity check: does the top 10 survive dropping a component? 
Optional: retirement take-up = monthly retirements ÷ currently ELIGIBLE, which turns "eligible" into "likely to leave."

Output: a ranked table (top 15, quartile 1 highlighted) and a 2×2 scatter (x = 5-year eligibility, y = hires per separation, bubble = headcount). This is the centerpiece memo chart. sql/08 Q6.

Trap: equating "eligible" with "leaving." Most eligible employees don't retire in a given year. Without the take-up rate, a high-eligibility series with a low take-up rate is over-ranked. The equal weights are a choice: say why, and show the sensitivity result.


*/

/* ----------------------------------------------------------
Look over age bands, service, from perspective of retirement eligibility
------------------------------------------------------------- */

-- Convenience to quickly look over data
SELECT * FROM silver.employment LIMIT 10;
SELECT * FROM silver.separations LIMIT 10;


-- Counts by age_bands (total federal and department of VA)
SELECT
    age_bracket,
    COUNT(*) AS total_count,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS total_pct,
    SUM(CASE WHEN department = 'DEPARTMENT OF VETERANS AFFAIRS' THEN 1 ELSE 0 END) AS va_count,
    ROUND(100.0 * SUM(CASE WHEN department = 'DEPARTMENT OF VETERANS AFFAIRS' THEN 1 ELSE 0 END) /
        SUM(SUM(CASE WHEN department = 'DEPARTMENT OF VETERANS AFFAIRS' THEN 1 ELSE 0 END)) OVER(), 1) AS va_pct
FROM silver.employment
GROUP BY age_bracket;

/* Retirement eligibility planning

Build each of the three conditions in turn.
We are interested of those meeting the retirement criteria within the next 5 years.

Condition 1: Age 62 - 5 = 57 or greater; 5 - 5 = 0 or more length of service years (Age 62 with 5 years)
Condition 2: Age 60 - 5 = 55 or greater; 20 - 5 = 15 or more length of service years (Age 60 with 20 years)

The age_brackets constrain data on closest relevant bands: 55-59, 60-64, 65+ or more
The grain differs between service known at the row level, and age is not. Interpolating the age portion does not produce a clean join condition.
Therefore within the constraints of this analysis it is better to collapse conditions 1 and 2 on the 55-59 or greater age band.

Rereirement eligibility, condition 1 and 2:
* decision: Condition 1 will be age 55-59 or greater, with (5 - 5 = 0) any length of service years. Condition 2 fits entirely within selection for condition 1.


Condition 3: Age 56 - 5 = 51 or greater; 30 - 5 = 25 or more length of service years (MRA (55) with 30 years)
* decision: Condition 3 will be age 50-54 or greater, with 25 or more length of service years

*/

-- Quick look at total counts for the developed eligibility condition 1 (with 2), and condition 3
SELECT
    age_bracket,
    COUNT(*) AS total_count,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS total_pct,
    SUM(CASE WHEN department = 'DEPARTMENT OF VETERANS AFFAIRS' THEN 1 ELSE 0 END) AS va_count,
    ROUND(100.0 * SUM(CASE WHEN department = 'DEPARTMENT OF VETERANS AFFAIRS' THEN 1 ELSE 0 END) /
        SUM(SUM(CASE WHEN department = 'DEPARTMENT OF VETERANS AFFAIRS' THEN 1 ELSE 0 END)) OVER(), 1) AS va_pct,
    SUM(CASE WHEN age_bracket IN ('55-59', '60-64', '65 OR MORE') THEN 1 ELSE 0 END) AS elig_cond_1_2, -- crude look at total federal counts for eligibility condition 1 (and 2)
    SUM(CASE WHEN age_bracket IN ('50-54', '55-59', '60-64', '65 OR MORE') AND
        length_of_service_years >= 25 THEN 1 ELSE 0 END) AS elig_cond_3 -- crude look at total federal counts of greater than 25 svc years, proxy for condition 3
FROM silver.employment
GROUP BY age_bracket;


/* ----------------------------------------------------------
Retirement exposure report
------------------------------------------------------------- */


/* Development plan:
- Starting from the report developed in 05_replacement_by_occupation
- In a CTE build out the conditions for selecting eligibility for conditions 1 (with 2), and condition 3 from employment data. This allows counting on those objects.
- Look over output by occupation series
- Decide any additional criteria relevant to flag areas for focus on hiring or retention around potential gaps

*/

-- Retirement exposure report: Within 5 years of retirement
-- 45 occupational_series flagged. Too wide a look for setting priority, narrowing in on immediate retirement eligibility risk next.

-- With initial query constrained on <20 separations related to the replacement_ratio. We are concerned with identifying retirement exposure with this
-- query. Removing the <20 separations constraint makes sense because the replacement ratio is a reference and not the core story.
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
    WHERE department = 'DEPARTMENT OF VETERANS AFFAIRS'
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
    WHERE department = 'DEPARTMENT OF VETERANS AFFAIRS'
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
    WHERE department = 'DEPARTMENT OF VETERANS AFFAIRS'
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
        WHEN emp_ret_exp_pct >= 30 AND replacement_ratio < 100 THEN '01 Priority'
        WHEN emp_ret_exp_pct >= 30 THEN '02 High exposure'
        ELSE '03 Monitor'
    END AS priority_flag
FROM occupational_retirement_report
ORDER BY priority_flag, occupational_series;




-- Retirement eligibility report: Immediate eligibility
-- 6 occupational_series flagged. More realistic selection to narrow in on.
-- This look still has seasonal or part-time non-permanent work in it. Filtering out those non permanent employees next.
WITH dimensions AS (
    SELECT occupational_series FROM silver.employment
    UNION
    SELECT occupational_series FROM silver.separations
    UNION
    SELECT occupational_series FROM silver.accessions
),
/* Retirement exposure flags
   Age grain is only available in bands. The bands are not expanded to check cohort immediately eligible for retirement.
   Thresholds are approximated as:
     - cond 1 (age 62 + 5 years) and cond 2 (age 60 + 20 years) -> 60-64 and older, with 5 or more service years
     - cond 3 (age 55 + 30 years) -> 55-59 and older, with 30 or more service years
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
    WHERE department = 'DEPARTMENT OF VETERANS AFFAIRS'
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
    WHERE department = 'DEPARTMENT OF VETERANS AFFAIRS'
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
    WHERE department = 'DEPARTMENT OF VETERANS AFFAIRS'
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
ORDER BY priority_flag, occupational_series;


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