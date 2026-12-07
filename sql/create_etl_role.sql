\getenv etl_password ETL_DB_PASSWORD
\getenv database_name PGDATABASE

SELECT format('CREATE ROLE etl_user LOGIN PASSWORD %L', :'etl_password')
WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'etl_user')
\gexec

ALTER ROLE etl_user LOGIN PASSWORD :'etl_password';
GRANT CONNECT ON DATABASE :"database_name" TO etl_user;
GRANT USAGE ON SCHEMA public TO etl_user;
GRANT SELECT, INSERT, UPDATE, DELETE ON bixi_trips TO etl_user;
GRANT SELECT, INSERT, UPDATE ON bixi_load_runs TO etl_user;
GRANT SELECT, INSERT ON bixi_rejected_rows TO etl_user;
GRANT USAGE, SELECT ON SEQUENCE bixi_rejected_rows_id_seq TO etl_user;
GRANT SELECT ON bixi_completed_trips_clean TO etl_user;
