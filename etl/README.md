# ETL and validation runners

Connection settings come from untracked `.env` values (`PGHOST`, `PGPORT`, `PGDATABASE`, `PGUSER`, `PGPASSWORD`).

| Script | Purpose |
|---|---|
| `00_test_connection.py` | Verify PostgreSQL and all three project schemas without printing secrets |
| `01_load_staging.py` | Load manifest/reference/raw data and build typed staging |
| `02_load_dimensions.py` | Load five conformed dimensions and verify stable keys |
| `03_load_facts.py` | Load demand/generation facts, expected grid, logs/rejects, and indexes |
| `04_run_quality_checks.py` | Persist formal Phase 2 checks and JSON evidence |
| `08_run_phase3_final.py` | Install all team Phase 3 views and dedicated reconciliations |
| `run_complete_pipeline.py` | Execute and fail-fast validate the complete project |

Default complete build:

```text
python etl/run_complete_pipeline.py
```

Options are `--skip-self-test`, `--skip-negative-tests`, and `--phase2-only`. They can be combined. Database creation is never performed by this runner; use `sql/00_setup/00_create_database.sql` once first.

All normal loaders are rerunnable. Facts update only when stored values actually differ, preventing unchanged-row rewrite bloat.
