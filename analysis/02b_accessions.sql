/* Q2: How many people joined and left in May, and why did they leave?

Workforce Data, unique identifiers:
  - decision: merge files on dimensions assuming each row represents a unique individual without overlap between accessions, separations, and employment
    with comment clearly stating the assumption in any results presented
  - further context: OPM Federal Workforce Data has taken steps to remove personally identifying information from data files provides, and as result
    there does not exist a unique identifier between files from which to track specific individuals. Still the data may be useful for purpose of analysis
    and insights suitable for portfolio experience

Accessions, past effective dates:
  - decision: No special handling beyond a call out for past accessions.
  - further context: Past personnel action effective dates appear reasonable, it is normal for there to be a delay for some accessions to appear in data systems
    (e.g. admin processing delay, corrections, or delayed submission of action to EHRI). No trend observed in type of accessions reason correlated with late dates.

Accessions, past effective dates (metrics considerations):
  - decision: Include past effective dates in accessions metrics
  - further context: About ~1.8% of May 2026 separations reported in May occurred earlier than May/April 2026. These are retained so workforce metrics reflect
    the data available at the time of reporting. Past dated accessions are less common than past dated separations.

*/

/* ----------------------------------------------------------
Prepare Accessions data for exploration and further analysis
------------------------------------------------------------- */

/* Inspect accessions fields to develop classifications that may be useful */

SELECT * FROM silver.accessions LIMIT 100;


-- Exploring accession_cateogies for consideration of grouping accessions for aggregation
SELECT
    accession_category,
    accession_category_code,
    COUNT(*) AS acc_ct
FROM silver.accessions
GROUP BY accession_category, accession_category_code
ORDER BY accession_category_code;

-- Looking at nsftp_indicator by accession categories
SELECT
    accession_category,
    accession_category_code,
    nsftp_indicator,
    COUNT(*) AS acc_ct
FROM silver.accessions
GROUP BY accession_category, accession_category_code, nsftp_indicator
ORDER BY nsftp_indicator, accession_category_code;

-- Exploring nsftp_indicator by appointment_type for accessions, get a better understanding of what sort of seasonal or less than full time roles are in the file
SELECT
    accession_category,
    accession_category_code,
    nsftp_indicator,
    appointment_type,
    COUNT(*) AS acc_ct
FROM silver.accessions
GROUP BY accession_category, accession_category_code, nsftp_indicator, appointment_type
ORDER BY nsftp_indicator, accession_category_code;

/* Apply accession classification and structure query to support aggregation */

-- Classifying accession_category and looking at high level counts
WITH accessions_grouped AS (
    SELECT
        *,
        CASE
            WHEN accession_category_code IN ('AC', 'AD', 'AE') THEN 'New Hire'
            WHEN accession_category_code IN ('AA', 'AB') THEN 'Transfer In'
            ELSE 'Unexpected Condition'
        END AS accession_group
    FROM silver.accessions
)
SELECT
    accession_group,
    COUNT(*) AS count_accessions,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct_total_accessions
FROM accessions_grouped
GROUP BY accession_group
ORDER BY pct_total_accessions DESC;


-- Query uses accession group classifications to begin aggregating counts
-- Results in a structure that can be used to start exploring accession reasons by dimension
WITH accessions_grouped AS (
    SELECT
        *,
        CASE
            WHEN accession_category_code IN ('AC', 'AD', 'AE') THEN 'New Hire'
            WHEN accession_category_code IN ('AA', 'AB') THEN 'Transfer In'
            ELSE 'Unexpected Condition'
        END AS accession_group
    FROM silver.accessions
)
SELECT
    COUNT(*) AS count_accessions,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct_total_accessions,
    SUM(CASE WHEN accession_group = 'New Hire' THEN 1 ELSE 0 END) AS count_acc_new_hire, -- count accession new hire
    SUM(CASE WHEN accession_group = 'Transfer In' THEN 1 ELSE 0 END) AS count_acc_transfer -- count accession transfer
FROM accessions_grouped
ORDER BY pct_total_accessions DESC;

