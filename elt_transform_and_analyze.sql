-- Run elt_staging_load.sql first. MySQL 8.0+.
CREATE DATABASE IF NOT EXISTS ward_wait_elt;
USE ward_wait_elt;

CREATE TABLE IF NOT EXISTS ward_wait_daily (
    wait_date DATE NOT NULL,
    hospital_code VARCHAR(12) NOT NULL,
    daily_median_wait DECIMAL(18,8) NOT NULL,
    PRIMARY KEY (wait_date, hospital_code)
);


START TRANSACTION;
DELETE FROM ward_wait_daily;
INSERT INTO ward_wait_daily (wait_date, hospital_code, daily_median_wait)
SELECT wait_date, hospital_code, ROUND(daily_median_wait, 8)
FROM (
SELECT wait_date, 'AH' AS hospital_code, ah AS daily_median_wait FROM stg_hospital_wait
UNION ALL
SELECT wait_date, 'CGH' AS hospital_code, cgh AS daily_median_wait FROM stg_hospital_wait
UNION ALL
SELECT wait_date, 'KTPH' AS hospital_code, ktph AS daily_median_wait FROM stg_hospital_wait
UNION ALL
SELECT wait_date, 'NTFGH' AS hospital_code, ntfgh AS daily_median_wait FROM stg_hospital_wait
UNION ALL
SELECT wait_date, 'NUH(A)' AS hospital_code, nuh_a AS daily_median_wait FROM stg_hospital_wait
UNION ALL
SELECT wait_date, 'SGH' AS hospital_code, sgh AS daily_median_wait FROM stg_hospital_wait
UNION ALL
SELECT wait_date, 'SKH' AS hospital_code, skh AS daily_median_wait FROM stg_hospital_wait
UNION ALL
SELECT wait_date, 'TTSH' AS hospital_code, ttsh AS daily_median_wait FROM stg_hospital_wait
UNION ALL
SELECT wait_date, 'WH' AS hospital_code, wh AS daily_median_wait FROM stg_hospital_wait
) AS hospital_days
WHERE daily_median_wait IS NOT NULL;
COMMIT;

SELECT COUNT(*) AS observations, COUNT(DISTINCT hospital_code) AS hospitals,
       MIN(wait_date) AS first_date, MAX(wait_date) AS last_date
FROM ward_wait_daily;

SELECT hospital_code, COUNT(*) AS days_reported, MIN(wait_date) AS first_date,
       SUM(daily_median_wait = 0) AS zero_days
FROM ward_wait_daily
GROUP BY hospital_code;

-- Compare the eight hospitals with complete coverage. Keep WH in the source table.
CREATE OR REPLACE VIEW wait_analysis_groups AS
SELECT 'month' AS grain, YEAR(wait_date) AS report_year,
       MONTH(wait_date) AS period_number, hospital_code, daily_median_wait
FROM ward_wait_daily WHERE hospital_code <> 'WH'
UNION ALL
SELECT 'weekday', 0, WEEKDAY(wait_date), 'ALL', daily_median_wait
FROM ward_wait_daily WHERE hospital_code <> 'WH'
UNION ALL
SELECT 'year', YEAR(wait_date), 0, hospital_code, daily_median_wait
FROM ward_wait_daily
WHERE hospital_code <> 'WH'
  AND (MONTH(wait_date) < 12 OR DAYOFMONTH(wait_date) <= 12);

-- Average the middle two ranked observations for an even-sized group.
CREATE OR REPLACE VIEW wait_period_medians AS
WITH ranked AS (
    SELECT grain, report_year, period_number, hospital_code, daily_median_wait,
           ROW_NUMBER() OVER (
               PARTITION BY grain, report_year, period_number, hospital_code
               ORDER BY daily_median_wait
           ) AS row_num,
           COUNT(*) OVER (
               PARTITION BY grain, report_year, period_number, hospital_code
           ) AS observations
    FROM wait_analysis_groups
)
SELECT grain, report_year, period_number, hospital_code,
       MAX(observations) AS observations, AVG(daily_median_wait) AS median_wait
FROM ranked
WHERE row_num IN (FLOOR((observations + 1) / 2), FLOOR((observations + 2) / 2))
GROUP BY grain, report_year, period_number, hospital_code;

-- Q1 and Q2. Lowest and highest hospital-month per year. Keep ties.
WITH month_scores AS (
    SELECT report_year, period_number AS month_number, hospital_code, median_wait,
           DENSE_RANK() OVER (PARTITION BY report_year ORDER BY median_wait) AS low_rank,
           DENSE_RANK() OVER (PARTITION BY report_year ORDER BY median_wait DESC) AS high_rank
    FROM wait_period_medians
    WHERE grain = 'month'
      AND observations = DAYOFMONTH(LAST_DAY(
          DATE_ADD(MAKEDATE(report_year, 1), INTERVAL (period_number - 1) MONTH)
      ))
)
SELECT report_year, month_number, hospital_code, ROUND(median_wait, 2) AS median_wait,
       low_rank = 1 AS shortest, high_rank = 1 AS highest
