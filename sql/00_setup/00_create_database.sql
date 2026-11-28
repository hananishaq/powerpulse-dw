-- One-time psql entry point. Connect to the maintenance database, not the
-- database being created.
--
-- Default:
--   psql -U postgres -d postgres -v ON_ERROR_STOP=1 -f sql/00_setup/00_create_database.sql
-- Custom test database:
--   psql -U postgres -d postgres -v ON_ERROR_STOP=1 \
--     -v target_db=powerpulse_dw_codex_test -f sql/00_setup/00_create_database.sql
\set ON_ERROR_STOP on
\if :{?target_db}
\else
\set target_db powerpulse_dw
\endif

SELECT format('CREATE DATABASE %I', :'target_db')
WHERE NOT EXISTS (SELECT 1 FROM pg_database WHERE datname = :'target_db')
\gexec