-- Query brings in dimension 'Department' resulting in first sense of accession counts across federal workforce by department
WITH accessions_grouped AS (
    SELECT
        *,
        CASE
            WHEN accession_category_code IN ('AC', 'AD', 'AE') THEN 'New Hire'
            WHEN accession_category_code IN ('AA', 'AB') THEN 'Transfer In'
            ELSE 'Unexpected Condition'
        END AS accession_group
    FROM silver.accessions
)
SELECT
    department,
    COUNT(*) AS count_accessions,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct_total_accessions,
    SUM(CASE WHEN accession_group = 'New Hire' THEN 1 ELSE 0 END) AS count_acc_new_hire, -- count accession new hire
    SUM(CASE WHEN accession_group = 'Transfer In' THEN 1 ELSE 0 END) AS count_acc_transfer, -- count accession transfer
    ROUND( 100.0 * SUM(CASE WHEN accession_group = 'New Hire' THEN 1 ELSE 0 END) / COUNT(*), 2) AS pct_new_hire,
    ROUND( 100.0 * SUM(CASE WHEN accession_group = 'Transfer In' THEN 1 ELSE 0 END) / COUNT(*), 2) AS pct_transfer
FROM accessions_grouped
GROUP BY department
ORDER BY count_accessions DESC;


/* Inspect late accessions effective dates by accession category */

SELECT * FROM silver.accessions LIMIT 10;

-- Exploring accession dates for trend with relation to accession reason
-- Chose not to add any flags for past personnel_action_effective_date
-- With consideration of scope and brevity I can get the sense of accession reasons I want from this view with counts added
SELECT
    personnel_action_effective_date_yyyymm,
    COUNT(*) AS count_accession_date
FROM silver.accessions
GROUP BY personnel_action_effective_date_yyyymm
ORDER BY personnel_action_effective_date_yyyymm DESC;

-- Query explores accession reasons by personnel_action_effective_date
-- Similar to separations effective dates the late personnel_action_effective_dates look reasonable
-- ~97% effective dates are within Apr/May 2026, number of the delayed accessions are negligible.
WITH accessions_grouped AS (
    SELECT
        *,
        CASE
            WHEN accession_category_code IN ('AC', 'AD', 'AE') THEN 'New Hire'
            WHEN accession_category_code IN ('AA', 'AB') THEN 'Transfer In'
            ELSE 'Unexpected Condition'
        END AS accession_group
    FROM silver.accessions
)
SELECT
    personnel_action_effective_date_yyyymm,
    COUNT(*) AS count_accessions,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct_total_accessions,
    SUM(CASE WHEN accession_group = 'New Hire' THEN 1 ELSE 0 END) AS count_acc_new_hire, -- count accession new hire
    SUM(CASE WHEN accession_group = 'Transfer In' THEN 1 ELSE 0 END) AS count_acc_transfer, -- count accession transfer
    ROUND( 100.0 * SUM(CASE WHEN accession_group = 'New Hire' THEN 1 ELSE 0 END) / COUNT(*), 2) AS pct_new_hire,
    ROUND( 100.0 * SUM(CASE WHEN accession_group = 'Transfer In' THEN 1 ELSE 0 END) / COUNT(*), 2) AS pct_transfer
FROM accessions_grouped
GROUP BY personnel_action_effective_date_yyyymm
ORDER BY personnel_action_effective_date_yyyymm DESC;

/* Inspect accessions nsftp_indicator */

-- Accessions by department looking at nsftp_indicator
-- In the May 2026 hiring looks like seasonal hiring is taking place, seeing higher percentages than seeing in separations file
-- decision: in metrics around reporting may want to filter on nsftp for look at the more stable workforce population for decisionmaking
WITH accessions_grouped AS (
    SELECT
        *,
        CASE
            WHEN accession_category_code IN ('AC', 'AD', 'AE') THEN 'New Hire'
            WHEN accession_category_code IN ('AA', 'AB') THEN 'Transfer In'
            ELSE 'Unexpected Condition'
        END AS accession_group
    FROM silver.accessions
)
SELECT
    department,
    COUNT(*) AS count_accessions,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct_total_accessions,
    SUM(CASE WHEN nsftp_indicator = 'Y' THEN 1 ELSE 0 END) AS total_nsftp, -- count non-seasonal, full-time, permanent employees
    ROUND(100.0 * SUM(CASE WHEN nsftp_indicator = 'Y' THEN 1 ELSE 0 END) / COUNT(*), 1) AS pct_nsftp
FROM accessions_grouped
GROUP BY department
ORDER BY count_accessions DESC;


/* Join accessions data joined to workforce report */

-- Query starts with employment and separations join developed in 02a_separations.sql
-- Joins accessions to that prior work to answer questions in workforce changes

