# Loan Portfolio Risk Analysis in SQL

A SQL analysis of a 10,000-loan retail credit portfolio, written the way a credit risk reporting team would look at a book: where the exposure sits, which grades are breaching limits, how much loss to expect and where risk is concentrated.

**Tools:** SQLite, SQL (CTEs, window function, views), Python (data generation only)

> **Data note:** the dataset is **synthetic**. It was simulated with `scripts/generate_data.py` (fixed seed, fully reproducible) and contains no real customer data. Because the relationships are built into the simulation, the findings below describe this dataset only. The point of the project is the queries and the risk framing, which transfer to real portfolio data.

---

## Business questions answered

1. Is the data complete and sensible? (sanity checks)
2. How large is the book and how much has defaulted?
3. How are exposure and default rate distributed across credit grades A to G?
4. Which grades breach a 15% default-rate limit?
5. What is the expected loss (PD x LGD x EAD) and which grades drive it?
6. Is lending concentrated in any one loan purpose (20% limit)?
7. Which borrower characteristics (loan burden, prior default) are linked to higher default?
8. Which large performing loans sit in the riskiest grades (watchlist)?
9. Can the grade-level risk picture be packaged into one reusable reporting view?

## Repository structure

```
loan-portfolio-risk-sql/
├── README.md
├── loan_portfolio.db            ready-made SQLite database (open it directly)
├── data/
│   └── loans.csv                10,000 synthetic loans
├── sql/
│   ├── 01_schema.sql            table definition with data-quality constraints
│   └── 02_risk_analysis.sql     9 commented queries (the analysis)
└── scripts/
    ├── generate_data.py         creates data/loans.csv (seed 42)
    └── build_db.py              optional: rebuilds the database and prints every result
```

## How to run

**Easiest - DB Browser for SQLite (free):**
open `loan_portfolio.db` > *Execute SQL* tab > paste a query from `sql/02_risk_analysis.sql`, select it and press Execute. Only the selected text runs, so you can go query by query.

**Python only:** `python scripts/build_db.py` rebuilds the database from the schema and CSV, then prints the result of every query.

**sqlite3 command line:**
```
sqlite3 loan_portfolio.db
.headers on
.mode column
.read sql/02_risk_analysis.sql
```

## Data dictionary (`loans` table)

| Column | Meaning |
|---|---|
| `loan_id` | Unique loan identifier |
| `person_age`, `person_income` | Borrower age, annual income (USD) |
| `person_home_ownership` | RENT, MORTGAGE, OWN, OTHER |
| `person_emp_length` | Years in current employment |
| `loan_intent` | Loan purpose (debt consolidation, education, medical, personal, venture, home improvement) |
| `loan_grade` | Credit grade A (best) to G (worst) |
| `loan_amnt` | Loan size in USD, used as exposure |
| `loan_int_rate` | Interest rate, percent |
| `loan_status` | 1 = defaulted, 0 = performing |
| `loan_percent_income` | `loan_amnt / person_income` |
| `cb_person_default_on_file` | Y/N, prior default on credit file |
| `cb_person_cred_hist_length` | Years of credit history |

## Risk terms and assumptions

| Term | Definition used here |
|---|---|
| **EAD** (exposure at default) | `loan_amnt`, assuming the full amount is still outstanding |
| **PD** (probability of default) | Observed default rate of the group, `AVG(loan_status)` |
| **LGD** (loss given default) | Assumed flat 45% of exposure |
| **EL** (expected loss) | PD x LGD x EAD |
| Default-rate limit | 15% per grade (illustrative) |
| Concentration limit | 20% of total exposure per loan purpose (illustrative) |

All assumptions sit in `params` CTEs at the top of each query, so they can be changed in one place.

## Key findings

**Portfolio:** 10,000 loans, $113.36M total exposure, average loan $11,336, 1,341 defaults (13.41%), $16.07M of exposure in default.

**Grade-level risk report** (output of `v_grade_risk_summary` and queries 2 to 4):

| Grade | Loans | Exposure ($) | Default rate (PD) | Expected loss ($) | Share of total EL | 15% limit |
|---|---:|---:|---:|---:|---:|---|
| A | 2,962 | 33,853,800 | 4.42% | 673,761 | 9.95% | OK |
| B | 2,790 | 31,671,750 | 8.21% | 1,169,811 | 17.28% | OK |
| C | 1,929 | 22,325,350 | 13.74% | 1,380,144 | 20.39% | OK |
| D | 1,198 | 13,112,700 | 23.29% | 1,374,207 | 20.30% | BREACH |
| E | 594 | 6,662,950 | 28.79% | 863,155 | 12.75% | BREACH |
| F | 384 | 4,088,100 | 46.61% | 857,543 | 12.67% | BREACH |
| G | 143 | 1,645,300 | 60.84% | 450,444 | 6.65% | BREACH |
| **Total** | **10,000** | **113,359,950** | **13.41%** | **6,769,065** | **100%** | |

1. **Risk is concentrated in the weaker grades.** Grades D to G hold 22.5% of exposure but account for 52.4% of expected loss, and all four breach the 15% default-rate limit.
2. **Expected loss is about $6.77M, or 5.97% of exposure** under the 45% LGD assumption.
3. **Grade C needs watching.** At 13.74% it sits just under the limit and is the single largest contributor to expected loss (20.4%).
4. **Purpose concentration:** debt consolidation is 25.65% of exposure and breaches the 20% limit. Education (19.42%) is just under it.
5. **Loan burden matters:** default rate rises from 10.79% where the loan is under 10% of income to 16.73% where it is 30% or more.
6. **Prior default matters:** 19.42% default rate for borrowers with a prior default on file vs 12.19% without (about 1.6x).
7. **Watchlist:** 313 loans sit at the $35,000 cap. Query 7 isolates the performing ones in breaching grades and ranks them by size, then by loan burden, so the ten at the top (mostly grade D, loan-to-income 33% to 49%) are the first to review.

## SQL skills demonstrated

- Data profiling and sanity checks (`COUNT`, `COUNT(DISTINCT)`, `MIN/MAX`, `CASE WHEN` inside `SUM`)
- `GROUP BY` with `HAVING` to filter groups, not rows
- `CASE WHEN` for flags and banding
- CTEs, including chained CTEs and a `params` CTE with `CROSS JOIN` to keep assumptions in one place
- Scalar subqueries and `IN (subquery)`
- Window function `SUM() OVER ()` for share-of-total
- `ORDER BY` with tie-breakers and `LIMIT`
- `CREATE VIEW` for a reusable reporting layer
- Table constraints (`CHECK`, `NOT NULL`, primary key) for data quality

## Limitations and possible extensions

**Limitations**
- Synthetic, single-snapshot data: no origination dates, so no vintage or roll-rate analysis.
- EAD equals the original loan amount. No amortisation or undrawn amounts.
- PD is the in-sample observed default rate. LGD is a flat assumption, not estimated from recoveries.
- No stress scenario and no interest income, so this is a loss view, not a profitability view.

**Extensions**
- Add an origination date and compare default rates by vintage.
- Add a payments table and use `JOIN` to build days-past-due buckets (1-30, 31-60, 61-90, 90+).
- Stress test: re-run expected loss with PD x 1.5 and LGD 60%.
- Re-run the queries on a real public credit dataset loaded into the same table layout (clean nulls and outliers first).