FROM month_scores
WHERE low_rank = 1 OR high_rank = 1
ORDER BY report_year, shortest DESC, month_number, hospital_code;

-- Q3. Rank weekdays across hospital-days. The first row is the shortest.
SELECT ELT(period_number + 1, 'Monday', 'Tuesday', 'Wednesday', 'Thursday',
           'Friday', 'Saturday', 'Sunday') AS weekday_name,
       ROUND(median_wait, 2) AS median_wait, observations
FROM wait_period_medians
WHERE grain = 'weekday'
ORDER BY median_wait, period_number;

-- Q4 and Q5. Classify a current trend when the last two annual changes
-- have the same direction. All annual windows run Jan 1 to Dec 12.
WITH yearly AS (
    SELECT hospital_code, report_year, median_wait,
           LAG(median_wait, 1) OVER by_hospital AS prior_year,
           LAG(median_wait, 2) OVER by_hospital AS two_years_ago
    FROM wait_period_medians
    WHERE grain = 'year'
    WINDOW by_hospital AS (PARTITION BY hospital_code ORDER BY report_year)
)
SELECT hospital_code, ROUND(two_years_ago, 2) AS median_2024,
       ROUND(prior_year, 2) AS median_2025,
       ROUND(median_wait, 2) AS median_2026,
       CASE
           WHEN two_years_ago > prior_year AND prior_year > median_wait THEN 'Declining'
           WHEN two_years_ago < prior_year AND prior_year < median_wait THEN 'Rising'
           ELSE 'Mixed or flat'
       END AS trend
FROM yearly
WHERE report_year = 2026
ORDER BY trend, hospital_code;

USE ward_wait_elt;

CREATE TABLE IF NOT EXISTS hospital_planning_area (
    hospital_code VARCHAR(12) PRIMARY KEY,
    planning_area VARCHAR(40) NOT NULL
);
-- Campus planning areas from published OneMap-derived mapping.
-- Verify postal-code points in OneMap before treating the mapping as independently confirmed.
INSERT IGNORE INTO hospital_planning_area VALUES
('AH','QUEENSTOWN'),('CGH','TAMPINES'),('KTPH','YISHUN'),
('NTFGH','JURONG EAST'),('NUH(A)','QUEENSTOWN'),('SGH','BUKIT MERAH'),
('SKH','SENGKANG'),('TTSH','NOVENA'),('WH','WOODLANDS');

CREATE TABLE IF NOT EXISTS planning_area_population (
    planning_area VARCHAR(40) NOT NULL,
    report_year SMALLINT NOT NULL,
    master_plan_year SMALLINT NOT NULL,
    residents INT NOT NULL,
    PRIMARY KEY (planning_area, report_year)
);
-- SingStat end-June single-year-of-age and sex CSVs.
-- Sum rounded resident cells across subzones, ages and sexes.
-- Aggregate detailed SingStat source rows in MySQL.
INSERT INTO planning_area_population (planning_area, report_year, master_plan_year, residents)
SELECT UPPER(TRIM(p.planning_area)), CAST(p.period_label AS UNSIGNED),
       CASE WHEN p.source_year = 2026 THEN 2025 ELSE 2019 END,
       SUM(CAST(p.resident_count AS UNSIGNED))
FROM stg_singstat_residents p
JOIN (SELECT DISTINCT planning_area FROM hospital_planning_area) h
    ON h.planning_area = UPPER(TRIM(p.planning_area))
GROUP BY UPPER(TRIM(p.planning_area)), CAST(p.period_label AS UNSIGNED), p.source_year
ON DUPLICATE KEY UPDATE residents = VALUES(residents);



CREATE OR REPLACE VIEW hospital_local_population_year AS
WITH ranked AS (
    SELECT hospital_code, YEAR(wait_date) AS report_year, daily_median_wait,
           COUNT(*) OVER cohort AS wait_days,
           ROW_NUMBER() OVER (cohort ORDER BY daily_median_wait) AS wait_rank
    FROM ward_wait_daily
    WHERE (MONTH(wait_date) < 12 OR DAY(wait_date) <= 12)
      AND NOT (hospital_code = 'WH' AND daily_median_wait = 0)
    WINDOW cohort AS (PARTITION BY hospital_code, YEAR(wait_date))
), medians AS (
    SELECT hospital_code, report_year, MAX(wait_days) AS wait_days,
           AVG(daily_median_wait) AS median_wait
    FROM ranked
    WHERE wait_rank IN (FLOOR((wait_days + 1)/2), FLOOR((wait_days + 2)/2))
    GROUP BY hospital_code, report_year
)
SELECT h.hospital_code, h.planning_area, p.report_year, p.master_plan_year,
       p.residents, COALESCE(m.wait_days,0) AS wait_days, m.median_wait