-- CTE dimensions: prepares complete and distinct (UNION) set of dimension values across employment, separations, and accessions.
-- Starting from this set and left-joining aggregares ensures dimensions present in only one or two files are not dropped.
-- The workforce report is intended to scale to include additional dimensions for further analysis (e.g. department, occupational dims)
WITH dimensions AS (
    SELECT department FROM silver.employment
    UNION
    SELECT department FROM silver.separations
    UNION
    SELECT department FROM silver.accessions
),
emp AS (
    SELECT
        department,
        COUNT(*) AS emp_ct,
        ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER(), 1) AS emp_pct
    FROM silver.employment
    GROUP BY department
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
        department,
        COUNT(*) AS sep_ct,
        ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS sep_pct,
        SUM(CASE WHEN separation_group = 'Voluntary' THEN 1 ELSE 0 END) AS sep_ct_vol, 
        SUM(CASE WHEN separation_group = 'Retirement' THEN 1 ELSE 0 END) AS sep_ct_ret, 
        SUM(CASE WHEN separation_group = 'Other' THEN 1 ELSE 0 END) AS sep_ct_oth, 
        SUM(CASE WHEN separation_group = 'Structural' THEN 1 ELSE 0 END) AS sep_ct_strl, 
        SUM(CASE WHEN separation_group = 'Transfer Out' THEN 1 ELSE 0 END) AS sep_ct_xfer
        --ROUND( 100.0 * SUM(CASE WHEN separation_group = 'Voluntary' THEN 1 ELSE 0 END) / COUNT(*), 2) AS pct_voluntary,
        --ROUND( 100.0 * SUM(CASE WHEN separation_group = 'Retirement' THEN 1 ELSE 0 END) / COUNT(*), 2) AS pct_retirement,
        --ROUND( 100.0 * SUM(CASE WHEN separation_group = 'Other' THEN 1 ELSE 0 END) / COUNT(*), 2) AS pct_other,
        --ROUND( 100.0 * SUM(CASE WHEN separation_group = 'Structural' THEN 1 ELSE 0 END) / COUNT(*), 2) AS pct_structural,
        --ROUND( 100.0 * SUM(CASE WHEN separation_group = 'Transfer Out' THEN 1 ELSE 0 END) / COUNT(*), 2) AS pct_transfer
    FROM separations_grouped
    GROUP BY department
),
-- CTE accessions_grouped: Classifies accession categories into accession reason groups for aggregation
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
        department,
        COUNT(*) AS acc_ct,
        ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS acc_pct,
        SUM(CASE WHEN accession_group = 'New Hire' THEN 1 ELSE 0 END) AS acc_ct_new_hire, -- count accession new hire
        SUM(CASE WHEN accession_group = 'Transfer In' THEN 1 ELSE 0 END) AS acc_ct_transfer, -- count accession transfer
        ROUND( 100.0 * SUM(CASE WHEN accession_group = 'New Hire' THEN 1 ELSE 0 END) / COUNT(*), 2) AS acc_pct_new_hire,
        ROUND( 100.0 * SUM(CASE WHEN accession_group = 'Transfer In' THEN 1 ELSE 0 END) / COUNT(*), 2) AS acc_pct_transfer
    FROM accessions_grouped
    GROUP BY department
)
SELECT
    d.department,
    COALESCE(e.emp_ct, 0) AS emp_ct,
    COALESCE(e.emp_pct, 0) AS emp_pct,
    COALESCE(s.sep_ct, 0) AS sep_ct,
    COALESCE(s.sep_pct, 0) AS sep_pct,
    COALESCE(s.sep_ct_vol, 0) AS sep_ct_vol, -- separatation count of voluntary
    COALESCE(s.sep_ct_ret, 0) AS sep_ct_ret, -- separatation count of retirement
    COALESCE(s.sep_ct_oth, 0) AS sep_ct_oth, -- separatation count of other
    COALESCE(s.sep_ct_strl, 0) AS sep_ct_strl, -- separatation count of structural
    COALESCE(s.sep_ct_xfer, 0) AS sep_ct_xfer, -- separatation count of transfer
    COALESCE(a.acc_ct, 0) AS acc_ct,
    COALESCE(a.acc_pct, 0) AS acc_pct
FROM dimensions AS d -- CTE dimensions provides distinct set of dimensions selected across accessions, employment, and separations tables
LEFT JOIN emp AS e ON d.department = e.department
LEFT JOIN sep AS s ON d.department = s.department
LEFT JOIN acc AS a ON d.department = a.department
ORDER BY emp_ct DESC;



