/* Q2: How many people joined and left in May, and why did they leave?

Workforce Data, unique identifiers:
  - decision: merge files on dimensions assuming each row represents a unique individual without overlap between accessions, separations, and employment
    with comment clearly stating the assumption in any results presented
  - further context: OPM Federal Workforce Data has taken steps to remove personally identifying information from data files provides, and as result
    there does not exist a unique identifier between files from which to track specific individuals. Still the data may be useful for purpose of analysis
    and insights suitable for portfolio experience



-----
decision: whether the May loss is mostly voluntary (retention lever), retirements (succession lever), or structural (RIF, DRP, expired appointments: no retention lever).

Metrics:
separations by separation_group: QUIT (SC); RETIREMENT (SD, SE, SG); TRANSFER OUT (SA, SB); RIF (SH); TERMINATION/EXPIRED APPT (SJ); OTHER (SL).
of_which_drp (drp_indicator = Y).
accessions by group: NEW HIRE (AC, AD, AE) and TRANSFER IN (AA, AB).
Headcount bridge: start_est = end − accessions + separations; net_change = accessions − separations.

Edge cases: late-processed actions are counted in the file month (show of_which_late_processed).
Transfers out leave VA but not federal service: report them separately and never call them quits.

Technique: mix analysis (VA vs rest of government, with window-function shares), and a 
headcount bridge with a reconstructed start-of-month headcount (no April file in v1).

Output: a 100% stacked bar of separation mix (VA vs rest of government) and a bridge (waterfall) chart. sql/08 Q2a–Q2b.
a
*/

/* ----------------------------------------------------------
Explore workforce movements in May, and reasons
------------------------------------------------------------- */

/* Join accessions data joined to workforce report */

-- Query for workforce reporting developed across 02a_separtions and 02b_accessions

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
    COALESCE(s.sep_ct_xfer, 0) AS sep_ct_xfer, -- separatation count of transfer out
    COALESCE(a.acc_ct, 0) AS acc_ct,
    COALESCE(a.acc_pct, 0) AS acc_pct,
    COALESCE(a.acc_ct_new_hire, 0) AS acc_ct_new_hire, -- accession count of new hire
    COALESCE(a.acc_ct_transfer, 0) AS acc_ct_xfer -- accession count of transfer in
FROM dimensions AS d -- CTE dimensions provides distinct set of dimensions selected across accessions, employment, and separations tables
LEFT JOIN emp AS e ON d.department = e.department
LEFT JOIN sep AS s ON d.department = s.department
LEFT JOIN acc AS a ON d.department = a.department
ORDER BY emp_ct DESC;



/* Report: Headcount bridge */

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
    COALESCE(e.emp_ct - a.acc_ct + s.sep_ct, 0) AS start_headcount_est, -- estimated start-of-period headcount = end - accessions + separations
    COALESCE(a.acc_ct, 0) AS acc_ct,
    COALESCE(s.sep_ct, 0) AS sep_ct,
    COALESCE(e.emp_ct, 0) AS end_headcount,
    COALESCE(a.acc_ct - s.sep_ct, 0) AS net_change -- net_change = accessions - separations
FROM dimensions AS d -- CTE dimensions provides distinct set of dimensions selected across accessions, employment, and separations tables
LEFT JOIN emp AS e ON d.department = e.department
LEFT JOIN sep AS s ON d.department = s.department
LEFT JOIN acc AS a ON d.department = a.department
ORDER BY emp_ct DESC;


/* Report: Mix analysis for VA vs rest of government mix */



