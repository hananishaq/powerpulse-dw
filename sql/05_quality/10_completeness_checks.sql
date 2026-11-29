SELECT project_reporting.record_check('demand_count', 'Completeness', 87720, COUNT(*),
 'Every source authority-hour is retained, including rows with NULL measures')
FROM project_dw.fact_hourly_demand;
SELECT project_reporting.record_check('generation_count', 'Completeness', 727720, COUNT(*),
 'One fact exists for each numeric reported fuel cell')
FROM project_dw.fact_hourly_generation;
SELECT project_reporting.record_check('expected_grid_count', 'Completeness', 87720, COUNT(*),
 'Expected authority/hour coverage comes from the frozen source profile')
FROM project_reporting.vw_dq_expected_hours;
SELECT project_reporting.record_check('missing_expected_hours', 'Completeness', 0, COUNT(*),
 'No expected authority/hour is absent from the demand fact')
FROM project_reporting.vw_dq_expected_hours expected
LEFT JOIN project_reporting.vw_dq_demand_detail actual
    USING (authority_code, utc_hour_end)
WHERE actual.demand_key IS NULL;
SELECT project_reporting.record_check('unexpected_demand_hours', 'Completeness', 0, COUNT(*),
 'No demand fact falls outside frozen expected coverage')
FROM project_reporting.vw_dq_demand_detail actual
LEFT JOIN project_reporting.vw_dq_expected_hours expected
    USING (authority_code, utc_hour_end)
WHERE expected.authority_code IS NULL;
SELECT project_reporting.record_check('null_actual', 'Completeness', 218, COUNT(*),
 'Legitimate source blanks are retained as NULL, not zero')
FROM project_dw.fact_hourly_demand WHERE actual_demand_mw IS NULL;
SELECT project_reporting.record_check('null_forecast', 'Completeness', 218, COUNT(*),
 'Legitimate source forecast blanks are retained')
FROM project_dw.fact_hourly_demand WHERE forecast_demand_mw IS NULL;
SELECT project_reporting.record_check('null_total_generation', 'Completeness', 218, COUNT(*),
 'Legitimate source total-generation blanks are retained')
FROM project_dw.fact_hourly_demand WHERE total_generation_mw IS NULL;
SELECT project_reporting.record_check('any_core_null', 'Completeness', 316, COUNT(*),
 'Authority-hours with at least one missing core measure')
FROM project_dw.fact_hourly_demand
WHERE actual_demand_mw IS NULL OR forecast_demand_mw IS NULL
   OR total_generation_mw IS NULL;
SELECT project_reporting.record_check('all_core_null', 'Completeness', 120, COUNT(*),
 'Authority-hours with all three core measures missing are retained')
FROM project_dw.fact_hourly_demand
WHERE actual_demand_mw IS NULL AND forecast_demand_mw IS NULL
  AND total_generation_mw IS NULL;
SELECT project_reporting.record_check('raw_manifest_rows', 'Completeness',
 (SELECT SUM(selected_row_count) FROM project_staging.stg_source_file), COUNT(*),
 'Raw landing count equals the selected subset manifest')
FROM project_staging.stg_eia930_balance_raw;
SELECT project_reporting.record_check('raw_per_file_mismatches', 'Completeness', 0, COUNT(*),
 'Every source file reconciles independently to its manifest count')
FROM (
 SELECT manifest.file_name
 FROM project_staging.stg_source_file manifest
 LEFT JOIN project_staging.stg_eia930_balance_raw raw
   ON raw.source_file = manifest.file_name
 GROUP BY manifest.file_name, manifest.selected_row_count
 HAVING COUNT(raw.raw_row_id) <> manifest.selected_row_count
) mismatch;
SELECT project_reporting.record_check('clean_count', 'Completeness', 87720, COUNT(*),
 'Frozen baseline contains all typed staging rows')
FROM project_staging.stg_eia930_balance_clean;
SELECT project_reporting.record_check('baseline_exceptions', 'Completeness', 0, COUNT(*),
 'No cleaning exceptions remain after the isolated self-test restores baseline data')
FROM project_staging.stg_load_exception;
SELECT project_reporting.record_check(
 'dimension_' || label, 'Completeness', expected, actual,
 'Required conformed dimension has its expected members')
FROM (
 SELECT 'date' AS label, 731 AS expected, COUNT(*) AS actual FROM project_dw.dim_date
 UNION ALL SELECT 'hour', 24, COUNT(*) FROM project_dw.dim_hour
 UNION ALL SELECT 'authority', 5, COUNT(*) FROM project_dw.dim_balancing_authority
 UNION ALL SELECT 'energy_source', 19, COUNT(*) FROM project_dw.dim_energy_source
 UNION ALL SELECT 'source_snapshot', 4, COUNT(*) FROM project_dw.dim_source_snapshot
) counts;
