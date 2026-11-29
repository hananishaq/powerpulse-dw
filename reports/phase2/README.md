# Phase 2 reports and measured evidence

| Artifact | Purpose |
|---|---|
| `Data_Cleaning_Report.pdf` | Staging rules, counts, examples, and cleaning self-test |
| `Data_Quality_Report.pdf` | Measured completeness, accuracy, integrity, and negative-test results |
| `build_data_cleaning_report.py` | Cleaning-report generator |
| `build_data_quality_report.py` | Builds the quality PDF from exported JSON evidence |
| `evidence/latest_dq.json` | Most recent measured quality run |
| `evidence/dq_RUN_ID.json` | Immutable run-specific evidence |
| `evidence/phase3_baseline.json` | Phase 3 baseline captured before integration |

Reproduce and regenerate:

```text
python etl/run_complete_pipeline.py
python reports/phase2/build_data_quality_report.py
```

The PDF never invents results: it refuses unfinished evidence and reports the recorded status, run ID, server version, inputs, checks, and metrics.
