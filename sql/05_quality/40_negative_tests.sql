-- All mutations occur in session-local temporary tables. No warehouse row is
-- changed; every scratch object is explicitly dropped before the script ends.
CREATE TEMP TABLE dq_test_demand AS
SELECT * FROM project_dw.fact_hourly_demand LIMIT 1;
INSERT INTO dq_test_demand SELECT * FROM dq_test_demand;
SELECT project_reporting.record_check(
 'negative_duplicate_detector', 'Negative test', 1, COUNT(*),
 'Injected duplicate grain was detected in an unconstrained scratch copy')
FROM (
 SELECT authority_key, utc_hour_end FROM dq_test_demand
 GROUP BY authority_key, utc_hour_end HAVING COUNT(*) > 1
) duplicate;

UPDATE dq_test_demand SET authority_key = -1;
SELECT project_reporting.record_check(
 'negative_orphan_detector', 'Negative test', 2, COUNT(*),
 'Both injected unknown-authority references were detected')
FROM dq_test_demand fact
LEFT JOIN project_dw.dim_balancing_authority authority USING (authority_key)
WHERE authority.authority_key IS NULL;
DROP TABLE dq_test_demand;

CREATE TEMP TABLE dq_test_coverage AS
SELECT * FROM project_reporting.vw_dq_expected_hours;
DELETE FROM dq_test_coverage WHERE authority_code = 'CISO';
SELECT project_reporting.record_check(
 'negative_missing_authority_detector', 'Negative test', 17544, COUNT(*),
 'Independent coverage detects an entirely removed authority')
FROM project_reporting.vw_dq_expected_hours expected
LEFT JOIN dq_test_coverage actual USING (authority_code, utc_hour_end)
WHERE actual.authority_code IS NULL;
DROP TABLE dq_test_coverage;

CREATE TEMP TABLE dq_test_boundary AS
SELECT * FROM project_reporting.vw_dq_expected_hours;
DELETE FROM dq_test_boundary
WHERE authority_code = 'CISO'
  AND utc_hour_end = (
      SELECT MIN(utc_hour_end) FROM dq_test_boundary
      WHERE authority_code = 'CISO'
  );
SELECT project_reporting.record_check(
 'negative_boundary_hour_detector', 'Negative test', 1, COUNT(*),
 'Independent coverage detects a removed first boundary hour')
FROM project_reporting.vw_dq_expected_hours expected
LEFT JOIN dq_test_boundary actual USING (authority_code, utc_hour_end)
WHERE actual.authority_code IS NULL;
DROP TABLE dq_test_boundary;

WITH sample AS (
 SELECT authority_key, utc_hour_end, actual_demand_mw
 FROM project_dw.fact_hourly_demand
 WHERE actual_demand_mw > 0 ORDER BY demand_key LIMIT 1
), multiplied AS (
 SELECT sample.* FROM sample CROSS JOIN generate_series(1, 2)
)
SELECT project_reporting.record_check(
 'negative_fanout_detector', 'Negative test', 1,
 CASE WHEN (SELECT SUM(actual_demand_mw) FROM multiplied)
              > (SELECT SUM(actual_demand_mw) FROM sample)
      THEN 1 ELSE 0 END,
 'Unsafe mixed-grain join changes demand totals and is detected');
