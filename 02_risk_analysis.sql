-- =====================================================================
-- 02_risk_analysis.sql  |  SQLite
-- Loan portfolio risk analysis on the loans table (10,000 synthetic loans, USD)
--
-- Risk vocabulary used in this file
--   EAD  Exposure at Default     here = loan_amnt (assumes the full amount is still outstanding)
--   PD   Probability of Default  here = observed default rate of the group = AVG(loan_status)
--   LGD  Loss Given Default      assumption = 45 percent of the exposure is lost on default
--   EL   Expected Loss           = PD x LGD x EAD
--
-- Limits used (illustrative, change them in the params CTEs)
--   default-rate limit per grade     = 15 percent
--   concentration limit per purpose  = 20 percent of total exposure
-- =====================================================================


-- ---------------------------------------------------------------------
-- 0. DATA SANITY CHECKS
-- Question : is the table complete and sensible before I analyse it?
-- Skills   : COUNT, COUNT(DISTINCT), MIN/MAX, CASE WHEN inside SUM
-- ---------------------------------------------------------------------
SELECT
    COUNT(*)                                                              AS total_rows,
    COUNT(DISTINCT loan_id)                                               AS distinct_loan_ids,
    SUM(CASE WHEN loan_amnt IS NULL OR loan_amnt <= 0 THEN 1 ELSE 0 END)  AS bad_loan_amounts,
    SUM(CASE WHEN loan_status NOT IN (0, 1) THEN 1 ELSE 0 END)            AS bad_status_flags,
    MIN(loan_amnt)                                                        AS min_loan,
    MAX(loan_amnt)                                                        AS max_loan,
    MIN(loan_int_rate)                                                    AS min_rate_pct,
    MAX(loan_int_rate)                                                    AS max_rate_pct
FROM loans;


-- ---------------------------------------------------------------------
-- 1. PORTFOLIO SNAPSHOT
-- Question : how big is the book and how much of it has defaulted?
-- Skills   : aggregate functions, AVG on a 0/1 flag gives a rate
-- ---------------------------------------------------------------------
SELECT
    COUNT(*)                                                    AS total_loans,
    SUM(loan_amnt)                                              AS total_exposure,
    ROUND(AVG(loan_amnt), 0)                                    AS avg_loan_size,
    SUM(loan_status)                                            AS defaulted_loans,
    ROUND(100.0 * AVG(loan_status), 2)                          AS default_rate_pct,
    SUM(CASE WHEN loan_status = 1 THEN loan_amnt ELSE 0 END)    AS defaulted_exposure,
    ROUND(AVG(loan_int_rate), 2)                                AS avg_interest_rate_pct
FROM loans;


-- ---------------------------------------------------------------------
-- 2. EXPOSURE AND DEFAULT RATE BY CREDIT GRADE
-- Question : where is the money lent and how risky is each grade?
-- Skills   : GROUP BY, scalar subquery for share of total, ROUND
-- ---------------------------------------------------------------------
SELECT
    loan_grade,
    COUNT(*)                                                              AS loans,
    SUM(loan_amnt)                                                        AS total_exposure,
    ROUND(100.0 * SUM(loan_amnt) / (SELECT SUM(loan_amnt) FROM loans), 2) AS pct_of_portfolio,
    SUM(loan_status)                                                      AS defaults,
    ROUND(100.0 * AVG(loan_status), 2)                                    AS default_rate_pct,
    ROUND(AVG(loan_int_rate), 2)                                          AS avg_interest_rate_pct
FROM loans
GROUP BY loan_grade
ORDER BY loan_grade;


-- ---------------------------------------------------------------------
-- 3. GRADES BREACHING THE DEFAULT-RATE LIMIT
-- Question : which grades are above our 15 percent default-rate limit?
-- Skills   : CTE for the limit, GROUP BY + HAVING (filters groups, not rows)
-- ---------------------------------------------------------------------
WITH params AS (
    SELECT 15.0 AS default_rate_limit_pct
)
SELECT
    l.loan_grade,
    COUNT(*)                              AS loans,
    SUM(l.loan_amnt)                      AS exposure,
    ROUND(100.0 * AVG(l.loan_status), 2)  AS default_rate_pct,
    p.default_rate_limit_pct              AS limit_pct
FROM loans AS l
CROSS JOIN params AS p
GROUP BY l.loan_grade, p.default_rate_limit_pct
HAVING 100.0 * AVG(l.loan_status) > p.default_rate_limit_pct
ORDER BY default_rate_pct DESC;


-- ---------------------------------------------------------------------
-- 4. EXPECTED LOSS BY GRADE  (EL = PD x LGD x EAD)
-- Question : how much loss do we expect, and which grades drive it?
-- Skills   : two chained CTEs, CROSS JOIN, window function SUM() OVER ()
--            (SUM() OVER () puts the grand total next to every row)
-- ---------------------------------------------------------------------
WITH params AS (
    SELECT 0.45 AS lgd                       -- assumption: loss given default
),
grade_stats AS (
    SELECT
        loan_grade,
        SUM(loan_amnt)   AS ead,             -- exposure
        AVG(loan_status) AS pd               -- observed default rate, between 0 and 1
    FROM loans
    GROUP BY loan_grade
)
SELECT
    g.loan_grade,
    g.ead                                                  AS exposure,
    ROUND(100.0 * g.pd, 2)                                 AS pd_pct,
    ROUND(100.0 * p.lgd, 0)                                AS lgd_pct,
    ROUND(g.pd * p.lgd * g.ead, 0)                         AS expected_loss,
    ROUND(100.0 * g.pd * p.lgd, 2)                         AS el_rate_pct,
    ROUND(100.0 * (g.pd * p.lgd * g.ead)
          / SUM(g.pd * p.lgd * g.ead) OVER (), 2)          AS pct_of_total_el
