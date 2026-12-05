-- =====================================================================
-- 01_schema.sql  |  SQLite
-- Creates the loans table. Run this once, then load data/loans.csv.
-- =====================================================================

DROP TABLE IF EXISTS loans;

CREATE TABLE loans (
    loan_id                     INTEGER PRIMARY KEY,
    person_age                  INTEGER NOT NULL,
    person_income               INTEGER NOT NULL,                  -- annual income, USD
    person_home_ownership       TEXT    NOT NULL
        CHECK (person_home_ownership IN ('RENT', 'MORTGAGE', 'OWN', 'OTHER')),
    person_emp_length           INTEGER NOT NULL,                  -- years in current job
    loan_intent                 TEXT    NOT NULL,                  -- purpose of the loan
    loan_grade                  TEXT    NOT NULL
        CHECK (loan_grade IN ('A', 'B', 'C', 'D', 'E', 'F', 'G')), -- A = best, G = worst
    loan_amnt                   INTEGER NOT NULL
        CHECK (loan_amnt > 0),                                     -- loan size, USD (used as exposure)
    loan_int_rate               REAL    NOT NULL,                  -- interest rate, percent
    loan_status                 INTEGER NOT NULL
        CHECK (loan_status IN (0, 1)),                             -- 1 = defaulted, 0 = performing
    loan_percent_income         REAL    NOT NULL,                  -- loan_amnt / person_income
    cb_person_default_on_file   TEXT    NOT NULL
        CHECK (cb_person_default_on_file IN ('Y', 'N')),           -- prior default on credit file
    cb_person_cred_hist_length  INTEGER NOT NULL                   -- years of credit history
);

-- ---------------------------------------------------------------------
-- Loading the data
--
-- Option A - DB Browser for SQLite (easiest)
--   File > Import > Table from CSV file... > choose data/loans.csv
--   tick "Column names in first line" > OK
--   (or skip loading entirely and just open the ready-made loan_portfolio.db)
--
-- Option B - sqlite3 command line
--   .mode csv
--   .import --skip 1 data/loans.csv loans
-- ---------------------------------------------------------------------
