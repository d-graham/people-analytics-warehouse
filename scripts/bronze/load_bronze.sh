# Scope constrained on SQL exploring a single month of data for this project
# For simplicity loading bronze with \copy
# To run populate the <database>, postgres server <user> name, and enter the <file path> for file sources

psql -h localhost -d <database> -U <user> <<EOF
\copy bronze.employment FROM '<file path>' WITH (FORMAT csv, HEADER true, DELIMITER '|')
\copy bronze.accessions FROM '<file path>' WITH (FORMAT csv, HEADER true, DELIMITER '|')
\copy bronze.separations FROM '<file path>' WITH (FORMAT csv, HEADER true, DELIMITER '|')
EOF