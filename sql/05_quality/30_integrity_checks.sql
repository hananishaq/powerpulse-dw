SELECT project_reporting.record_check('demand_orphan_or_null_keys', 'Integrity', 0, COUNT(*),
 'Every demand dimension reference resolves')
FROM project_dw.fact_hourly_demand fact
LEFT JOIN project_dw.dim_balancing_authority authority USING (authority_key)
LEFT JOIN project_dw.dim_date date_dimension USING (date_key)
LEFT JOIN project_dw.dim_hour hour_dimension USING (hour_key)
LEFT JOIN project_dw.dim_source_snapshot snapshot USING (source_snapshot_key)
WHERE authority.authority_key IS NULL OR date_dimension.date_key IS NULL
   OR hour_dimension.hour_key IS NULL OR snapshot.source_snapshot_key IS NULL;
SELECT project_reporting.record_check('generation_orphan_or_null_keys', 'Integrity', 0, COUNT(*),
 'Every generation dimension reference resolves')
FROM project_dw.fact_hourly_generation fact
LEFT JOIN project_dw.dim_balancing_authority authority USING (authority_key)
LEFT JOIN project_dw.dim_date date_dimension USING (date_key)
LEFT JOIN project_dw.dim_hour hour_dimension USING (hour_key)
LEFT JOIN project_dw.dim_energy_source energy_source USING (energy_source_key)
LEFT JOIN project_dw.dim_source_snapshot snapshot USING (source_snapshot_key)
WHERE authority.authority_key IS NULL OR date_dimension.date_key IS NULL
   OR hour_dimension.hour_key IS NULL OR energy_source.energy_source_key IS NULL
   OR snapshot.source_snapshot_key IS NULL;
SELECT project_reporting.record_check('duplicate_demand_grains', 'Integrity', 0, COUNT(*),
 'Demand business key is authority + UTC hour')
FROM (
 SELECT authority_key, utc_hour_end
 FROM project_dw.fact_hourly_demand
 GROUP BY authority_key, utc_hour_end HAVING COUNT(*) > 1
) duplicates;
SELECT project_reporting.record_check('duplicate_generation_grains', 'Integrity', 0, COUNT(*),
 'Generation business key adds original fuel category')
FROM (
 SELECT authority_key, utc_hour_end, energy_source_key
 FROM project_dw.fact_hourly_generation
 GROUP BY authority_key, utc_hour_end, energy_source_key HAVING COUNT(*) > 1
) duplicates;
SELECT project_reporting.record_check('unmatched_staging_dimensions', 'Integrity', 0, COUNT(*),
 'Dimension candidates are checked before inner joins can hide missing mappings')
FROM project_staging.stg_eia930_balance_clean staging
LEFT JOIN project_dw.dim_balancing_authority authority
  ON authority.authority_code = staging.authority_code
LEFT JOIN project_dw.dim_date date_dimension
  ON date_dimension.calendar_date = staging.data_date
LEFT JOIN project_dw.dim_hour hour_dimension
  ON hour_dimension.hour_ending = EXTRACT(HOUR FROM staging.local_hour_end)
LEFT JOIN project_dw.dim_source_snapshot snapshot
  ON snapshot.file_name = staging.source_file
 AND snapshot.sha256 = staging.source_sha256
WHERE authority.authority_key IS NULL OR date_dimension.date_key IS NULL
   OR hour_dimension.hour_key IS NULL OR snapshot.source_snapshot_key IS NULL;
SELECT project_reporting.record_check('unmatched_fuel_mapping', 'Integrity', 0, COUNT(*),
 'Every original fuel header resolves to a conformed dimension member')
FROM project_staging.stg_energy_source_mapping mapping
LEFT JOIN project_dw.dim_energy_source energy_source
  ON energy_source.source_column = mapping.source_column
WHERE energy_source.energy_source_key IS NULL;
SELECT project_reporting.record_check('dimension_source_hash_mismatches', 'Integrity', 0, COUNT(*),
 'Every manifest file/hash resolves to immutable source lineage')
FROM project_staging.stg_source_file staging
LEFT JOIN project_dw.dim_source_snapshot snapshot
  ON snapshot.file_name = staging.file_name AND snapshot.sha256 = staging.sha256
WHERE snapshot.source_snapshot_key IS NULL OR
 ROW(snapshot.source_url, snapshot.source_row_count, snapshot.retrieved_at_utc)
 IS DISTINCT FROM
 ROW(staging.source_url, staging.source_row_count, staging.retrieved_at_utc);
SELECT project_reporting.record_check('fuel_category_semantics', 'Integrity', 0, COUNT(*),
 'Fuel labels and groups agree with the supplied reference CSV')
FROM dq_source_fuel_reference source
FULL JOIN project_dw.dim_energy_source dimension USING (source_column)
WHERE source.source_column IS NULL OR dimension.source_column IS NULL OR
 ROW(source.source_label, source.source_group)
 IS DISTINCT FROM ROW(dimension.source_label, dimension.source_group);
SELECT project_reporting.record_check('authority_reference_attributes', 'Integrity', 0, COUNT(*),
 'Authority and region attributes agree with the supplied reference CSV')
FROM dq_source_authority_reference source
FULL JOIN project_dw.dim_balancing_authority dimension USING (authority_code)
WHERE source.authority_code IS NULL OR dimension.authority_code IS NULL OR
 ROW(source.authority_name, source.region_code, source.region_name)
 IS DISTINCT FROM
 ROW(dimension.authority_name, dimension.region_code, dimension.region_name);
SELECT project_reporting.record_check('date_dimension_attributes', 'Integrity', 0, COUNT(*),
 'Calendar attributes are deterministic functions of operating date')
FROM project_dw.dim_date
WHERE ROW(calendar_year, quarter_number, month_number, iso_week_year,
          iso_week_number, weekday_number, season)
 IS DISTINCT FROM ROW(
    EXTRACT(YEAR FROM calendar_date)::smallint,
    EXTRACT(QUARTER FROM calendar_date)::smallint,
    EXTRACT(MONTH FROM calendar_date)::smallint,
    EXTRACT(ISOYEAR FROM calendar_date)::smallint,
    EXTRACT(WEEK FROM calendar_date)::smallint,
    EXTRACT(ISODOW FROM calendar_date)::smallint,
    CASE WHEN EXTRACT(MONTH FROM calendar_date) IN (12,1,2) THEN 'Winter'
         WHEN EXTRACT(MONTH FROM calendar_date) IN (3,4,5) THEN 'Spring'
         WHEN EXTRACT(MONTH FROM calendar_date) IN (6,7,8) THEN 'Summer'
         ELSE 'Autumn' END
 );
SELECT project_reporting.record_check('hour_dimension_attributes', 'Integrity', 0, COUNT(*),
 'Hour labels remain zero-padded 00-23 source-local hour-ending buckets')
FROM project_dw.dim_hour
WHERE hour_ending NOT BETWEEN 0 AND 23
   OR hour_label <> LPAD(hour_ending::text, 2, '0');