/* Validation check of counts following join */
WITH dimensions AS (
    SELECT department FROM silver.employment
    UNION
    SELECT department FROM silver.separations
    UNION
    SELECT department FROM silver.accessions
),
emp AS (
    SELECT
        department,
        COUNT(*) AS emp_ct,
        ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER(), 1) AS emp_pct
    FROM silver.employment
    GROUP BY department
),
separations_grouped AS (
    -- Classifies separation groups for aggregation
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
        department,
        COUNT(*) AS sep_ct,
        ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS sep_pct,
        SUM(CASE WHEN separation_group = 'Voluntary' THEN 1 ELSE 0 END) AS sep_ct_vol, 
        SUM(CASE WHEN separation_group = 'Retirement' THEN 1 ELSE 0 END) AS sep_ct_ret, 
        SUM(CASE WHEN separation_group = 'Other' THEN 1 ELSE 0 END) AS sep_ct_oth, 
        SUM(CASE WHEN separation_group = 'Structural' THEN 1 ELSE 0 END) AS sep_ct_strl, 
        SUM(CASE WHEN separation_group = 'Transfer Out' THEN 1 ELSE 0 END) AS sep_ct_xfer
        --ROUND( 100.0 * SUM(CASE WHEN separation_group = 'Voluntary' THEN 1 ELSE 0 END) / COUNT(*), 2) AS pct_voluntary,
        --ROUND( 100.0 * SUM(CASE WHEN separation_group = 'Retirement' THEN 1 ELSE 0 END) / COUNT(*), 2) AS pct_retirement,
        --ROUND( 100.0 * SUM(CASE WHEN separation_group = 'Other' THEN 1 ELSE 0 END) / COUNT(*), 2) AS pct_other,
        --ROUND( 100.0 * SUM(CASE WHEN separation_group = 'Structural' THEN 1 ELSE 0 END) / COUNT(*), 2) AS pct_structural,
        --ROUND( 100.0 * SUM(CASE WHEN separation_group = 'Transfer Out' THEN 1 ELSE 0 END) / COUNT(*), 2) AS pct_transfer
    FROM separations_grouped
    GROUP BY department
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
        department,
        COUNT(*) AS acc_ct,
        ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS acc_pct,
        SUM(CASE WHEN accession_group = 'New Hire' THEN 1 ELSE 0 END) AS count_acc_new_hire, -- count accession new hire
        SUM(CASE WHEN accession_group = 'Transfer In' THEN 1 ELSE 0 END) AS count_acc_transfer, -- count accession transfer
        ROUND( 100.0 * SUM(CASE WHEN accession_group = 'New Hire' THEN 1 ELSE 0 END) / COUNT(*), 2) AS pct_new_hire,
        ROUND( 100.0 * SUM(CASE WHEN accession_group = 'Transfer In' THEN 1 ELSE 0 END) / COUNT(*), 2) AS pct_transfer
    FROM accessions_grouped
    GROUP BY department
),
final AS (
    SELECT
        d.department,
        COALESCE(e.emp_ct, 0) AS emp_ct,
        COALESCE(e.emp_pct, 0) AS emp_pct,
        COALESCE(s.sep_ct, 0) AS sep_ct,
        COALESCE(s.sep_pct, 0) AS sep_pct,
        COALESCE(s.sep_ct_vol, 0) AS sep_ct_vol, -- separatation count of voluntary
        COALESCE(s.sep_ct_ret, 0) AS sep_ct_ret, -- separatation count of retirement
        COALESCE(s.sep_ct_oth, 0) AS sep_ct_oth, -- separatation count of other
        COALESCE(s.sep_ct_strl, 0) AS sep_ct_strl, -- separatation count of structural
        COALESCE(s.sep_ct_xfer, 0) AS sep_ct_xfer, -- separatation count of transfer
        COALESCE(a.acc_ct, 0) AS acc_ct,
        COALESCE(a.acc_pct, 0) AS acc_pct
    FROM dimensions AS d
    LEFT JOIN emp AS e ON d.department = e.department
    LEFT JOIN sep AS s ON d.department = s.department
    LEFT JOIN acc AS a ON d.department = a.department
    ORDER BY emp_ct DESC
)
SELECT
    SUM(emp_ct) AS emp_ct_total,
    SUM(sep_ct) AS sep_ct_total,
    SUM(acc_ct) AS acc_ct_total
FROM final;

-- Overall counts to compare against
SELECT COUNT(*) FROM silver.employment
-- Employment (2025993 of 2025993 records, okay)
SELECT COUNT(*) FROM silver.separations
-- Separation (17105 of 17105 records, okay)
SELECT COUNT(*) FROM silver.accessions
-- Separation (22700 of 22700 records, okay)


-- Validation successful