/* Q2: How many people joined and left in May, and why did they leave?

Workforce Data, unique identifiers:
  - decision: merge files on dimensions assuming each row represents a unique individual without overlap between accessions, separations, and employment
    with comment clearly stating the assumption in any results presented
  - further context: OPM Federal Workforce Data has taken steps to remove personally identifying information from data files provides, and as result
    there does not exist a unique identifier between files from which to track specific individuals. Still the data may be useful for purpose of analysis
    and insights suitable for portfolio experience

Separations, drp_indicator:
  - decision: Reclassify any separation where drp_indicator = 'Y' as structural (similar to Reduction in Force and Expired Appointments).
    This prevents program-driven exits from inflating ordinary voluntary (quit) or retirement metrics that would otherwise be treated as retention or
    succession issues.
  - further context: The Deferred Retirement Program (drp_indicator) was a voluntary separation offer ("Fork in the Road") extended by OPM in
    January 2025. Eligible employees could resign or retire on a future date while remaining on paid administrative leave. These cases appear inside
    the ordinary QUIT and RETIREMENT separation codes. Records with drp_indicator impact 132 of 17,105 separation records (<1%).

Separations, 'other' separations:
  - decision: Retained Other as a separation classification. With consideration that these include involuntary terms plus additional
    reasons these separations do not fit into Voluntary or Retirement classifications.
  - further context: Separations include an OTHER SEPARATION category (1088 records, ~6.4%). Documentation indicates this is a residual
    category that can include death, and terminations or removals for discipline/performance, and other separations that do not fit the more specific codes.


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

*/

SELECT * FROM silver.separations LIMIT 10;
SELECT COUNT(*) FROM silver.separations;
SELECT DISTINCT drp_indicator FROM silver.separations;

-- Develop classifications of separation categories to explore the separations file
-- First thought is to group by voluntary separations (retention), retirements (succession), or structural (reduction in force, deferred resignation program, expired appointments)
-- After constructing a separations group can then look at comparisons across department and operational categories reviewed in high-level headcounts

-- Separation categories counts at a high level to get sense for what needs to be grouped
-- Based on this look identified most classifications for separation, with need to look further into drp_indicator and the Other Separation category
-- Explored that information and added decisions to header
SELECT
    separation_category,
    separation_category_code,
    COUNT(*) AS count_separation_category,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct_separations_category,
    SUM(CASE WHEN drp_indicator = 'Y' THEN 1 ELSE 0 END) AS count_drp_indicator,
    ROUND(100.0 * SUM(CASE WHEN drp_indicator = 'Y' THEN 1 ELSE 0 END) / COUNT(*), 1) AS pct_drp
FROM silver.separations
GROUP BY separation_category, separation_category_code
ORDER BY separation_category;

-- Explorating full record of OTHER ('SL') separations to explore if visible patterns exist
-- Do not see evidence of appointment_not_to_exceed_date populated across selection, nor other patterns that give a deeper insight into what separations represent
-- Searching documentation it appears this category is used as a residual category that can include death, or removals for discipline/performance or
-- terminations that do not fit the more specific codes. Involuntary separations would fit within this residual category but it goes beyond that.
-- Decision: Leaving as its own 'Other' category and not rolling it into Voluntary or Retitement categories to avoid overstating those metrics.
SELECT *
FROM silver.separations
WHERE separation_category_code = 'SL'

-- Applying separation classifications developed
SELECT
    separation_category,
    separation_category_code,
    CASE
        WHEN drp_indicator = 'Y' THEN 'Structural'
        WHEN separation_category_code IN ('SH', 'SJ') THEN 'Structural'
        WHEN separation_category_code IN ('SD', 'SE', 'SG') AND drp_indicator = 'N' THEN 'Retirement'
        WHEN separation_category_code IN ('SA', 'SB') AND drp_indicator = 'N' THEN 'Transfer Out'
        WHEN separation_category_code IN ('SC') AND drp_indicator = 'N' THEN 'Voluntary'
        WHEN separation_category_code IN ('SL') AND drp_indicator = 'N' THEN 'Other'
        ELSE 'Unexpected Condition'
    END AS separation_group,
    COUNT(*) AS count_separation_category,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct_separations_category,
    SUM(CASE WHEN drp_indicator = 'Y' THEN 1 ELSE 0 END) AS count_drp_indicator,
    ROUND(100.0 * SUM(CASE WHEN drp_indicator = 'Y' THEN 1 ELSE 0 END) / COUNT(*), 1) AS pct_drp
FROM silver.separations
GROUP BY separation_category, separation_category_code, separation_group
ORDER BY separation_category;


-- Structure query with separation groups in CTE for reference
-- Providing high level snapshot of the grouped separations across entire federal workforce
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
        END AS separation_group
    FROM silver.separations
)
SELECT
    separation_group,
    COUNT(*) AS count_separations,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct_total_separations
