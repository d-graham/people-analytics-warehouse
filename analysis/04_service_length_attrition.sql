/* Q4: Are we losing people early, before they're fully productive?

Separations, length_of_service_years NULL values:
  - decision: excluding NULL length_of_service_years from service band metrics
  - further context: There are 34 rows (of ~17k) in separations data with NULL length of service. Because this is a small number <1% excluding these records.

Employment, length_of_service_years outliers:
  - decision: leaving outliers in the data selected for this analysis metrics, small number in count aggregations
  - further context: Within employment file seeing 3 outliers greater than 70 years of service, largest value being 79.6. Big numbers in there.

-----
Q4 (Diagnostic): "Are we losing people early, before they're fully productive?"

Stakeholder → decision: CHCO + Workforce Planning → whether to put retention money into onboarding and first-year supervision vs mid-career or retirement-stage programs.

Metrics:
first_year_quit_rate_pct (proxy) = NSFTP quits with LOS < 1 ÷ NSFTP on board with LOS < 1.
pct_quits_first_year = quits with LOS < 1 ÷ all NSFTP quits.
The quit rate and the share of quits vs the share of headcount by los_band (<1, 1–2, 3–4, 5–9, 10–19, 20–29, 30+).
Edge cases: LOS counts total federal plus military service, not time in the current job. A transfer-in or rehire carries prior service (accession LOS medians: AC 0.3 yrs, AA 11.5 yrs). LOS NULL is 42 employment rows and 34 separations.

Technique: a tenure-band rate table that compares each band's share of quits with its share of headcount (concentration index), repeated by occupational category or grade band.

Output: a paired bar chart (share of quits vs share of headcount by LOS band). sql/08 Q4.

Trap: calling this "first-year attrition." Without person IDs it is "attrition among people with <1 year of federal service." The denominator is survivors on May 31, not a hire cohort. Say "proxy" every time.
*/

/* ----------------------------------------------------------
Workforce report by length of service analysis
------------------------------------------------------------- */

/* Starting with classification by length of service */

SELECT * FROM silver.employment LIMIT 10;
SELECT * FROM silver.separations LIMIT 10;

-- Validate length_of_service_years data is satisfactory for classification use and clean up

-- Observed service length is read in as text, 34 NULLs, no sentinel values
-- action: went over to silver DDL and recast service as NUMERIC
SELECT
    length_of_service_years,
    COUNT(*)
FROM silver.separations
GROUP BY length_of_service_years
ORDER BY length_of_service_years;

-- Observed service length is read in as text, 34 NULLs, no sentinel values (not a typo employment and separations files had precisely 34 NULLs each)
-- action: went over to silver DDL and recast service as NUMERIC
-- note seeing an outliers of  over 70 years length of service, highest being 79.6. Wild. Small number that would not impact this analysis so leaving in.
SELECT
    length_of_service_years,
    COUNT(*)
FROM silver.employment
GROUP BY length_of_service_years
ORDER BY length_of_service_years;

-- Out of curiosity queried those outlier cases aiming for above 65 years of service
-- Turns out the 79.6 years of service is a secretary in administation in Department of Veterans Affairs. Maybe? Plausible? Age bracket 65 or more checks out.
SELECT *
FROM silver.employment
WHERE length_of_service_years > 65

-- For completeness looking over accessions service fact value as well though I do not intend to work with it in this question analysis
-- Observed service length is read in as text, 34 NULLs, no sentinel values (not a typo employment and separations files had precisely 34 NULLs each)
-- action: went over to silver DDL and recast service as NUMERIC
SELECT
    length_of_service_years,
    COUNT(*)
FROM silver.accessions
GROUP BY length_of_service_years
ORDER BY length_of_service_years;


-- Classify service bands (<1, 1–2, 3–4, 5–9, 10–19, 20–29, 30+).
SELECT
    CASE
        WHEN length_of_service_years < 1.0 THEN '00 to <01'
        WHEN length_of_service_years < 3.0 THEN '01 to <03'
        WHEN length_of_service_years < 5.0 THEN '03 to <05'
        WHEN length_of_service_years < 10.0 THEN '05 to <10'
        WHEN length_of_service_years < 20.0 THEN '10 to <20'
        WHEN length_of_service_years < 30.0 THEN '20 to <30'
        WHEN length_of_service_years < 120.0 THEN '30+'
        WHEN length_of_service_years IS NULL THEN NULL
        ELSE 'Unexpected condition'
    END AS service_bands,
    COUNT(*)
