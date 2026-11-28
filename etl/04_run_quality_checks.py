#!/usr/bin/env python3
"""Run formal Phase 2 quality checks and export reproducible JSON evidence."""
import argparse
import uuid

from psycopg.rows import dict_row
from psycopg.types.json import Jsonb

from common import EVIDENCE, connect, revision, run_sql, write_json
from source_evidence import load_source_evidence

CHECK_FILES = (
    "10_completeness_checks.sql",
    "20_accuracy_checks.sql",
    "30_integrity_checks.sql",
)


def run_quality(negative_tests=True):
    run_id = uuid.uuid4()
    error = None
    results = []
    metadata = None
    inputs = []
    metrics = {}
    with connect(autocommit=True, row_factory=dict_row) as conn:
        run_sql(conn, "sql/00_setup/01_create_schemas.sql")
        run_sql(conn, "sql/05_quality/00_create_dq_result_table.sql")
        run_sql(conn, "sql/06_reporting/00_quality_base_views.sql")
        server_version = conn.execute("SHOW server_version").fetchone()["server_version"]
        conn.execute("""
            INSERT INTO project_reporting.dq_run
                (run_id, status, source_commit, server_version)
            VALUES (%s, 'RUNNING', %s, %s)
        """, (run_id, revision(), server_version))
        conn.execute("SELECT set_config('powerpulse.dq_run_id', %s, false)",
                     (str(run_id),))
        try:
            for table in (
                "dim_date", "dim_hour", "dim_balancing_authority",
                "dim_energy_source", "dim_source_snapshot",
                "fact_hourly_demand", "fact_hourly_generation",
            ):
                from psycopg import sql
                conn.execute(sql.SQL("ANALYZE project_dw.{}").format(sql.Identifier(table)))
            with conn.transaction():
                inputs = load_source_evidence(conn)
                conn.execute("""
                    UPDATE project_reporting.dq_run SET input_files = %s
                    WHERE run_id = %s
                """, (Jsonb(inputs), run_id))
            files = list(CHECK_FILES)
            if negative_tests:
                files.append("40_negative_tests.sql")
            for filename in files:
                print(f"Quality stage: {filename}", flush=True)
                with conn.transaction():
                    run_sql(conn, f"sql/05_quality/{filename}")
            failed = conn.execute("""
                SELECT COUNT(*) AS count
                FROM project_reporting.dq_check_result
                WHERE run_id = %s AND status = 'FAIL'
            """, (run_id,)).fetchone()["count"]
            status = "FAIL" if failed else "PASS"
            metrics = conn.execute("""
                SELECT
                  (SELECT COUNT(*) FROM project_dw.fact_hourly_demand) AS demand_rows,
                  (SELECT COUNT(*) FROM project_dw.fact_hourly_generation) AS generation_rows,
                  (SELECT SUM(actual_demand_mw)
                   FROM project_dw.fact_hourly_demand) AS demand_mwh,
                  (SELECT SUM(generation_mw)
                   FROM project_dw.fact_hourly_generation) AS generation_mwh,
                  (SELECT COUNT(*) FROM project_dw.fact_hourly_demand
                   WHERE actual_demand_mw > 0
                     AND forecast_demand_mw >= 0) AS forecast_eligible_pairs
            """).fetchone()
        except (Exception, KeyboardInterrupt) as exc:
            status = "ERROR"
            error = str(exc)
        conn.execute("""
            UPDATE project_reporting.dq_run
            SET completed_at = clock_timestamp(), status = %s, error_message = %s
            WHERE run_id = %s
        """, (status, error, run_id))
        metadata = conn.execute(
            "SELECT * FROM project_reporting.dq_run WHERE run_id = %s", (run_id,)
        ).fetchone()
        results = conn.execute("""
            SELECT check_name, category, expected, actual, status, detail, checked_at
            FROM project_reporting.dq_check_result
            WHERE run_id = %s ORDER BY result_id
        """, (run_id,)).fetchall()

    payload = {
        "run": metadata,
        "checks": results,
        "metrics": metrics,
        "negative_tests_requested": negative_tests,
        "input_files": inputs,
    }
    write_json(EVIDENCE / f"dq_{run_id}.json", payload)
    write_json(EVIDENCE / "latest_dq.json", payload)
    passed = sum(result["status"] == "PASS" for result in results)
    print(f"Quality {status}: {passed}/{len(results)} checks; run {run_id}", flush=True)
    for result in results:
        if result["status"] == "FAIL":
            print(f"FAIL {result['check_name']}: expected={result['expected']} "
                  f"actual={result['actual']}")
    if error:
        print(f"Quality error: {error}")
    return payload


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--skip-negative-tests", action="store_true",
        help="Skip isolated scratch-object fault injection; baseline checks still run",
    )
    args = parser.parse_args()
    result = run_quality(not args.skip_negative_tests)
    raise SystemExit(0 if result["run"]["status"] == "PASS" else 1)


if __name__ == "__main__":
    main()
