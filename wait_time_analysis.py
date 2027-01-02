"""Healthcare project: hospital ward waits (anonymised data).
"""
import pandas as pd
import matplotlib.pyplot as plt

# ---------- Step 1: Load ----------
#  read data/ward_waits_anonymised.csv into df, parsing wait_date.
from pathlib import Path

df = pd.read_csv(
    Path(__file__).parent / "data" / "ward_waits_anonymised.csv",
    parse_dates=["wait_date"],
)

# ---------- Step 2: Inspect ----------
#  print shape, head, dtypes, missing values, duplicates,
#       date range, and rows per hospital.
#       Notice: one hospital starts later than the others. Why does
#       that matter when comparing totals?

print("Shape: ",df.shape)
print(df.head())
print(df.dtypes)
print(df.isnull().sum())
print(df.duplicated().sum())
print(f"Date range: {df['wait_date'].min()} to {df['wait_date'].max()}")
print(df.groupby('hospital').size())

# ---------- Step 3: Clean ----------
#  convert daily_median_wait_hours to numeric (errors="coerce"),
#       drop duplicates and rows missing key fields,
#       keep only waits >= 0.
df['daily_median_wait_hours'] = pd.to_numeric(df['daily_median_wait_hours'], errors='coerce')
df = df.drop_duplicates().dropna(subset=['wait_date', 'hospital', 'daily_median_wait_hours'])
df = df[df['daily_median_wait_hours'] >= 0]

# ---------- Step 4: Transform ----------
#  add year, month (first day of month), weekday name,
#       and long_wait = daily_median_wait_hours > 8.
df["year"] = df["wait_date"].dt.year
df["month"] = df["wait_date"].dt.to_period("M").dt.to_timestamp()
df["weekday"] = df["wait_date"].dt.day_name()
df["long_wait"] = df["daily_median_wait_hours"] > 8

# ---------- Step 5: Analyse ----------
# Q1 : median wait by year. Is the trend improving?
# Q2 : by hospital: days, median, mean, max wait. Sort by median.
# Q3 : % of days each hospital had a long wait (> 8 hours).
# Q4 : median wait by weekday, Monday to Sunday order.
# Q5: line chart of monthly median wait.
#        Generate monthly_ward_wait_trend.png.
print("\nQ1 Yearly median wait:\n", df.groupby("year")["daily_median_wait_hours"].median().round(2))

q2 = (df.groupby("hospital")["daily_median_wait_hours"]
        .agg(days="count", median_wait="median", mean_wait="mean", max_wait="max")
        .sort_values("median_wait", ascending=False))
print("\nQ2 Hospital comparison:\n", q2.round(2))

q3 = (df.groupby("hospital")["long_wait"].mean().mul(100)
        .sort_values(ascending=False))
print("\nQ3 % of days with wait > 8 hours:\n", q3.round(1))

order = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
q4 = df.groupby("weekday")["daily_median_wait_hours"].median().reindex(order)
print("\nQ4 Median wait by weekday:\n", q4.round(2))

monthly = df.groupby("month")["daily_median_wait_hours"].median()
monthly.plot(figsize=(10, 5))
plt.title("Monthly median ward wait (anonymised data)")
plt.ylabel("Daily median wait (hours)")
plt.tight_layout()
plt.savefig("monthly_ward_wait_trend.png", dpi=150)
plt.show()