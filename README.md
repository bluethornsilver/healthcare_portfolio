# Emergency department to ward waiting times in Singapore

A healthcare analytics case study in MySQL and Power BI. I examined when ED-to-ward waits were shortest and longest, which hospitals showed sustained changes, and how those changes compared with resident population growth.

**Start here:** [View the Power BI report (PDF)](median_wait_time.pdf) · [Run the synthetic MySQL demo](run_portfolio_demo.sql) · [Read the ELT appendix](#elt-appendix)

## Power BI report

[View the full dashboard (PDF, 2 pages)](median_wait_time.pdf)

| Page | What it shows |
|---|---|
| 1. Waiting times | Average of complete-month hospital wait medians by year, plus pooled weekday medians across eight hospitals |
| 2. Population context | Residents aged 65+ in the hospital’s planning area alongside its January 1–December 12 median of daily hospital medians |

The PDF is a two-page static export with Sengkang General Hospital (SKH) selected on both pages. The weekday chart pools data across the eight included hospitals. The repository includes the PDF export.

**How to read page 2.** The two charts show how each measure changed over time. They do not show that population growth caused longer waits. SingStat also changed its planning boundaries in 2026, so the 2026 population count is not directly comparable with earlier years.

## Run the SQL walkthrough

1. Open a local connection in MySQL Workbench. Use MySQL Server 8.0 or newer.
2. Open [run_portfolio_demo.sql](run_portfolio_demo.sql) and execute the **entire file**. It creates the separate `ward_wait_demo` database, loads 372 fictional hospital-day records, and displays the results.
3. Check that the first result contains 372 records across three fictional hospitals. Read the remaining results in order: monthly extremes, weekday rankings, and annual trends.

The public demo uses January data for each year and illustrates the query logic. The case-study findings below come from the full workbook and will differ from the demo outputs.

## Findings from the original analysis

| Question | Finding |
|---|---|
| Shortest monthly median in 2026 | SGH, April (1.12) |
| Highest monthly median in 2026 | SKH, September (10.34) |
| Shortest weekday | Saturday (2.61) |
| Sustained declines from 2024 to 2026 | CGH and KTPH |
| Sustained rises from 2024 to 2026 | NUH(A) and SKH |

The source workbook contains 1,442 dates and 12,439 hospital-day records from 1 January 2023 to 12 December 2026. The workbook does not specify the wait unit. Monthly and annual results summarize daily hospital medians. The annual comparisons use 1 January–12 December, and the monthly ranking uses complete months. WH has shorter coverage and is excluded from the main rankings.

**Population context.** Sengkang's published count of residents aged 65 and above increased from 30,410 to 37,350 between June 2023 and June 2026. SKH's median wait rose from 5.63 to 6.59 over the matched annual wait windows. SingStat changed the planning boundary vintage in its 2026 files. The comparable 2023–2025 population increase was 16.44%. Campus planning areas describe hospital locations. Patient residence and age-specific ED visits would be needed to test the link at hospital level.

## ELT appendix

The [staging builder](build_elt_staging.py) and [transformation SQL](elt_transform_and_analyze.sql) show how the full analysis was built. This workflow requires the original hospital workbook, which is not included in this repository, and four SingStat ZIPs.

1. In a local input folder, place `WT for Admission to Ward_week49Y2026.xlsx` and the June 2023–2026 **Single Year of Age and Sex** ZIPs from SingStat. Name the ZIPs `singstat_2023.zip` through `singstat_2026.zip`.
2. From the repository root, run `python -m pip install openpyxl`, then `python build_elt_staging.py "C:/path/to/input-folder"`.
3. Open the generated `elt_staging_load.sql` in MySQL Workbench and run the entire file. Expect 1,442 hospital source rows and 241,696 detailed population rows.
4. Run `elt_transform_and_analyze.sql` in Workbench. It reshapes the hospital records, aggregates the population counts in MySQL, and returns 12,439 hospital-day records before running the analysis.

The ELT scripts use `ward_wait_elt`. Reviewers can run the synthetic SQL demo independently with no source downloads.

## Sources

- Hospital waiting-time workbook supplied for the project. The public demo uses synthetic wait records.
- [SingStat planning area population data](https://www.singstat.gov.sg/find-data/explore-data-themes/population/geographic-distribution/latest-news-data)
- [OneMap planning area API](https://www.onemap.gov.sg/apidocs/planningarea) and [published OneMap-derived hospital mappings](https://eguide.com.sg/family/polyclinics-and-hospitals-by-neighbourhood/)
- [MOH admissions and outpatient attendances](https://www.moh.gov.sg/others/resources-and-statistics/admissions-and-outpatient-attendances/), national context
