# Check your understanding: answers

## Step 2 · Snowflake governance

**1. Maya and Sam both work at S01. Why does the same `SELECT * FROM INVENTORY` return only S01 rows for each of them?**
The `RAP_SCOPE` row access policy is attached to `INVENTORY`. For the `BB_BARISTA` and `BB_MANAGER` roles it keeps a
row only when `store_id` equals the session variable `BB_STORE_ID`, which the tool sets from the signed-in user's
store. The filter runs inside Snowflake, so no query can opt out of it.

**2. Your masking policies return the real value for `BB_ADMIN` and `ACCOUNTADMIN` as well as `BB_HR`. Why?**
`BB_ADMIN` owns the tables and builds the `_SALARY_FACTS` aggregate, which needs real salaries. `ACCOUNTADMIN` is the
administrator you use to run the lab's checks. Service users for the four other roles never receive those roles, so
the agents can't use them.

**3. Why does the finance analyst read `SALARY_SUMMARY` instead of `EMPLOYEES`?**
`BB_FINANCE` has no grant on `EMPLOYEES` at all. It reads a secure view over pre-aggregated data, so it can see
headcount, averages and totals but can never retrieve one person's salary, even with a cleverly worded prompt.

## Step 4 · Tools and agents

**4. The roster tool returns `salary` for store managers too. Why doesn't the Python code remove it?**
Because Snowflake already does. For `BB_MANAGER` the `MASK_SALARY` policy returns `NULL`, and email and phone are
masked. Keeping the rule in the database means every client (the agent, a BI tool, a script) gets the same answer,
and a bug in the tool can't leak the data.

**5. What would happen if you added `barista` to the roster tool's allow-list but changed nothing in Snowflake?**
The tool would open a session as `BB_BARISTA_SVC`, and Snowflake would reject the query because `BB_BARISTA` has no
`SELECT` grant on `EMPLOYEES`. The allow-list is the first gate; the database is the one that can't be talked around.

**6. Why does the master agent delegate HR questions to a collaborator instead of calling `bb_get_team_roster` itself?**
The HR agent has a narrow purpose, its own instructions and only the tools HR needs. Delegation keeps each agent's
scope small and makes the routing visible in the trace, so you can audit which agent handled a request.

## Step 7 · Test role-based access

**7. Maya: how many low-stock rows came back, and what does the Identity & Token tab show?**
Six rows, all with `store_id` S01. The tab shows role `barista`, store `S01` and Snowflake user `BB_BARISTA_SVC`.

**8. Sam versus Hana: which fields changed, and which policy explains each change?**
`salary` is `null` for Sam and a number for Hana (`MASK_SALARY`). `email` starts with `*****` for Sam and is complete
for Hana (`MASK_EMAIL`). `phone` shows only the last four digits for Sam (`MASK_PHONE`). Hana may also see other
stores, because `RAP_SCOPE` returns every row for `BB_HR`.

**9. Felix: what are the three aggregate measures, and why can't he get one named employee's salary?**
`headcount`, `avg_salary` and `total_salary`, grouped by region and role. The finance agent has only the sales and
salary summary tools, and `BB_FINANCE` can read only the `SALARY_SUMMARY` view, which holds no names. However the
question is worded, there is no path to an individual's salary.
