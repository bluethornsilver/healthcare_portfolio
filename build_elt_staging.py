import csv, datetime, io, pathlib, sys, zipfile
import openpyxl

folder = pathlib.Path(sys.argv[1]).resolve()
book = folder / 'WT for Admission to Ward_week49Y2026.xlsx'
target = folder / 'elt_staging_load.sql'
def literal(value):
    if value is None:
        return 'NULL'
    if isinstance(value, datetime.datetime):
        return "'" + value.date().isoformat() + "'"
    if isinstance(value, (int, float)):
        return str(value)
    return "'" + str(value).replace("'", "''") + "'"

def load(table, rows):
    count = 0
    batch = []
    for row in rows:
        batch.append('(' + ','.join(map(literal, row)) + ')')
        count += 1
        if len(batch) == 500:
            write_batch(table, batch)
            batch.clear()
    if batch:
        write_batch(table, batch)
    print(table, count)

def write_batch(table, batch):
    output.write(f'INSERT INTO {table} VALUES\n' + ',\n'.join(batch) + ';\n')

def population_rows():
    for year in range(2023, 2027):
        with zipfile.ZipFile(folder / f'singstat_{year}.zip') as archive:
            member = next(n for n in archive.namelist() if pathlib.PurePosixPath(n).name == f'respopagesex{year}.csv')
            with io.TextIOWrapper(archive.open(member), encoding='utf-8-sig') as stream:
                for line, row in enumerate(csv.DictReader(stream), 2):
                    yield year, line, row['PA'], row['SZ'], row['Age'], row['Sex'], row['Pop'], row['Time']

workbook = openpyxl.load_workbook(book, read_only=True, data_only=True)
with target.open('w', encoding='utf-8', newline='\n') as output:
    output.write("""CREATE DATABASE IF NOT EXISTS ward_wait_elt CHARACTER SET utf8mb4;
USE ward_wait_elt;
CREATE TABLE IF NOT EXISTS stg_hospital_wait (
 source_sheet VARCHAR(32), source_row INT, wait_date DATE,
 ah DOUBLE, cgh DOUBLE, ktph DOUBLE, ntfgh DOUBLE, nuh_a DOUBLE,
 sgh DOUBLE, skh DOUBLE, ttsh DOUBLE, wh DOUBLE,
 PRIMARY KEY(source_sheet, source_row)
) ENGINE=InnoDB;
CREATE TABLE IF NOT EXISTS stg_singstat_residents (
 source_year SMALLINT, source_row INT, planning_area VARCHAR(80), subzone VARCHAR(100),
 age_label VARCHAR(32), sex VARCHAR(20), resident_count VARCHAR(24), period_label VARCHAR(24),
 PRIMARY KEY(source_year, source_row)
) ENGINE=InnoDB;
START TRANSACTION;
DELETE FROM stg_hospital_wait;
DELETE FROM stg_singstat_residents;
""")
    load('stg_hospital_wait', ((sheet.title, index, *row) for sheet in workbook
         for index, row in enumerate(sheet.iter_rows(max_col=10, values_only=True), 1)
         if isinstance(row[0], datetime.datetime)))
    load('stg_singstat_residents', population_rows())
    output.write('COMMIT;\nSELECT source_sheet, COUNT(*) FROM stg_hospital_wait GROUP BY source_sheet;\nSELECT source_year, COUNT(*) FROM stg_singstat_residents GROUP BY source_year;\n')
