-- Hospital ward-wait analysis (MySQL 8+).
-- Prerequisite: load data/ward_waits_anonymised.csv into healthcare_portfolio.ward_waits.
USE healthcare_portfolio;

-- Q1. Hospital ranking: days, average wait, worst day,
--     % of days with wait > 8 hours.
SELECT
    hospital,
    COUNT(*) AS days,
    ROUND(AVG(daily_median_wait_hours), 2) AS avg_wait_hours,
    ROUND(MAX(daily_median_wait_hours), 2) AS worst_day_hours,
    ROUND(100.0 * AVG(daily_median_wait_hours > 8), 1) AS pct_days_over_8_hours
FROM ward_waits
GROUP BY hospital
ORDER BY avg_wait_hours DESC;

-- Q2. Monthly average wait with month-on-month change (CTE + LAG).
WITH monthly AS (
    SELECT DATE_FORMAT(wait_date, '%Y-%m') AS month,
           AVG(daily_median_wait_hours) AS avg_wait_hours
    FROM ward_waits
    GROUP BY month
)
SELECT
    month,
    ROUND(avg_wait_hours, 2) AS avg_wait_hours,
    ROUND(avg_wait_hours - LAG(avg_wait_hours) OVER (ORDER BY month), 2)
        AS change_vs_prev_month
FROM monthly
ORDER BY month;

-- Q3. The 10 longest-wait days.
SELECT wait_date, hospital, daily_median_wait_hours
FROM ward_waits
ORDER BY daily_median_wait_hours DESC
LIMIT 10;

-- Q4. Average wait by weekday.
SELECT
    DAYNAME(wait_date) AS weekday,
    ROUND(AVG(daily_median_wait_hours), 2) AS avg_wait_hours,
    COUNT(*) AS days
FROM ward_waits
GROUP BY weekday, WEEKDAY(wait_date)
ORDER BY WEEKDAY(wait_date);
