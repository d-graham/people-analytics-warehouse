# people-analytics-warehouse

Analyzed two million federal workforce records to develop and answer people analytics workforce questions.

# Data
OPM Federal Workforce Data provides monthly published federal employment raw data, federal accessions raw data, and federal separations raw data. Using this resource seeking employee data that is more realistic than project sources. Source: https://data.opm.gov/get-data/data-downloads

# To Do:
-Create github repository
-Already downloaded data and left in data subfolder
-Review Grok conversation "Bridge to SQL Python Analytics" for scope and conversation flow for next steps with this data https://grok.com/c/b2196ff3-4b67-473d-aaeb-a6bc560bfb52?rid=e351ab67-9728-4185-a82e-9dfc1865b7f7
-Create database and read data in
-Explore data sets



# Nuances for documentation
Employment file is large, ~2M rows. Document any sampling used during development versus full load.

Data quality awareness. Footnotes, redactions, and known gaps (especially in later months) are worth capturing in your documentation. Explicitly noting what you cleaned, what you left as-is, and why shows judgment—exactly the kind of thing that differentiates a portfolio project from a tutorial recreation.



# Architecture

This warehouse is built on official monthly snapshots suitable for monthly snapshot fact for trend and compliance reporting. In an environment with a live HRIS an additional daily current-state table would need to be maintained for operational dashboards.

“Tables are designed append-only by snapshot month to support trend analysis. In production this would be partitioned by snapshot_yyyymm and subject to a retention policy. This portfolio load contains a single month.”

“Bronze tables are append-only by snapshot month. This portfolio contains a single month; additional months would be appended with their respective snapshot_yyyymm.

“Bronze tables are append-only by snapshot month. snapshot_yyyymm is populated from the source filename at load time; load_timestamp records when the rows were inserted.”

# Loading process

“Bronze data is loaded via a local shell script using PostgreSQL \copy. A sample with credentials and paths removed is provided in scripts/. The tables are append-only by the snapshot_yyyymm supplied in the source files.”

# Key Decisions

- Medallion warehouse chosen for analytical querying of structured monthly HR snapshots.
- Single-month scope for v1. Employment files are ~1.7 GB each. Loading one static month first allows familiarization with the data and keeps the initial artifact shippable. Multi-month history and the public API are deferred.
- Append-oriented design. Bronze and silver tables are structured so additional monthly files can be appended later without redesign.
- Raw source files kept outside the repository. The employment file alone exceeds GitHub’s file-size limits. The repo documents the OPM source and exact month/version; the files themselves stay local.
- Codes stored as text. Occupation series and similar fields retain leading zeros and sentinel values (e.g., *). Casting to integer would lose information.
Identical employment rows not de-duplicated. No stable person identifier exists. Removing duplicates would incorrectly drop real records.
Redacted pay and location handled explicitly. Values arriving as the text “REDACTED” are converted to NULL with a companion flag so analyses can distinguish missing from zero.
- File-month vs. effective-month distinction. Some actions in a given file were effective in prior months. Both dates are retained and a flag marks late-processed records.
- Missing occupation category on separations backfilled. The field is blank on the majority of separation rows and is filled from the series-to-category mapping present in the employment file.
- Analysis grain is aggregate. Absence of an employee ID limits the project to agency, occupation, location, and demographic cuts rather than person-level tracking. This constraint is stated explicitly.