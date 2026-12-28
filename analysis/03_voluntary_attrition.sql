/* Q3: Where is voluntary attrition highest, compared with the same occupations elsewhere in government?

Result:
Voluntary attrition rates by occupational series in VA are generally comparable to the same series elsewhere in government. A small number of series
show modestly higher rates, but the gaps are within the range expected from a single month of data. No series stands out as a clear retention priority
on the basis of May 2026 voluntary separations alone.


Workforce Data, unique identifiers:
  - decision: merge files on dimensions assuming each row represents a unique individual without overlap between accessions, separations, and employment
    with comment clearly stating the assumption in any results presented
  - further context: OPM Federal Workforce Data has taken steps to remove personally identifying information from data files provides, and as result
    there does not exist a unique identifier between files from which to track specific individuals. Still the data may be useful for purpose of analysis
    and insights suitable for portfolio experience

Separations, occupational_category sentinel values:
  - decision: backfill is a potential future enhancement, discussed further context within /scripts/silver/load_silver.sql
  - further context: On separations file occupational_category is populated for 2205 records. The field has sentinel values
    for rows with occupational_group or occupational_series data (14659 records of 17105 total). The hierarchy is many-to-many
    for some cases and chose to leave backfill to future enhancements as further discussed in the load_silver script. Fell into a
    nice-to-have label in queries in this question but work turned out beyond scope of the immediate project.

-----
Q3 (Diagnostic): "Where is voluntary attrition highest, compared with the same occupations elsewhere in government?"
Stakeholder → decision: Workforce Planning Director → which 3 to 5 occupations get a retention review (stay interviews, supervisor follow-up, special-rate requests).

Metrics:
quit_rate_pct = NSFTP quits (SC) ÷ NSFTP headcount × 100, per series within VA.
quit_rate_rest_of_gov_pct = the same series, all other departments.
95% interval: normal approximation, p ± 1.96·√(p(1−p)/n).
quit_rate_annualized_est_pct = monthly × 12 (labeled estimate).
voluntary_rate_pct = (SC + SD) ÷ NSFTP headcount.

Edge cases: series with no rest-of-government counterpart (benchmark NULL); fewer than 20 quits = DIRECTIONAL; DRP exits are separations but are coded by type (check how many DRP rows are SC).

Technique: like-for-like segmentation (series within department, vs the same series outside it), with uncertainty intervals and a minimum-n rule. A Simpson's-paradox check: compare department-level and series-level gaps.

Output: a ranked table and a dot plot with interval bars (VA rate vs rest-of-government marker). sql/08 Q3.

Trap: comparing VA's overall quit rate with government's and concluding "VA has a retention problem." VA's occupation mix (nurses, medical support) differs from government's, so the comparison has to be within series. Also: one month of quits is noisy. A 0.6% vs 0.4% gap on 1,500 people is inside the noise.
*/

/* ----------------------------------------------------------
Workforce report for voluntary separation analysis
------------------------------------------------------------- */

/* Workforce report adjustments for occupation dimensions and filter on department of VA */

SELECT * FROM silver.employment LIMIT 10;

-- It would be nice to include occupational_category as a further description of occupational_series as hierarchy exists.
-- Observation: On separations file occupational_category is populated for 2205 records
-- The field has sentinel values for rows with occupational_group or occupational_series data (14659 records of 17105 total)
-- decision: backfill is a potential future enhancement, discussed further context within /scripts/silver/load_silver.sql
SELECT *
FROM silver.separations
WHERE occupational_category = 'NO DATA REPORTED'
    AND occupational_series <> 'NO DATA REPORTED'



-- CTE dimensions: prepares complete and distinct (UNION) set of dimension values across employment, separations, and accessions.
-- Starting from this set and left-joining aggregares ensures dimensions present in only one or two files are not dropped.
-- The workforce report is intended to scale to include additional dimensions for further analysis (e.g. department, occupational dims)
WITH dimensions AS (
    SELECT occupational_series FROM silver.employment
    UNION
    SELECT occupational_series FROM silver.separations
),
emp AS (
    SELECT
        occupational_series,
        SUM(CASE WHEN department = 'DEPARTMENT OF VETERANS AFFAIRS' THEN 1 ELSE 0 END) AS va_emp_ct,
        COUNT(*) AS all_emp_ct,
        ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER(), 1) AS emp_pct
    FROM silver.employment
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
        SUM(CASE WHEN department = 'DEPARTMENT OF VETERANS AFFAIRS' THEN 1 ELSE 0 END) AS va_sep_ct,
        COUNT(*) AS all_sep_ct
    FROM separations_grouped
    WHERE separation_group = 'Voluntary'
    GROUP BY occupational_series
),
voluntary_report AS (
    SELECT
        d.occupational_series,
        COALESCE(e.va_emp_ct, 0) AS va_emp_ct,
        COALESCE(s.va_sep_ct, 0) AS va_voluntary_ct,
        ROUND( 100.0 * COALESCE(s.va_sep_ct, 0) / NULLIF(COALESCE(e.va_emp_ct, 0), 0), 2) AS va_voluntary_pct,
        COALESCE(e.all_emp_ct, 0) - COALESCE(e.va_emp_ct, 0) AS rest_emp_ct,
        COALESCE(s.all_sep_ct, 0) - COALESCE(s.va_sep_ct, 0) AS rest_voluntary_ct,
        ROUND( 100.0 * (COALESCE(s.all_sep_ct, 0) - COALESCE(s.va_sep_ct, 0)) / NULLIF((COALESCE(e.all_emp_ct, 0) - COALESCE(e.va_emp_ct, 0)), 0), 2) AS rest_voluntary_pct
    FROM dimensions AS d -- CTE dimensions provides distinct set of dimensions selected across employment, and separations tables
    LEFT JOIN emp AS e ON d.occupational_series = e.occupational_series
    LEFT JOIN sep AS s ON d.occupational_series = s.occupational_series
    ORDER BY va_voluntary_ct DESC
)
SELECT
    occupational_series,
    va_emp_ct,
    va_voluntary_ct,
    va_voluntary_pct,
    rest_emp_ct,
    rest_voluntary_pct,
    ROUND(va_voluntary_pct - rest_voluntary_pct, 2) AS rate_gap,
    CASE
        WHEN va_voluntary_ct < 20 THEN '<20 Count'
        ELSE 'Ok'
    END AS volume_flag
FROM voluntary_report
ORDER BY volume_flag DESC NULLS LAST, rate_gap DESC;