WITH separations_grouped AS (
    SELECT
        department,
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
by_group AS (
    SELECT
        CASE
            WHEN department = 'DEPARTMENT OF VETERANS AFFAIRS' THEN 'VA'
            ELSE 'Rest of Government'
        END AS department_group,
        COUNT(*) AS sep_ct,
        SUM(CASE WHEN separation_group = 'Voluntary' THEN 1 ELSE 0 END) AS sep_vol,
        SUM(CASE WHEN separation_group = 'Retirement' THEN 1 ELSE 0 END) AS sep_ret,
        SUM(CASE WHEN separation_group = 'Structural' THEN 1 ELSE 0 END) AS sep_strl,
        SUM(CASE WHEN separation_group = 'Transfer Out' THEN 1 ELSE 0 END) AS sep_xfer,
        SUM(CASE WHEN separation_group = 'Other' THEN 1 ELSE 0 END) AS sep_oth
    FROM separations_grouped
    GROUP BY department_group
)
SELECT
    department_group,
    sep_ct,
    ROUND(100.0 * sep_ct / SUM(sep_ct) OVER (), 1) AS pct_of_federal,
    sep_vol,
    ROUND(100.0 * sep_vol / sep_ct, 1) AS pct_vol,
    sep_ret,
    ROUND(100.0 * sep_ret / sep_ct, 1) AS pct_ret,
    sep_strl,
    ROUND(100.0 * sep_strl / sep_ct, 1) AS pct_strl,
    sep_xfer,
    ROUND(100.0 * sep_xfer / sep_ct, 1) AS pct_xfer,
    sep_oth,
    ROUND(100.0 * sep_oth / sep_ct, 1) AS pct_oth
FROM by_group
ORDER BY sep_ct;

-- Mix analysis looking at the nsftp = 'Y' records only
WITH separations_grouped AS (
    SELECT
        department,
        nsftp_indicator,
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
by_group AS (
    SELECT
        CASE
            WHEN department = 'DEPARTMENT OF VETERANS AFFAIRS' THEN 'VA'
            ELSE 'Rest of Government'
        END AS department_group,
        COUNT(*) AS sep_ct,
        SUM(CASE WHEN separation_group = 'Voluntary' THEN 1 ELSE 0 END) AS sep_vol,
        SUM(CASE WHEN separation_group = 'Retirement' THEN 1 ELSE 0 END) AS sep_ret,
        SUM(CASE WHEN separation_group = 'Structural' THEN 1 ELSE 0 END) AS sep_strl,
        SUM(CASE WHEN separation_group = 'Transfer Out' THEN 1 ELSE 0 END) AS sep_xfer,
        SUM(CASE WHEN separation_group = 'Other' THEN 1 ELSE 0 END) AS sep_oth
    FROM separations_grouped
    WHERE nsftp_indicator = 'Y'
    GROUP BY department_group
)
SELECT
    department_group,
    sep_ct,
    ROUND(100.0 * sep_ct / SUM(sep_ct) OVER (), 1) AS pct_of_federal,
    sep_vol,
    ROUND(100.0 * sep_vol / sep_ct, 1) AS pct_vol,
    sep_ret,
    ROUND(100.0 * sep_ret / sep_ct, 1) AS pct_ret,
    sep_strl,
    ROUND(100.0 * sep_strl / sep_ct, 1) AS pct_strl,
    sep_xfer,
    ROUND(100.0 * sep_xfer / sep_ct, 1) AS pct_xfer,
    sep_oth,
    ROUND(100.0 * sep_oth / sep_ct, 1) AS pct_oth
FROM by_group
ORDER BY sep_ct;


-- Mix analysis looking at the nsftp = 'N' records only
WITH separations_grouped AS (
    SELECT
        department,
        nsftp_indicator,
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
by_group AS (
    SELECT
        CASE
            WHEN department = 'DEPARTMENT OF VETERANS AFFAIRS' THEN 'VA'
            ELSE 'Rest of Government'
        END AS department_group,
        COUNT(*) AS sep_ct,
        SUM(CASE WHEN separation_group = 'Voluntary' THEN 1 ELSE 0 END) AS sep_vol,
        SUM(CASE WHEN separation_group = 'Retirement' THEN 1 ELSE 0 END) AS sep_ret,
        SUM(CASE WHEN separation_group = 'Structural' THEN 1 ELSE 0 END) AS sep_strl,
        SUM(CASE WHEN separation_group = 'Transfer Out' THEN 1 ELSE 0 END) AS sep_xfer,
        SUM(CASE WHEN separation_group = 'Other' THEN 1 ELSE 0 END) AS sep_oth
    FROM separations_grouped
    WHERE nsftp_indicator = 'N'
    GROUP BY department_group
)
SELECT
    department_group,
    sep_ct,
    ROUND(100.0 * sep_ct / SUM(sep_ct) OVER (), 1) AS pct_of_federal,
    sep_vol,
    ROUND(100.0 * sep_vol / sep_ct, 1) AS pct_vol,
    sep_ret,
    ROUND(100.0 * sep_ret / sep_ct, 1) AS pct_ret,
    sep_strl,
    ROUND(100.0 * sep_strl / sep_ct, 1) AS pct_strl,
    sep_xfer,
    ROUND(100.0 * sep_xfer / sep_ct, 1) AS pct_xfer,
    sep_oth,
    ROUND(100.0 * sep_oth / sep_ct, 1) AS pct_oth
FROM by_group
ORDER BY sep_ct;