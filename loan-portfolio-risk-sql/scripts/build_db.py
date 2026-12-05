"""
build_db.py
-----------
Optional helper - lets you run the whole project with only Python installed
(no DB Browser and no sqlite3 command-line tool needed).

    python scripts/build_db.py

What it does
  1. creates loan_portfolio.db from sql/01_schema.sql
  2. loads data/loans.csv into the loans table
  3. runs every statement in sql/02_risk_analysis.sql and prints the results
"""
import csv
import os
import re
import sqlite3

ROOT = os.path.join(os.path.dirname(__file__), "..")
DB_PATH = os.path.join(ROOT, "loan_portfolio.db")


def read(relative_path):
    with open(os.path.join(ROOT, relative_path), encoding="utf-8") as f:
        return f.read()


def split_statements(script):
    """Split a .sql file into complete statements (comments stay with the statement below them)."""
    statements, buffer = [], ""
    for line in script.splitlines(keepends=True):
        buffer += line
        if sqlite3.complete_statement(buffer):
            statements.append(buffer.strip())
            buffer = ""
    return statements


def print_table(cursor):
    columns = [d[0] for d in cursor.description]
    rows = cursor.fetchall()
    widths = [len(c) for c in columns]
    for row in rows:
        for i, value in enumerate(row):
            widths[i] = max(widths[i], len(str(value)))
    print(" | ".join(c.ljust(w) for c, w in zip(columns, widths)))
    print("-+-".join("-" * w for w in widths))
    for row in rows:
        print(" | ".join(str(v).ljust(w) for v, w in zip(row, widths)))


def main():
    if os.path.exists(DB_PATH):
        os.remove(DB_PATH)
    con = sqlite3.connect(DB_PATH)

    con.executescript(read("sql/01_schema.sql"))
    with open(os.path.join(ROOT, "data", "loans.csv"), newline="", encoding="utf-8") as f:
        reader = csv.reader(f)
        next(reader)  # skip the header row
        con.executemany("INSERT INTO loans VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?)", reader)
    con.commit()
    total = con.execute("SELECT COUNT(*) FROM loans").fetchone()[0]
    print(f"Loaded {total:,} loans into loan_portfolio.db\n")

    title = ""
    for statement in split_statements(read("sql/02_risk_analysis.sql")):
        match = re.search(r"^-- (\d+[a-z]?\. .+)$", statement, re.MULTILINE)
        if match:
            title = match.group(1)
        cursor = con.execute(statement)
        if cursor.description:  # only SELECT statements return rows
            print(f"=== {title} ===")
            print_table(cursor)
            print()

    con.close()


if __name__ == "__main__":
    main()