FROM separations_grouped
GROUP BY separation_group
ORDER BY pct_total_separations DESC;


-- Structuring separations to count by separation group in columns, this will allow for querying by department and other dimensions as workforce snapshots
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
        END AS separation_group
    FROM silver.separations
)
SELECT
    COUNT(*) AS count_separations,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct_total_separations,
    SUM(CASE WHEN separation_group = 'Voluntary' THEN 1 ELSE 0 END) AS count_sep_voluntary, -- count separation voluntary
    SUM(CASE WHEN separation_group = 'Retirement' THEN 1 ELSE 0 END) AS count_sep_retirement, -- count separation voluntary
    SUM(CASE WHEN separation_group = 'Other' THEN 1 ELSE 0 END) AS count_sep_other, -- count separation voluntary
    SUM(CASE WHEN separation_group = 'Structural' THEN 1 ELSE 0 END) AS count_sep_structural, -- count separation voluntary
    SUM(CASE WHEN separation_group = 'Transfer Out' THEN 1 ELSE 0 END) AS count_sep_transfer -- count separation voluntary
FROM separations_grouped


-- Bringing in dimension department to get a sense for how separations count across departments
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
        END AS separation_group
    FROM silver.separations
)
SELECT
    department,
    COUNT(*) AS count_separations,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct_total_separations,
    SUM(CASE WHEN separation_group = 'Voluntary' THEN 1 ELSE 0 END) AS ct_voluntary, 
    SUM(CASE WHEN separation_group = 'Retirement' THEN 1 ELSE 0 END) AS ct_retirement, 
    SUM(CASE WHEN separation_group = 'Other' THEN 1 ELSE 0 END) AS ct_other, 
    SUM(CASE WHEN separation_group = 'Structural' THEN 1 ELSE 0 END) AS ct_structural, 
    SUM(CASE WHEN separation_group = 'Transfer Out' THEN 1 ELSE 0 END) AS ct_transfer,
    ROUND( 100.0 * SUM(CASE WHEN separation_group = 'Voluntary' THEN 1 ELSE 0 END) / COUNT(*), 2) AS pct_voluntary,
    ROUND( 100.0 * SUM(CASE WHEN separation_group = 'Retirement' THEN 1 ELSE 0 END) / COUNT(*), 2) AS pct_retirement,
    ROUND( 100.0 * SUM(CASE WHEN separation_group = 'Other' THEN 1 ELSE 0 END) / COUNT(*), 2) AS pct_other,
    ROUND( 100.0 * SUM(CASE WHEN separation_group = 'Structural' THEN 1 ELSE 0 END) / COUNT(*), 2) AS pct_structural,
    ROUND( 100.0 * SUM(CASE WHEN separation_group = 'Transfer Out' THEN 1 ELSE 0 END) / COUNT(*), 2) AS pct_transfer
FROM separations_grouped
GROUP BY department
ORDER BY count_separations DESC;

/* 
In separation counts developed above percentages are by row. Also interested in seeing percentages by column, which lends itself toward
creating metrics to see which stand out as disproportional to scale of a dimension value. This work begins to be its own business questions.

Decision: constraining analysis in this business question to the row percentages, with primary goal of getting a feel for overall counts by bringing
aggregations from employment, separations, and accessions data by union of dimensions to explore high-level impression of separation reason and accession
reasons for select dimensions.
*/


-- Developing join between separations and employment data to compare separation counts against headcount
WITH dimensions AS (
    SELECT department FROM silver.employment
    UNION
    SELECT department FROM silver.separations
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
    -- Classifies separation groups to aggregate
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
    COALESCE(s.sep_ct_xfer, 0) AS sep_ct_xfer -- separatation count of transfer
FROM dimensions AS d
LEFT JOIN emp AS e ON d.department = e.department
LEFT JOIN sep AS s ON d.department = s.department
ORDER BY emp_ct DESC;




-- Validation check of counts after join (returns all records expected)
SELECT COUNT(*) FROM silver.employment
-- Employment (2025993 of 2025993 records, okay)
SELECT COUNT(*) FROM silver.separations
-- Separation (17105 of 17105 records, okay)

WITH dimensions AS (
    SELECT department FROM silver.employment
    UNION
    SELECT department FROM silver.separations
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
    -- Classifies separation groups to aggregate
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
    COALESCE(s.sep_ct_xfer, 0) AS sep_ct_xfer -- separatation count of transfer
FROM dimensions AS d
LEFT JOIN emp AS e ON d.department = e.department
LEFT JOIN sep AS s ON d.department = s.department
ORDER BY emp_ct DESC
)
SELECT
    SUM(emp_ct) AS emp_ct_total,
    SUM(sep_ct) AS sep_ct_total
FROM final;