"""
generate_data.py
----------------
Creates a SYNTHETIC retail loan portfolio used by the SQL risk analysis.

    python scripts/generate_data.py      ->  data/loans.csv

The data is simulated, not real customer data. The random seed is fixed, so
anyone running this script gets exactly the same 10,000 loans.

How default is simulated (kept deliberately simple):
  * every loan has a credit grade A (best) to G (worst) with a base default probability
  * the probability goes UP when the loan is large relative to income
  * the probability goes UP if the borrower has a prior default on file
  * the probability goes DOWN slightly for home owners / mortgage holders
  * loan_status is then drawn at random: 1 = defaulted, 0 = performing
"""
import csv
import os

import numpy as np

SEED = 42
N_LOANS = 10_000
rng = np.random.default_rng(SEED)

GRADES = ["A", "B", "C", "D", "E", "F", "G"]
GRADE_SHARE = [0.30, 0.28, 0.19, 0.12, 0.06, 0.035, 0.015]            # share of loans per grade
BASE_PD = {"A": 0.045, "B": 0.085, "C": 0.13, "D": 0.21,
           "E": 0.31, "F": 0.42, "G": 0.55}                            # base default probability
MEAN_RATE = {"A": 7.5, "B": 10.5, "C": 13.0, "D": 15.5,
             "E": 17.5, "F": 19.5, "G": 21.5}                          # average interest rate (%)

INTENTS = ["DEBTCONSOLIDATION", "EDUCATION", "MEDICAL", "PERSONAL", "VENTURE", "HOMEIMPROVEMENT"]
INTENT_SHARE = [0.26, 0.19, 0.18, 0.17, 0.12, 0.08]

# ---- borrower attributes -------------------------------------------------
age = np.clip(np.round(rng.normal(33, 7.5, N_LOANS)), 20, 70).astype(int)

income = np.clip(rng.lognormal(mean=np.log(60_000), sigma=0.5, size=N_LOANS), 12_000, 400_000)
income = (np.round(income / 100) * 100).astype(int)

home = rng.choice(["RENT", "MORTGAGE", "OWN", "OTHER"], N_LOANS, p=[0.50, 0.38, 0.10, 0.02])

emp_length = np.round(np.minimum(rng.exponential(4.5, N_LOANS), age - 18)).astype(int)
cred_hist = np.maximum(np.round(np.minimum(2 + rng.exponential(5, N_LOANS), age - 18)), 1).astype(int)

prior_default = rng.choice(["Y", "N"], N_LOANS, p=[0.17, 0.83])

# ---- loan attributes -----------------------------------------------------
intent = rng.choice(INTENTS, N_LOANS, p=INTENT_SHARE)
grade = rng.choice(GRADES, N_LOANS, p=GRADE_SHARE)

ratio = np.clip(rng.lognormal(mean=np.log(0.15), sigma=0.5, size=N_LOANS), 0.01, 0.60)
loan_amnt = np.clip(np.round(income * ratio / 50) * 50, 500, 35_000).astype(int)
loan_pct_income = np.round(loan_amnt / income, 2)

mean_rate = np.array([MEAN_RATE[g] for g in grade])
int_rate = np.round(np.clip(rng.normal(mean_rate, 0.9), 5.4, 23.0), 2)

# ---- default simulation --------------------------------------------------
base_pd = np.array([BASE_PD[g] for g in grade])
pd_loan = (
    base_pd
    * (1 + 2.0 * (loan_pct_income - 0.15))
    * np.where(prior_default == "Y", 1.35, 1.0)
    * np.where(np.isin(home, ["OWN", "MORTGAGE"]), 0.90, 1.0)
)
pd_loan = np.clip(pd_loan, 0.005, 0.85)
loan_status = (rng.random(N_LOANS) < pd_loan).astype(int)               # 1 = defaulted

# ---- write csv -----------------------------------------------------------
header = [
    "loan_id", "person_age", "person_income", "person_home_ownership", "person_emp_length",
    "loan_intent", "loan_grade", "loan_amnt", "loan_int_rate", "loan_status",
    "loan_percent_income", "cb_person_default_on_file", "cb_person_cred_hist_length",
]

out_path = os.path.join(os.path.dirname(__file__), "..", "data", "loans.csv")
with open(out_path, "w", newline="") as f:
    writer = csv.writer(f, lineterminator="\n")
    writer.writerow(header)
    for i in range(N_LOANS):
        writer.writerow([
            i + 1, age[i], income[i], home[i], emp_length[i],
            intent[i], grade[i], loan_amnt[i], int_rate[i], loan_status[i],
            loan_pct_income[i], prior_default[i], cred_hist[i],
        ])

print(f"Wrote {N_LOANS:,} loans to {os.path.abspath(out_path)}")
print(f"Overall default rate: {loan_status.mean():.2%}")
