/* Q2: How many people joined and left in May, and why did they leave?

To develop analysis answering the question need to review and prepare data for employment, separations, and accessions files
and then create a marged report allowing comparison of counts across the three source files by dimensions selected.
  - 2a Separations cleanup and join to employment data from '01_headcount.sql'
  - 2b Accessions cleanup and join to employment data from '01_headcount.sql'
  - 2c Join the data across Employment, Separations, and Accessions file for reporting to answer questions about population movements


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

Separations, past effective dates:
  - decision: No special handling beyond a call out for past separations.
  - further context: Past personnel action effective dates appear reasonable, it is normal for there to be a delay for some terminations to appear in data systems
    (e.g. an employee who has quit without notice, following a leave, or other reasons). No trend observed in type of separation reason correlated with late dates.

Separations, past effective dates (metrics considerations):
  - decision: Include past effective dates in separation metrics, with comment in data assumptions made
  - further context: About ~7% of May 2026 separations reported in May occurred earlier than May/April 2026. A decision must be made on whether to include
    these past dated separations in metrics because the number of them is significant (e.g. less than ~1% may be negiligible). For administrative reasons
    the most common approach is to include past dated separations in a months separation metrics because they represent the companies best understanding
    as of that moment in time on which decisions are made. In some companies and for some predictive analysis it may be beneficial to later 'true-up' past
    reported metrics. This comes at a cost of time and the complexity of shifting metrics (for example why did this number reported to the board change?).
    Whether the value of additional precision is worth the cost of maintaining a process of true-ups should be examined withinexisting data tools, industry, and
    management culture. With external audits providing a copy of the headcount snapshot before and after the reporting period, reconciled, with description
    of those numbers that changed due to past separation reporting is sufficient for their purposes in most regulated environments.

Separations, nsftp_indicator:
  - decision: Consider and comment on the nsftp_indicator for metrics developed
  - further context: The nsftp_indicator identifies non seasonal, full-time, permanent employees. Depending on purpose of the metric workforce planning
    decision it may be important to filter on the non seasonal, full-time, permanent employee workforce

Separations, bargaining unit:
  - decision: bargaining unit analysis is outside scope of this project
  - further context: There exist bargaining unit data available. In private sector companies breaking this out for workforce views often makes sense as the
    CBA's involved often define terms for handling that groups differently from other non-union employees, or other unions. Trends can differ between these
    bargaining units. To contain scope of the project chose to leave out analysis at the bargaining unit level.

*/

/* ----------------------------------------------------------
Prepare Separations data for exploration and further analysis
------------------------------------------------------------- */

SELECT * FROM silver.separations LIMIT 10;
SELECT COUNT(*) FROM silver.separations;
SELECT DISTINCT drp_indicator FROM silver.separations; -- there exists a deferred retirement plan flag to consider when classifying separations

/* Classify separation categories to support further exploration */

-- Query explores separation category counts to see what needs to be grouped to understand separation reasons
-- Results inform idea to group separations by voluntary (retention), retirement (succession), or structural (reduction in force, deferred resignation program, expired appointments)
-- To do so, need to take a closer look at the 'drp_indicator' dimension, and the 'Other' separation category value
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

-- Explores 'Other' (SL) separations full records
-- Results do not show a clear pattern or relation with other fields such as appointment_not_to_exceed_date
-- Documentation folder includes a stale (2025) OPM Federal Separations Data Notes document providing additional detail that
-- the 'Other' category can include death, removals for discipline/performance, or terminations that do not fit the more specific codes.
-- More recent documentation notes cannot be located within the OPM Federal Workforce information published at time of this project.
-- Decision: Including a category for 'Other' in classification for separation reasons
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

/* Apply separation classification and structure query to support aggregation */

-- Query moves the classification into a CTE for reuse in later queries
-- Provides high level look of counts by seperation classifications developed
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


-- Query uses separation group classifications to begin aggregating counts
-- Results in a structure that can be used to start exploring separation reasons by dimension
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
FROM separations_grouped;


-- Query brings in dimension 'Department' resulting in first sense of separation counts across federal workforce by department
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

/* Considering next steps:
In separation counts developed above percentages are by row. Also interested in seeing percentages by column, which lends itself toward
creating metrics to see which stand out as disproportional to scale of a dimension value. This work begins to be its own business questions.

Decision: constraining analysis in this business question to the row percentages, with primary goal of getting a feel for overall counts by bringing
aggregations from employment, separations, and accessions data by union of dimensions to explore high-level impression of separation reason and accession
reasons for select dimensions.
*/

/* Inspect late separation effective dates by separation category */

SELECT * FROM silver.separations LIMIT 10;

-- Exploring separation dates for trend with relation to separation reason
-- Chose not to add any flags for past personnel_action_effective_date
-- With consideration of scope and brevity I can get the sense of separation reasons I want from this view with counts added
SELECT
    personnel_action_effective_date_yyyymm,
    COUNT(*) AS count_separation_date
FROM silver.separations
GROUP BY personnel_action_effective_date_yyyymm
ORDER BY personnel_action_effective_date_yyyymm DESC;

-- Query explores seperation reasons and drp_indicator by personnel_action_effective_date
-- Results: no clear trends seen in past effective dates with regard to separation reasons, or drp_indicator
-- decision: No special handling beyond a call out for past separations.
-- further context: Past personnel action effective dates appear reasonable, it is normal for there to be a delay for some terminations to appear in data systems
-- (e.g. an employee who has quit without notice, following a leave, or other reasons).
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
    personnel_action_effective_date_yyyymm,
    COUNT(*) AS count_separations,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct_total_separations,
    SUM(CASE WHEN drp_indicator = 'Y' THEN 1 ELSE 0 END) AS count_drp_indicator,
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
GROUP BY personnel_action_effective_date_yyyymm
ORDER BY personnel_action_effective_date_yyyymm DESC;


/* Inspect separations nsftp_indicator */

-- separations nsftp_indicator counts by separations reason groups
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
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct_total_separations,
    SUM(CASE WHEN nsftp_indicator = 'Y' THEN 1 ELSE 0 END) AS total_nsftp, -- count non-seasonal, full-time, permanent employees
    ROUND(100.0 * SUM(CASE WHEN nsftp_indicator = 'Y' THEN 1 ELSE 0 END) / COUNT(*), 1) AS pct_nsftp
FROM separations_grouped
GROUP BY separation_group
ORDER BY pct_total_separations DESC;


-- separations nsftp_indicator counts by department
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
    SUM(CASE WHEN nsftp_indicator = 'Y' THEN 1 ELSE 0 END) AS total_nsftp, -- count non-seasonal, full-time, permanent employees
    ROUND(100.0 * SUM(CASE WHEN nsftp_indicator = 'Y' THEN 1 ELSE 0 END) / COUNT(*), 1) AS pct_nsftp,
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




/* Join separations to employment data to be able to explore counts by scale of headcount */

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


/* Validation check of counts following join */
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

-- Overall counts to compare against
SELECT COUNT(*) FROM silver.employment
-- Employment (2025993 of 2025993 records, okay)
SELECT COUNT(*) FROM silver.separations
-- Separation (17105 of 17105 records, okay)

-- Validation successful
