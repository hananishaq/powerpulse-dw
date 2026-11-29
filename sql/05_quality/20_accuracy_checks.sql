-- Independent source-to-staging and source-to-fact comparisons detect both
-- missing rows and compensating errors.
SELECT project_reporting.record_check('source_to_staging_core', 'Accuracy', 0, COUNT(*),
 'NULL-safe source comparison includes measures, time, and lineage')
FROM dq_source_core source
FULL JOIN project_staging.stg_eia930_balance_clean staging
  ON staging.authority_code = source.authority_code
 AND staging.utc_hour_end = source.utc_hour_end
WHERE source.authority_code IS NULL OR staging.authority_code IS NULL OR
 ROW(source.calendar_date, source.local_hour_end, source.utc_offset_minutes,
     source.actual_demand_mw, source.forecast_demand_mw,
     source.total_generation_mw, source.file_name, source.sha256,
     source.source_row_number)
 IS DISTINCT FROM
 ROW(staging.data_date, staging.local_hour_end, staging.utc_offset_minutes,
     staging.actual_demand_mw, staging.forecast_demand_mw,
     staging.total_generation_mw, staging.source_file,
     staging.source_sha256::text, staging.source_row);

SELECT project_reporting.record_check('staging_to_demand_fact', 'Accuracy', 0, COUNT(*),
 'Typed staging and demand fact agree at the authority/UTC-hour grain')
FROM project_staging.stg_eia930_balance_clean staging
FULL JOIN project_reporting.vw_dq_demand_detail fact
  ON fact.authority_code = staging.authority_code
 AND fact.utc_hour_end = staging.utc_hour_end
WHERE staging.authority_code IS NULL OR fact.authority_code IS NULL OR
 ROW(staging.data_date, staging.local_hour_end, staging.utc_offset_minutes,
     staging.actual_demand_mw, staging.forecast_demand_mw,
     staging.total_generation_mw, staging.source_file,
     staging.source_sha256::text, staging.source_row)
 IS DISTINCT FROM
 ROW(fact.calendar_date, fact.local_hour_end, fact.utc_offset_minutes,
     fact.actual_demand_mw, fact.forecast_demand_mw,
     fact.total_generation_mw, fact.file_name, fact.sha256::text,
     fact.source_row_number);

SELECT project_reporting.record_check('source_to_demand_fact', 'Accuracy', 0, COUNT(*),
 'Independent CSV parse agrees with every demand fact attribute')
FROM dq_source_core source
FULL JOIN project_reporting.vw_dq_demand_detail fact
    USING (authority_code, utc_hour_end)
WHERE source.authority_code IS NULL OR fact.authority_code IS NULL OR
 ROW(source.calendar_date, source.local_hour_end, source.hour_ending,
     source.utc_offset_minutes, source.actual_demand_mw,
     source.forecast_demand_mw, source.total_generation_mw,
     source.file_name, source.sha256, source.source_row_number)
 IS DISTINCT FROM
 ROW(fact.calendar_date, fact.local_hour_end, fact.hour_ending,
     fact.utc_offset_minutes, fact.actual_demand_mw,
     fact.forecast_demand_mw, fact.total_generation_mw,
     fact.file_name, fact.sha256::text, fact.source_row_number);

SELECT project_reporting.record_check('source_to_generation_fact', 'Accuracy', 0, COUNT(*),
 'Independent numeric fuel cells agree with generation facts')
FROM dq_source_fuel source
FULL JOIN project_reporting.vw_dq_generation_detail fact
    USING (authority_code, utc_hour_end, source_column)
WHERE source.authority_code IS NULL OR fact.authority_code IS NULL OR
 ROW(source.generation_mw, source.file_name, source.sha256,
     source.source_row_number)
 IS DISTINCT FROM
 ROW(fact.generation_mw, fact.file_name, fact.sha256::text,
     fact.source_row_number);

SELECT project_reporting.record_check('demand_total_difference_mwh', 'Accuracy', 0,
 (SELECT SUM(actual_demand_mw) FROM project_dw.fact_hourly_demand)
 -(SELECT SUM(actual_demand_mw) FROM dq_source_core),
 'Observed hourly demand total equals the independent source total');
SELECT project_reporting.record_check('generation_total_difference_mwh', 'Accuracy', 0,
 (SELECT SUM(generation_mw) FROM project_dw.fact_hourly_generation)
 -(SELECT SUM(generation_mw) FROM dq_source_fuel),
 'Signed reported fuel generation total equals the independent source total');
SELECT project_reporting.record_check('generation_count_difference', 'Accuracy', 0,
 (SELECT COUNT(*) FROM project_dw.fact_hourly_generation)
 -(SELECT COUNT(*) FROM dq_source_fuel),
 'Staging/source numeric fuel observations reconcile to generation facts');
SELECT project_reporting.record_check('negative_fuel_retained', 'Accuracy', 31007, COUNT(*),
 'Negative reported net generation is valid source data and remains signed')
FROM project_dw.fact_hourly_generation WHERE generation_mw < 0;
SELECT project_reporting.record_check('forecast_eligible_pairs', 'Accuracy', 87399, COUNT(*),
 'Forecast population requires actual > 0 and forecast >= 0')
FROM project_dw.fact_hourly_demand
WHERE actual_demand_mw > 0 AND forecast_demand_mw >= 0;
SELECT project_reporting.record_check('reconciliation_comparable', 'Accuracy', 87471, COUNT(*),
 'Fuel-total comparison requires a reported total and at least one fuel value')
FROM project_reporting.vw_dq_hourly_comparison
WHERE reconciliation_comparable;
SELECT project_reporting.record_check('reconciliation_flags', 'Accuracy', 6958, COUNT(*),
 'Known source diagnostic: residual exceeds max(10 MW, 1% of total)')
FROM project_reporting.vw_dq_hourly_comparison WHERE reconciliation_flagged;
SELECT project_reporting.record_check('reconciliation_pjm_flags', 'Accuracy', 6873, COUNT(*),
 'Known PJM source discrepancies are disclosed, not corrected')
FROM project_reporting.vw_dq_hourly_comparison
WHERE reconciliation_flagged AND authority_code = 'PJM';
SELECT project_reporting.record_check('reconciliation_erco_flags', 'Accuracy', 85, COUNT(*),
 'Known ERCO source discrepancies are disclosed, not corrected')
FROM project_reporting.vw_dq_hourly_comparison
WHERE reconciliation_flagged AND authority_code = 'ERCO';
SELECT project_reporting.record_check('safe_join_row_difference', 'Accuracy', 0,
 (SELECT COUNT(*) FROM project_reporting.vw_dq_hourly_comparison)
 -(SELECT COUNT(*) FROM project_dw.fact_hourly_demand),
 'Generation is aggregated to authority/hour before joining demand');
SELECT project_reporting.record_check('safe_join_demand_difference', 'Accuracy', 0,
 (SELECT SUM(actual_demand_mw) FROM project_reporting.vw_dq_hourly_comparison)
 -(SELECT SUM(actual_demand_mw) FROM project_dw.fact_hourly_demand),
 'The generation comparison does not multiply demand totals');
