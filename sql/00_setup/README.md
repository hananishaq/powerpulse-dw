# PostgreSQL setup

Create the database once from the maintenance database:

```text
psql -U postgres -d postgres -v ON_ERROR_STOP=1 -f sql/00_setup/00_create_database.sql
```

Set a custom name with `-v target_db=my_database`. Database creation is intentionally separate from the application pipeline.

After `.env` points at the target database, either run `python etl/run_complete_pipeline.py` or install all physical objects with:

```text
psql -d powerpulse_dw -v ON_ERROR_STOP=1 -f sql/00_setup/10_install_warehouse.psql
```

`01_create_schemas.sql` and the consolidated installer are safe to rerun. They verify/create `project_staging`, `project_dw`, and `project_reporting` without changing Phase 3 analytical definitions.