FROM silver.separations
GROUP BY service_bands


-- Pulling in CTE classification for separation reason groups developed in 02a_separations. This will allow filtering on voluntary separations in counts.
WITH separations_grouped AS (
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
        END AS separation_group,
        CASE
            WHEN length_of_service_years < 1.0 THEN '00 to <01'
            WHEN length_of_service_years < 3.0 THEN '01 to <03'
            WHEN length_of_service_years < 5.0 THEN '03 to <05'
            WHEN length_of_service_years < 10.0 THEN '05 to <10'
            WHEN length_of_service_years < 20.0 THEN '10 to <20'
            WHEN length_of_service_years < 30.0 THEN '20 to <30'
            WHEN length_of_service_years < 120.0 THEN '30+'
            WHEN length_of_service_years IS NULL THEN NULL
            ELSE 'Unexpected Condition'
        END AS service_bands
    FROM silver.separations
)
SELECT
    service_bands,
    --SUM(CASE WHEN department = 'DEPARTMENT OF VETERANS AFFAIRS' THEN 1 ELSE 0 END) AS va_sep_ct,
    COUNT(*) AS sep_vol_ct
FROM separations_grouped
WHERE separation_group = 'Voluntary'
GROUP BY service_bands


-- Building out the employee service bands to bring counts for separations and employment headcount together
WITH service_values AS (
    -- Provides structure to display all classifications in output report (if case count is 0 from data source)
    SELECT service_bands FROM (VALUES
        ('00 to <01'),
        ('01 to <03'),
        ('03 to <05'),
        ('05 to <10'),
        ('10 to <20'),
        ('20 to <30'),
        ('30+')
    ) AS t(service_bands)
), employment_bands AS (
    SELECT
        CASE
            WHEN length_of_service_years < 1.0 THEN '00 to <01'
            WHEN length_of_service_years < 3.0 THEN '01 to <03'
            WHEN length_of_service_years < 5.0 THEN '03 to <05'
            WHEN length_of_service_years < 10.0 THEN '05 to <10'
            WHEN length_of_service_years < 20.0 THEN '10 to <20'
            WHEN length_of_service_years < 30.0 THEN '20 to <30'
            WHEN length_of_service_years < 120.0 THEN '30+'
            WHEN length_of_service_years IS NULL THEN NULL
            ELSE 'Unexpected Condition'
        END AS service_bands,
        COUNT(*) AS emp_ct
    FROM silver.employment
    GROUP BY service_bands
),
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
        END AS separation_group,
        CASE
            WHEN length_of_service_years < 1.0 THEN '00 to <01'
            WHEN length_of_service_years < 3.0 THEN '01 to <03'
            WHEN length_of_service_years < 5.0 THEN '03 to <05'
            WHEN length_of_service_years < 10.0 THEN '05 to <10'
            WHEN length_of_service_years < 20.0 THEN '10 to <20'
            WHEN length_of_service_years < 30.0 THEN '20 to <30'
            WHEN length_of_service_years < 120.0 THEN '30+'
            WHEN length_of_service_years IS NULL THEN NULL
            ELSE 'Unexpected condition'
        END AS service_bands
    FROM silver.separations
),
sep_vol AS (
    SELECT
        service_bands,
        --SUM(CASE WHEN department = 'DEPARTMENT OF VETERANS AFFAIRS' THEN 1 ELSE 0 END) AS va_sep_ct,
        COUNT(*) AS sep_vol_ct
    FROM separations_grouped
    WHERE separation_group = 'Voluntary'
    GROUP BY service_bands
)
SELECT
    sv.service_bands AS service_bands,
    COALESCE(e.emp_ct, 0) AS emp_ct,
    ROUND(100.0 * COALESCE(e.emp_ct, 0)/ SUM(COALESCE(e.emp_ct, 0)) OVER(), 1) AS emp_pct,
    COALESCE(s.sep_vol_ct, 0) AS sep_vol_ct,
    ROUND(100.0 * COALESCE(s.sep_vol_ct, 0) / SUM(COALESCE(s.sep_vol_ct, 0)) OVER(), 1) AS sep_vol_pct