FROM grade_stats AS g
CROSS JOIN params AS p
ORDER BY g.loan_grade;


-- ---------------------------------------------------------------------
-- 5. CONCENTRATION BY LOAN PURPOSE
-- Question : are we too dependent on one type of lending?
-- Skills   : GROUP BY, scalar subquery, CASE WHEN to flag a limit breach
-- ---------------------------------------------------------------------
WITH params AS (
    SELECT 20.0 AS concentration_limit_pct
)
SELECT
    l.loan_intent,
    COUNT(*)                                                                    AS loans,
    SUM(l.loan_amnt)                                                            AS exposure,
    ROUND(100.0 * SUM(l.loan_amnt) / (SELECT SUM(loan_amnt) FROM loans), 2)     AS pct_of_portfolio,
    ROUND(100.0 * AVG(l.loan_status), 2)                                        AS default_rate_pct,
    CASE
        WHEN 100.0 * SUM(l.loan_amnt) / (SELECT SUM(loan_amnt) FROM loans)
             > p.concentration_limit_pct THEN 'BREACH'
        ELSE 'OK'
    END                                                                         AS limit_status
FROM loans AS l
CROSS JOIN params AS p
GROUP BY l.loan_intent, p.concentration_limit_pct
ORDER BY exposure DESC;


-- ---------------------------------------------------------------------
-- 6a. RISK DRIVER: LOAN SIZE RELATIVE TO INCOME
-- Question : do borrowers with a heavier loan burden default more?
-- Skills   : CASE WHEN to build bands, GROUP BY on an alias
-- ---------------------------------------------------------------------
SELECT
    CASE
        WHEN loan_percent_income < 0.10 THEN '1) under 10%'
        WHEN loan_percent_income < 0.20 THEN '2) 10% to 20%'
        WHEN loan_percent_income < 0.30 THEN '3) 20% to 30%'
        ELSE                                 '4) 30% and above'
    END                                   AS loan_to_income_band,
    COUNT(*)                              AS loans,
    ROUND(100.0 * AVG(loan_status), 2)    AS default_rate_pct
FROM loans
GROUP BY loan_to_income_band
ORDER BY loan_to_income_band;


-- ---------------------------------------------------------------------
-- 6b. RISK DRIVER: PRIOR DEFAULT ON CREDIT FILE
-- Question : does a past default predict a new one?
-- Skills   : GROUP BY on a text flag, ORDER BY an aggregate alias
-- ---------------------------------------------------------------------
SELECT
    cb_person_default_on_file              AS prior_default_on_file,
    COUNT(*)                               AS loans,
    ROUND(100.0 * AVG(loan_status), 2)     AS default_rate_pct
FROM loans
GROUP BY cb_person_default_on_file
ORDER BY default_rate_pct DESC;


-- ---------------------------------------------------------------------
-- 7. WATCHLIST: LARGEST PERFORMING LOANS IN GRADES THAT BREACH THE LIMIT
-- Question : which big loans that have NOT defaulted yet sit in risky grades?
-- Skills   : CTE reuse of the query 3 logic, IN (subquery), ORDER BY with
--            tie-breakers (many loans share the 35,000 cap), LIMIT
-- ---------------------------------------------------------------------
WITH params AS (
    SELECT 15.0 AS default_rate_limit_pct
),
breaching_grades AS (
    SELECT l.loan_grade
    FROM loans AS l
    CROSS JOIN params AS p
    GROUP BY l.loan_grade, p.default_rate_limit_pct
    HAVING 100.0 * AVG(l.loan_status) > p.default_rate_limit_pct
)
SELECT
    loan_id,
    loan_grade,
    loan_intent,
    loan_amnt,
    loan_percent_income,
    loan_int_rate
FROM loans
WHERE loan_status = 0                                            -- still performing
  AND loan_grade IN (SELECT loan_grade FROM breaching_grades)    -- grade is above the limit
ORDER BY loan_amnt DESC,
         loan_percent_income DESC,                               -- heavier burden first
         loan_id ASC                                             -- final tie-breaker, repeatable result
LIMIT 10;


-- ---------------------------------------------------------------------
-- 8. REPORTING VIEW: ONE-TABLE RISK SUMMARY BY GRADE
-- Question : can the whole grade-level risk picture sit in one reusable table?
-- Skills   : CREATE VIEW, CTE inside a view, aggregates + limit flag
-- ---------------------------------------------------------------------
DROP VIEW IF EXISTS v_grade_risk_summary;

CREATE VIEW v_grade_risk_summary AS
WITH params AS (
    SELECT 0.45 AS lgd, 15.0 AS default_rate_limit_pct
)
SELECT
    l.loan_grade,
    COUNT(*)                                                   AS loans,
    SUM(l.loan_amnt)                                           AS exposure,
    ROUND(100.0 * AVG(l.loan_status), 2)                       AS pd_pct,
    ROUND(AVG(l.loan_status) * p.lgd * SUM(l.loan_amnt), 0)    AS expected_loss,
    ROUND(100.0 * AVG(l.loan_status) * p.lgd, 2)               AS el_rate_pct,
    CASE
        WHEN 100.0 * AVG(l.loan_status) > p.default_rate_limit_pct THEN 'BREACH'
        ELSE 'OK'
    END                                                        AS pd_limit_status
FROM loans AS l
CROSS JOIN params AS p
GROUP BY l.loan_grade, p.lgd, p.default_rate_limit_pct;

SELECT * FROM v_grade_risk_summary ORDER BY loan_grade;
