/* Q2: How many people joined and left in May, and why did they leave?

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

SELECT * FROM silver.employment LIMIT 10;