FROM service_values AS sv
LEFT JOIN employment_bands AS e ON sv.service_bands = e.service_bands
LEFT JOIN sep_vol AS s ON sv.service_bands = s.service_bands
ORDER BY sv.service_bands;


/* Exploring nsftp_indicator on voluntary separations by service bands report */

-- For nsftp_indicator = 'Y' filter
WITH service_values AS (
    -- Provides structure to display all classifications in output report (if case count is 0 from data source)
    SELECT service_bands FROM (VALUES
        ('00 to <01'),
        ('01 to <03'),
        ('03 to <05'),
        ('05 to <10'),
        ('10 to <20'),
        ('20 to <30'),
        ('30+')
    ) AS t(service_bands)
), employment_bands AS (
    SELECT
        CASE
            WHEN length_of_service_years < 1.0 THEN '00 to <01'
            WHEN length_of_service_years < 3.0 THEN '01 to <03'
            WHEN length_of_service_years < 5.0 THEN '03 to <05'
            WHEN length_of_service_years < 10.0 THEN '05 to <10'
            WHEN length_of_service_years < 20.0 THEN '10 to <20'
            WHEN length_of_service_years < 30.0 THEN '20 to <30'
            WHEN length_of_service_years < 120.0 THEN '30+'
            WHEN length_of_service_years IS NULL THEN NULL
            ELSE 'Unexpected Condition'
        END AS service_bands,
        COUNT(*) AS emp_ct
    FROM silver.employment
    WHERE nsftp_indicator = 'Y'
    GROUP BY service_bands
),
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
        END AS separation_group,
        CASE
            WHEN length_of_service_years < 1.0 THEN '00 to <01'
            WHEN length_of_service_years < 3.0 THEN '01 to <03'
            WHEN length_of_service_years < 5.0 THEN '03 to <05'
            WHEN length_of_service_years < 10.0 THEN '05 to <10'
            WHEN length_of_service_years < 20.0 THEN '10 to <20'
            WHEN length_of_service_years < 30.0 THEN '20 to <30'
            WHEN length_of_service_years < 120.0 THEN '30+'
            WHEN length_of_service_years IS NULL THEN NULL
            ELSE 'Unexpected condition'
        END AS service_bands
    FROM silver.separations
),
sep_vol AS (
    SELECT
        service_bands,
        --SUM(CASE WHEN department = 'DEPARTMENT OF VETERANS AFFAIRS' THEN 1 ELSE 0 END) AS va_sep_ct,
        COUNT(*) AS sep_vol_ct
    FROM separations_grouped
    WHERE separation_group = 'Voluntary'
        AND nsftp_indicator = 'Y'
    GROUP BY service_bands
)
SELECT
    sv.service_bands AS service_bands,
    COALESCE(e.emp_ct, 0) AS emp_ct,
    ROUND(100.0 * COALESCE(e.emp_ct, 0)/ SUM(COALESCE(e.emp_ct, 0)) OVER(), 1) AS emp_pct,
    COALESCE(s.sep_vol_ct, 0) AS sep_vol_ct,
    ROUND(100.0 * COALESCE(s.sep_vol_ct, 0) / SUM(COALESCE(s.sep_vol_ct, 0)) OVER(), 1) AS sep_vol_pct
FROM service_values AS sv
LEFT JOIN employment_bands AS e ON sv.service_bands = e.service_bands
LEFT JOIN sep_vol AS s ON sv.service_bands = s.service_bands
ORDER BY sv.service_bands;




/* Notes to pick up later for documentation
A band that is ~2–8 % of the workforce accounting for ~10–17 % of voluntary quits is a clear
concentration, not noise. It supports the original Q4 framing: early-tenure (proxy first-year / early-career)
voluntary attrition is elevated relative to the size of those groups.

How to state it
“Among NSFTP employees, the <1 and 1–<3 year bands show a materially higher share of voluntary
separations than of headcount. This is consistent with elevated early-career attrition and is large enough
to warrant attention to onboarding and first-year retention, while recognizing that some early elevation is
normal and that the figures are a single-month proxy.”

You do not need further statistical tests for the portfolio. The share comparison itself is the signal.

Tasks open:
Clean up notes
Consider look at Department of VA alone also
*/