FROM hospital_planning_area h
JOIN planning_area_population p USING (planning_area)
LEFT JOIN medians m ON m.hospital_code=h.hospital_code AND m.report_year=p.report_year;

SELECT * FROM hospital_local_population_year ORDER BY hospital_code, report_year;

SELECT a.hospital_code, a.planning_area, a.residents AS residents_2023,
       b.residents AS residents_2025, c.residents AS residents_2026,
       ROUND(100.0*(b.residents-a.residents)/a.residents,2) AS growth_2023_2025_pct,
       ROUND(100.0*(c.residents-a.residents)/a.residents,2) AS published_growth_2023_2026_pct,
       a.master_plan_year <> c.master_plan_year AS boundary_vintage_changed,
       ROUND(a.median_wait,2) AS wait_2023, ROUND(c.median_wait,2) AS wait_2026,
       ROUND(c.median_wait-a.median_wait,2) AS wait_change_2023_2026
FROM hospital_local_population_year a
JOIN hospital_local_population_year b ON b.hospital_code=a.hospital_code AND b.report_year=2025
JOIN hospital_local_population_year c ON c.hospital_code=a.hospital_code AND c.report_year=2026
WHERE a.report_year=2023
ORDER BY a.hospital_code;

USE ward_wait_elt;

-- Run hospital_local_population.sql first.
-- Source: SingStat Geographic Distribution, June 2023–2026,
-- Singapore Residents by Planning Area / Subzone, Single Year of Age and Sex.
-- Counts sum rounded age 65+ cells over both sexes and all subzones.
CREATE TABLE IF NOT EXISTS planning_area_population_65_plus (
    planning_area VARCHAR(40) NOT NULL,
    report_year SMALLINT NOT NULL,
    residents_65_plus INT NOT NULL,
    PRIMARY KEY (planning_area, report_year),
    FOREIGN KEY (planning_area, report_year)
        REFERENCES planning_area_population (planning_area, report_year)
);

INSERT INTO planning_area_population_65_plus (planning_area, report_year, residents_65_plus)
SELECT UPPER(TRIM(p.planning_area)), CAST(p.period_label AS UNSIGNED),
       SUM(CAST(p.resident_count AS UNSIGNED))
FROM stg_singstat_residents p
JOIN planning_area_population a
    ON a.planning_area = UPPER(TRIM(p.planning_area)) AND a.report_year = p.source_year
WHERE CAST(REGEXP_SUBSTR(p.age_label, '^[0-9]+') AS UNSIGNED) >= 65
GROUP BY UPPER(TRIM(p.planning_area)), CAST(p.period_label AS UNSIGNED)
ON DUPLICATE KEY UPDATE residents_65_plus = VALUES(residents_65_plus);


SELECT w23.hospital_code, w23.planning_area,
       p23.residents_65_plus AS aged_2023, p24.residents_65_plus AS aged_2024,
       p25.residents_65_plus AS aged_2025, p26.residents_65_plus AS aged_2026,
       p26.residents_65_plus - p23.residents_65_plus AS aged_change_2023_2026,
       ROUND(100.0 * (p26.residents_65_plus - p23.residents_65_plus) /
             NULLIF(p23.residents_65_plus,0), 2) AS published_growth_pct,
       ROUND(100.0 * (p25.residents_65_plus - p23.residents_65_plus) /
             NULLIF(p23.residents_65_plus,0), 2) AS same_vintage_growth_2023_2025_pct,
       w23.master_plan_year <> w26.master_plan_year AS boundary_vintage_changed,
       ROUND(w23.median_wait,2) AS wait_2023, ROUND(w26.median_wait,2) AS wait_2026
FROM hospital_local_population_year w23
JOIN hospital_local_population_year w26
    ON w26.hospital_code = w23.hospital_code AND w26.report_year = 2026
JOIN planning_area_population_65_plus p23
    ON p23.planning_area = w23.planning_area AND p23.report_year = 2023
JOIN planning_area_population_65_plus p24
    ON p24.planning_area = w23.planning_area AND p24.report_year = 2024
JOIN planning_area_population_65_plus p25
    ON p25.planning_area = w23.planning_area AND p25.report_year = 2025
JOIN planning_area_population_65_plus p26
    ON p26.planning_area = w26.planning_area AND p26.report_year = 2026
WHERE w23.report_year = 2023 AND w26.median_wait > w23.median_wait
ORDER BY published_growth_pct DESC;
