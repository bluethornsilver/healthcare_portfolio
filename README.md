# Hospital Ward Wait Time Analysis

I analysed anonymised emergency department (ED) to ward waiting times to see how waits changed over time, which hospitals had frequent long waits, and how waits varied by weekday. I used Python and MySQL to analyse the data and Power BI to present the results.

**[View the Power BI report (PDF)](hospital_wait.pdf)** · **[Download the interactive report (.pbix)](hospital_wait.pbix)**

![Power BI dashboard preview showing yearly and hospital median waits, weekday average waits, and year and hospital slicers](images/dashboard_preview.png)

## Contents

- [`data/ward_waits_anonymised.csv`](data/ward_waits_anonymised.csv) — anonymised hospital-day records
- [`wait_time_analysis.py`](wait_time_analysis.py) — data checks, median summaries and a monthly trend chart
- [`queries_mysql.sql`](queries_mysql.sql) — hospital rankings, long-wait rates, monthly changes and weekday averages
- [`hospital_wait.pbix`](hospital_wait.pbix) and [`hospital_wait.pdf`](hospital_wait.pdf) — interactive Power BI report and static export

**Tools used:** Python (pandas and Matplotlib), MySQL 8+, and Power BI Desktop.  
**Skills demonstrated:** Data validation, SQL aggregation and window functions, and dashboard design.

## Key Findings

- The dataset contains **12,439 hospital-day records** from **nine hospitals**, covering January 2023 through 12 December 2026.
- The yearly median across reported hospital-days fell from **5.36 hours in 2023** to **3.36 in 2025**, then rose to **3.52 in 2026**. December 2026 is partial.
- **Hospital G** had the highest median wait (**7.56 hours**) and the largest share of reported days above eight hours (**47.9%**). **Hospital B** had the lowest median (**1.45 hours**).
- **Saturday** had the lowest weekday median (**2.63 hours**) and **Tuesday** had the highest (**5.57 hours**). The Power BI weekday chart shows the mean of daily medians.

## Key Features

- Power BI slicers for **year** and **hospital**, with cards for the overall median wait and reported hospital-days.
- Hospital comparisons using median, mean, maximum and the share of reported days strictly above eight hours.
- A monthly median trend chart in Python and month-to-month changes in average waits using MySQL’s `LAG()`.

## My Role

I prepared and validated the anonymised dataset, checking that each record represented one hospital on one reporting date. I used Python to calculate median wait trends and MySQL to compare hospitals, measure month-to-month changes, and calculate the percentage of reported days above eight hours. I built a Power BI report with hospital and year filters so readers could explore those patterns.

I divided long-wait days by each hospital’s reported days because Hospital I had shorter coverage. That choice made the rates easier to compare. Each record contains a hospital’s daily median wait, so my findings describe **reported hospital-days**. To see whether the trends hold, I would compare the same hospitals over matched dates. I would then use patient-level wait records, admission volumes and bed availability to investigate what might explain the changes.
