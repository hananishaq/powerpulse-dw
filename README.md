# PowerPulse — Electricity Demand & Generation Data Warehouse

**DL3004 Data Warehouse & Business Intelligence Lab — Final Project**
FAST NUCES Lahore · Submitted to: Mr Shahzeb Mubashar

| Group member | Roll number |
|---|---|
| Mohid | 24L-2510 |
| Hanan | 24L-2537 |
| Muaz Fahad | 24L-2563 |
| Emaad | 24I-2516 |
| Qasim | 24L-2517 |

PowerPulse is a PostgreSQL dimensional warehouse over official EIA-930 hourly grid data for five U.S. balancing authorities (CISO, ERCO, ISNE, NYIS, and PJM), covering operating dates from 1 January 2024 through 31 December 2025. Two periodic-snapshot facts—hourly demand/forecast and net generation by fuel—share five conformed dimensions.

## Project status

| Phase | Scope | Status |
|---|---|---|
| Phase 1 | Business requirements, Q01–Q10, source evidence, dimensional design, grain, ERD, and data dictionary | Complete |
| Phase 2 | PostgreSQL setup, staging, cleaning, dimensions, facts, ETL logging/rejects, formal quality checks, negative tests, and reports | Complete and reproducible on this branch |
| Phase 3 | Reporting views, analytical SQL, ROLLUP/CUBE, performance evidence, Power BI, insights report, and presentation | Complete; analytical definitions and submitted outputs are unchanged |

See the [Phase 3 evaluation package](docs/phase3/FINAL_EVALUATION.md) and the [PowerPulse architecture diagram](docs/architecture/powerpulse_architecture.png). The editable diagram source is [Mermaid](docs/architecture/powerpulse_architecture.mmd).

## Architecture

EIA-930 selected CSVs and their SHA-256 manifest are loaded into `project_staging`, cleaned into typed staging tables with logs and rejects, resolved through conformed dimensions into `project_dw` demand and generation facts, and exposed through `project_reporting` Q01–Q10 views. Analytical SQL, ROLLUP/CUBE, and the Power BI model consume those views. ETL run logs, quality results, and Phase 3 validation evidence monitor the complete path.

![PowerPulse end-to-end architecture](docs/architecture/powerpulse_architecture.png)

## Repository layout

```text
data_acquisition/        EIA acquisition/profile code, selected CSVs, manifest, checksums
design/                  DBML and editable dimensional-model sources
docs/phase1/             Phase 1 requirements, questions, grain, ERD, and dictionary
docs/phase2/             Phase 2 plan, task mapping, and naming map
docs/phase3/             Phase 3 contracts, rubric mapping, evaluation, and guides
docs/architecture/       Editable Mermaid architecture, renderer, and rendered PNG
sql/00_setup/            One-time database command and rerunnable object installer
sql/01_staging/          Raw/typed staging, cleaning, verification, and self-test
sql/02_dw/               Conformed dimension and fact DDL
sql/03_dimension_load/   Rerunnable dimension loads
sql/04_fact_load/        ETL logs/rejects, fact upserts, expected grid, FK indexes
sql/05_quality/          Completeness, accuracy, integrity, and negative tests
sql/06_reporting/        Quality helpers and Phase 3 Q01–Q10 reporting views
sql/07_phase3_analytics/ Q01–Q10 analytical and reconciliation SQL
sql/08_phase3_olap/      Generation ROLLUP and demand CUBE
sql/09_phase3_performance/ Benchmark and candidate-index SQL
etl/                     Connection, load, quality, and master runners
bi/phase3/               Native PBIX, editable PBIP, and refresh guide
reports/phase2/          Cleaning/quality PDFs, builders, and JSON evidence
reports/phase3/          Indexing, dashboard, validation, and insight evidence
presentation/phase3/     Final presentation and team contribution artifacts
```

## Prerequisites

- PostgreSQL 16 or newer, with database-creation permission for initial setup.
- Python 3.10 or newer.
- `psql` on `PATH` for database creation and the optional consolidated installer.
- Windows and a recent Power BI Desktop for the supplied PBIX/PBIP.
- At least 2 GB of free PostgreSQL working space for data, indexes, and validation.

```powershell
python -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install -r requirements.txt
```

On macOS/Linux, activate with `source .venv/bin/activate`.

## One-time database creation

Run database creation while connected to PostgreSQL's maintenance database, not to `powerpulse_dw`:

```powershell
psql -U postgres -d postgres -v ON_ERROR_STOP=1 -f sql/00_setup/00_create_database.sql
```

For a custom database name:

```powershell
psql -U postgres -d postgres -v ON_ERROR_STOP=1 -v target_db=my_powerpulse_db -f sql/00_setup/00_create_database.sql
```

The command creates the target only when missing. The Python pipeline deliberately does not create a database while connected to that database.

## Local `.env` configuration

```powershell
Copy-Item .env.example .env
```

```dotenv
PGHOST=localhost
PGPORT=5432
PGDATABASE=powerpulse_dw
PGUSER=postgres
PGPASSWORD=your_local_password
```

Never commit `.env`. Connection tools do not print the password.

## Complete verified build

```powershell
python etl/run_complete_pipeline.py
```

