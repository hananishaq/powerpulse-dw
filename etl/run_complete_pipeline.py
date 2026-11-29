#!/usr/bin/env python3
"""Build and validate PowerPulse from an already-created PostgreSQL database.

The database itself is intentionally not created here. See
sql/00_setup/00_create_database.sql for that one-time maintenance command.
"""
import argparse
from datetime import datetime, timezone
import subprocess
import sys

from common import ROOT, connect, run_sql

OBJECT_SCRIPTS = (
    "sql/00_setup/01_create_schemas.sql",
    "sql/01_staging/00_create_staging_tables.sql",
    "sql/02_dw/00_create_dimensions.sql",
    "sql/02_dw/01_create_facts.sql",
    "sql/04_fact_load/00_create_etl_run_log.sql",
    "sql/04_fact_load/01_create_etl_reject.sql",
    "sql/05_quality/00_create_dq_result_table.sql",
)

EMBEDDED_VALIDATION_SCRIPTS = (
    "sql/07_phase3_analytics/p2_q03_q04.sql",
    "sql/08_phase3_olap/02_cube_demand.sql",
)


def timestamp():
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def run_python(name, script, *arguments):
    print(f"\n[{timestamp()}] START  {name}", flush=True)
    command = [sys.executable, str(ROOT / "etl" / script), *arguments]
    result = subprocess.run(command, cwd=ROOT)
    if result.returncode:
        print(f"[{timestamp()}] FAIL   {name} (exit {result.returncode})", flush=True)
        raise SystemExit(result.returncode)
    print(f"[{timestamp()}] PASS   {name}", flush=True)


def verify_database():
    print(f"\n[{timestamp()}] START  Target database availability", flush=True)
    try:
        with connect() as conn:
            name, version = conn.execute(
                "SELECT current_database(), current_setting('server_version')"
            ).fetchone()
    except Exception as exc:
        print(f"[{timestamp()}] FAIL   Target database availability: {exc}", flush=True)
        raise SystemExit(1) from None
    print(f"Connected to {name} on PostgreSQL {version}")
    print(f"[{timestamp()}] PASS   Target database availability", flush=True)


def install_objects():
    print(f"\n[{timestamp()}] START  Required schemas and warehouse objects", flush=True)
    try:
        with connect() as conn:
            for script in OBJECT_SCRIPTS:
                print(f"  {script}", flush=True)
                run_sql(conn, script)
    except Exception as exc:
        print(f"[{timestamp()}] FAIL   Required schemas and warehouse objects: {exc}",
              flush=True)
        raise SystemExit(1) from None
    print(f"[{timestamp()}] PASS   Required schemas and warehouse objects", flush=True)


def validate_phase3_sql():
    print(f"\n[{timestamp()}] START  Phase 3 analytical and OLAP validation", flush=True)
    try:
        with connect() as conn:
            conn.execute("SET LOCAL statement_timeout = '180s'")
            # 08_run_phase3_final.py already executes the dedicated P1, P3,
            # and P4 validation files; P4 covers Q07-Q10. P2 and CUBE keep
            # their validation DO blocks beside their analytical queries.
            # Execute those blocks without materializing every presentation
            # result set, which can consume large PostgreSQL temporary space.
            for script in EMBEDDED_VALIDATION_SCRIPTS:
                print(f"  embedded validation from {script}", flush=True)
                sql_text = (ROOT / script).read_text(encoding="utf-8")
                marker = "DO $$"
                if marker not in sql_text:
                    raise RuntimeError(f"No embedded validation block in {script}")
                conn.execute(sql_text[sql_text.index(marker):])
            print("  sql/08_phase3_olap/01_rollup_generation.sql", flush=True)
            run_sql(conn, "sql/08_phase3_olap/01_rollup_generation.sql")
            # These scripts are read-only apart from temporary validation fixtures.
            # Roll back so the validation stage cannot alter warehouse state.
            conn.rollback()
    except Exception as exc:
        print(f"[{timestamp()}] FAIL   Phase 3 analytical and OLAP validation: {exc}",
              flush=True)
        raise SystemExit(1) from None
    print(f"[{timestamp()}] PASS   Phase 3 analytical and OLAP validation", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--skip-self-test", action="store_true",
        help="Skip staging fault-injection self-test after normal cleaning",
    )
    parser.add_argument(
        "--skip-negative-tests", action="store_true",
        help="Skip Phase 2 quality scratch-object negative tests",
    )
    parser.add_argument(
        "--phase2-only", action="store_true",
        help="Stop after formal Phase 2 quality checks; do not install Phase 3 views",
    )
    args = parser.parse_args()

    print("PowerPulse complete verified pipeline", flush=True)
    verify_database()
    install_objects()
    run_python("Staging load and cleaning", "01_load_staging.py")
    if not args.skip_self_test:
        run_python("Cleaning self-test and restoration", "01_load_staging.py", "--self-test")
    run_python("Conformed dimension load", "02_load_dimensions.py")
    run_python("Demand and generation fact load", "03_load_facts.py")
    quality_args = ("--skip-negative-tests",) if args.skip_negative_tests else ()
    run_python("Formal Phase 2 data quality", "04_run_quality_checks.py", *quality_args)
    if not args.phase2_only:
        run_python("All Phase 3 reporting views and reconciliations",
                   "08_run_phase3_final.py")
        validate_phase3_sql()

    completed_scope = "Phase 2" if args.phase2_only else "Phase 2 + Phase 3"
    print("\n" + "=" * 72)
    print(f"PIPELINE PASS: {completed_scope} completed and validated.")
    print("Safe rerun controls: upserts, stable business keys, and reconciliation gates.")
    print("=" * 72, flush=True)


if __name__ == "__main__":
    main()
