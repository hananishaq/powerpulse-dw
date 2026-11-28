-- Phase 2 quality helpers. Names are deliberately separate from the Phase 3
-- Q01-Q10 views, whose analytical definitions remain unchanged.
CREATE SCHEMA IF NOT EXISTS project_reporting;

CREATE OR REPLACE VIEW project_reporting.vw_dq_demand_detail AS
SELECT f.*, a.authority_code, a.authority_name, a.region_code,
       d.calendar_date, d.calendar_year, d.month_number, d.season,
       d.weekday_number, h.hour_ending, ss.file_name, ss.sha256
FROM project_dw.fact_hourly_demand f
JOIN project_dw.dim_balancing_authority a USING (authority_key)
JOIN project_dw.dim_date d USING (date_key)
JOIN project_dw.dim_hour h USING (hour_key)
JOIN project_dw.dim_source_snapshot ss USING (source_snapshot_key);

CREATE OR REPLACE VIEW project_reporting.vw_dq_generation_detail AS
SELECT f.*, a.authority_code, d.calendar_date, d.calendar_year,
       d.month_number, h.hour_ending, e.source_column, e.source_group,
       e.source_label, ss.file_name, ss.sha256
FROM project_dw.fact_hourly_generation f
JOIN project_dw.dim_balancing_authority a USING (authority_key)
JOIN project_dw.dim_date d USING (date_key)
JOIN project_dw.dim_hour h USING (hour_key)
JOIN project_dw.dim_energy_source e USING (energy_source_key)
JOIN project_dw.dim_source_snapshot ss USING (source_snapshot_key);

CREATE OR REPLACE VIEW project_reporting.vw_dq_generation_hourly AS
SELECT authority_key, utc_hour_end,
       SUM(generation_mw) AS available_fuel_mw,
       COUNT(*) AS reported_fuel_observations,
       COUNT(*) FILTER (WHERE generation_mw < 0) AS negative_fuel_observations
FROM project_reporting.vw_dq_generation_detail
GROUP BY authority_key, utc_hour_end;

CREATE OR REPLACE VIEW project_reporting.vw_dq_hourly_comparison AS
SELECT d.*, g.available_fuel_mw, g.reported_fuel_observations,
       g.negative_fuel_observations,
       g.available_fuel_mw - d.total_generation_mw AS residual_mw,
       (d.total_generation_mw IS NOT NULL AND g.reported_fuel_observations > 0)
           AS reconciliation_comparable,
       CASE WHEN d.total_generation_mw IS NOT NULL
                  AND g.reported_fuel_observations > 0
            THEN ABS(g.available_fuel_mw - d.total_generation_mw)
                 > GREATEST(10::numeric, 0.01 * ABS(d.total_generation_mw))
       END AS reconciliation_flagged
FROM project_reporting.vw_dq_demand_detail d
LEFT JOIN project_reporting.vw_dq_generation_hourly g
    USING (authority_key, utc_hour_end);

CREATE OR REPLACE VIEW project_reporting.vw_dq_expected_hours AS
SELECT coverage.authority_code, hours.utc_hour_end,
       ((hours.utc_hour_end AT TIME ZONE coverage.time_zone)
           - INTERVAL '1 second')::date AS operating_date
FROM project_reporting.dq_expected_coverage coverage
CROSS JOIN LATERAL generate_series(
    coverage.first_utc, coverage.last_utc, INTERVAL '1 hour'
) hours(utc_hour_end);
