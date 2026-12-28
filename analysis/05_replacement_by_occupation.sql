/* Q5: In the largest occupations, are hires keeping pace with people who leave?

Separations, length_of_service_years NULL values:
  - decision: excluding NULL length_of_service_years from service band metrics
  - further context: There are 34 rows (of ~17k) in separations data with NULL length of service. Because this is a small number <1% excluding these records.

Employment, length_of_service_years outliers:
  - decision: leaving outliers in the data selected for this analysis metrics, small number in count aggregations
  - further context: Within employment file seeing 3 outliers greater than 70 years of service, largest value being 79.6. Big numbers in there.

-----
Q5 (Diagnostic): "In our largest occupations, are hires keeping pace with exits?"

Stakeholder → decision: Budget Office + Workforce Planning → where hiring capacity (and the funding for it) is short of replacement need.

Metrics:
hires_per_separation = new hires (AC, AD, AE; all populations) ÷ all separations, per series.
net_change = accessions − separations.
Report transfers_in and transfers_out alongside.

Status: SHRINKING FAST (<0.5), SHRINKING (<1), HOLDING OR GROWING (≥1), DIRECTIONAL (<20 exits).
Edge cases: a series with exits but no hires (ratio 0), or hires but no exits (ratio NULL). Non-NSFTP (seasonal/temporary) hires are 15.3% of VA's May accessions vs 56.5% in the rest of government, so check work_schedule_code before comparing VA with other departments.
Technique: a multi-fact join at the department × series grain (the FULL JOIN of headcount, separations, and accessions aggregates in gold.report_workforce), then replacement classification.

Output: a diverging bar chart of net change by series, colored by replacement status. sql/08 Q5.

Trap: reading one month of hiring as the hiring rate. Hiring is lumpy (academic cycles, freezes, batch onboarding), and some VA occupations may show near-zero May hiring for administrative reasons. Treat ratios as "May signal, confirm with more months" and say so.
*/

/* ----------------------------------------------------------
Workforce report by length of service analysis
------------------------------------------------------------- */

/* Starting with classification by length of service */

SELECT * FROM silver.employment LIMIT 10;
SELECT * FROM silver.separations LIMIT 10;

-- Starting from '03_voluntary_attrition' report then modifying to bring in accessions


WITH dimensions AS (
    SELECT occupational_series FROM silver.employment
    UNION
    SELECT occupational_series FROM silver.separations
    UNION
    SELECT occupational_series FROM silver.accessions
),
emp AS (
    SELECT
        occupational_series,
        SUM(CASE WHEN department = 'DEPARTMENT OF VETERANS AFFAIRS' THEN 1 ELSE 0 END) AS emp_ct
        --COUNT(*) AS all_emp_ct,
        --ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER(), 1) AS emp_pct
    FROM silver.employment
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
        SUM(CASE WHEN separation_group = 'Transfer Out' THEN 1 ELSE 0 END) AS sep_ct_transfer
    FROM separations_grouped
    WHERE department = 'DEPARTMENT OF VETERANS AFFAIRS'
    GROUP BY occupational_series
),
occupational_pace_report AS (
    SELECT
        d.occupational_series,
        COALESCE(e.emp_ct, 0) AS emp_ct,
        COALESCE(a.acc_ct_new_hire, 0) AS acc_ct_external,
        COALESCE(a.acc_ct_transfer, 0) AS acc_ct_xfer_in,
        COALESCE(a.acc_ct_total, 0) AS acc_ct_total,
        COALESCE(s.sep_ct_total, 0) - COALESCE(s.sep_ct_transfer, 0) AS sep_ct_external,        
        COALESCE(s.sep_ct_transfer, 0) AS sep_ct_xfer_out,
        COALESCE(s.sep_ct_total, 0) AS sep_ct_total,
        COALESCE(a.acc_ct_total, 0) - COALESCE(s.sep_ct_total, 0) AS net_change,
        ROUND(100.0 * COALESCE(a.acc_ct_total, 0) / NULLIF(COALESCE(s.sep_ct_total, 0), 0), 1) AS replacement_ratio
    FROM dimensions AS d -- CTE dimensions provides distinct set of dimensions selected across employment, and separations tables
    LEFT JOIN emp AS e ON d.occupational_series = e.occupational_series
    LEFT JOIN sep AS s ON d.occupational_series = s.occupational_series
    LEFT JOIN acc AS a ON d.occupational_series = a.occupational_series
)
SELECT
    occupational_series,
    emp_ct,
    acc_ct_external,
    acc_ct_xfer_in,
    acc_ct_total,
    sep_ct_external,
    sep_ct_xfer_out,
    sep_ct_total,
    net_change,
    ROUND(100.0 * (emp_ct::NUMERIC / NULLIF(emp_ct - net_change, 0) - 1), 1) AS emp_pct_change,
    replacement_ratio,
    CASE
        WHEN sep_ct_total < 20 THEN '<20 exits'
        WHEN replacement_ratio < 50 THEN 'Shrinking Fast (<50%)'
        WHEN replacement_ratio < 100 THEN 'Shrinking (<100%)'        
        ELSE 'Holding or Growing (>=100%)'
    END AS occ_status
FROM occupational_pace_report
ORDER BY occ_status DESC NULLS LAST, replacement_ratio;