The runner stops on the first failure and returns a nonzero exit code. It verifies connectivity, installs/reruns objects, loads and cleans staging, runs the cleaning self-test with restoration, loads dimensions and facts, runs formal Phase 2 quality and negative tests, installs all five Phase 3 reporting packages, and executes all current reconciliation, ROLLUP, and CUBE validation blocks.

Options:

```text
--skip-self-test       Skip the isolated staging fault-injection test.
--skip-negative-tests  Skip quality scratch-object negative tests; baseline checks still run.
--phase2-only          Stop after Phase 2 quality; do not install/validate Phase 3 views.
```

Example: `python etl/run_complete_pipeline.py --phase2-only --skip-negative-tests`.

## Individual commands

```powershell
python etl/00_test_connection.py
psql -d powerpulse_dw -v ON_ERROR_STOP=1 -f sql/00_setup/10_install_warehouse.psql
python etl/01_load_staging.py
python etl/01_load_staging.py --self-test
python etl/02_load_dimensions.py
python etl/03_load_facts.py
python etl/04_run_quality_checks.py
python etl/04_run_quality_checks.py --skip-negative-tests
python etl/08_run_phase3_final.py
```

`etl/run_all.py` remains available for the original workflow; use `run_complete_pipeline.py` for the final repository-wide build.

## Data-quality evidence

The quality runner persists `project_reporting.dq_run` and `project_reporting.dq_check_result`, including run ID, expected value, actual value, PASS/FAIL, detail, and timestamp. It writes `reports/phase2/evidence/latest_dq.json` plus a run-ID JSON. Regenerate the PDF only from measured evidence:

```powershell
python etl/04_run_quality_checks.py
python reports/phase2/build_data_quality_report.py
```

Negative tests inject duplicate grains, unknown keys, missing coverage, and fan-out only into session-local temporary objects. They prove detection and drop every scratch object; real warehouse rows are not changed.

## Phase 3 validation

```powershell
python etl/08_run_phase3_final.py
```

This installs every team reporting view and runs the dedicated reconciliation suites. The complete runner additionally executes the embedded Q03/Q04 and demand CUBE validation blocks plus the generation ROLLUP. Evaluator-facing result SQL is under `sql/07_phase3_analytics/` and `sql/08_phase3_olap/`; measured evidence is in `reports/phase3/final/validation.json`.

## Power BI opening and refresh

Open `bi/phase3/PowerPulse_Phase3.pbix` for the submitted populated report. Open `bi/phase3/PowerPulse_Phase3.pbip` for editable source, keeping its sibling `.Report` and `.SemanticModel` directories beside it.

To refresh the editable project:

1. Complete the warehouse pipeline.
2. Choose **Transform data → Edit parameters** in Power BI Desktop.
3. Set `PgServer` (`localhost` by default; use `hostname:port` if needed) and `PgDatabase` (`powerpulse_dw` by default).
4. Apply changes, enter local PostgreSQL credentials in **Data source settings**, and refresh.
5. Compare full selection and PJM/June 2025 with `reports/phase3/final/validation.json` before saving.

See the [full refresh guide](bi/phase3/model_and_refresh.md). Keep credentials and Power BI caches untracked.

## Verified baseline

These values were verified on 28 November 2026 against PostgreSQL 18.6 on a fresh disposable database and again on a complete second run:

| Control | Verified value |
|---|---:|
| Raw and clean authority-hours | 87,720 |
| Demand facts / generation facts / expected grid | 87,720 / 727,720 / 87,720 |
| Date / hour / authority / energy-source / source-snapshot dimensions | 731 / 24 / 5 / 19 / 4 |
| Observed demand / signed fuel-generation total | 3,579,543,533 / 3,511,031,819 MWh |
| Forecast-eligible pairs | 87,399 |
| Missing hours / orphan keys / duplicate grains | 0 / 0 / 0 |
| Comparable generation-total hours / flagged source discrepancies | 87,471 / 6,958 |
| Formal Phase 2 checks / negative detectors | 50/50 PASS / 5/5 PASS |
| Phase 3 reconciliation, ROLLUP, and CUBE | PASS |

The committed Phase 3 baseline remains unchanged: demand 3,579,543,533 MWh, 87,399 forecast pairs, ROLLUP 93 rows, and CUBE 30 rows. Source findings—218 NULLs in each core measure and 31,007 negative fuel observations—are retained.

## Safe reruns

Schema DDL is conditional; staging rebuilds transactionally; dimension business keys retain surrogate keys; fact upserts update only changed values; the expected grid and indexes are rerunnable; view installation is transactional; validation fails closed. A repeated complete run must retain the baseline counts and totals above.

## Official deliverables

- Phase 1 proposal, requirements/questions, facts/dimensions, grain, ERD/schema atlas, data dictionary, and source evidence.
- Phase 2 setup, physical DDL, staging/cleaning and self-test, dimensions, facts, ETL logs/rejects, expected grid, formal quality SQL, negative tests, Cleaning and Quality reports, JSON evidence, and complete runner.
- Phase 3 Q01–Q10 reporting/analytical SQL, ROLLUP/CUBE, indexing experiment/report, native PBIX, editable PBIP, dashboard screenshots, Business Insights Report, final presentation, and validation evidence.
- Editable and rendered PowerPulse end-to-end architecture diagram.

Source re-acquisition instructions are in [data_acquisition/README.md](data_acquisition/README.md).
