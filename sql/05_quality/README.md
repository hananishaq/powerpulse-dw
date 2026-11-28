# Formal Phase 2 data quality

Run after staging, dimensions, and facts:

```text
python etl/04_run_quality_checks.py
```

The package records completeness, accuracy, integrity, and isolated negative tests in `project_reporting.dq_run` and `project_reporting.dq_check_result`. Every result includes a run ID, expected value, actual value, PASS/FAIL, detail, and timestamp. Independent CSV parsing verifies hashes, source/staging/fact rows, totals, lineage, forecast eligibility, mappings, duplicate grains, foreign keys, and join safety.

Negative tests use temporary unconstrained copies, inject duplicate/orphan/missing-coverage/fan-out faults, and explicitly remove scratch objects. Use `--skip-negative-tests` only when fault injection is intentionally omitted.

Measured JSON is written under `reports/phase2/evidence/`. Build the PDF with `python reports/phase2/build_data_quality_report.py`.
