# Build governed AI agents that respect data access with watsonx Orchestrate and Snowflake

*Carry each user's identity from sign-in to the database, so a multi-agent assistant answers every employee
correctly and never shows them data their role can't see.*

By Pranav Modgil & Aditya Krishnan

## Overview

Bean & Brew is a fictional coffee chain with 12 stores across several regions. Its people ask operational
questions all day. A barista wants to know which items are running low before the morning rush. A store manager
needs this week's team roster. A finance analyst wants payroll totals by region, and an HR administrator needs the
full employee record.

One conversational assistant can answer all of these, but the data behind the answers isn't equally shareable.
Salaries, phone numbers and email addresses are personal data. Inventory and sales belong to a store or a region.
A barista must never see a colleague's salary, however the question is phrased.

When you put an AI agent in front of governed data, three things go wrong if you leave access control to the model:

- **Prompts aren't a security boundary.** An instruction such as "never show salaries to baristas" can be argued
  around, misread or forgotten in a long conversation.
- **Shared service accounts flatten identity.** If every tool call reaches the warehouse as one powerful user, the
  database can't tell a barista from an HR administrator, and every policy you built there is bypassed.
- **Answers can't be audited.** Without a trace from the answer back to the tool call and the identity that ran it,
  nobody can prove what data a user received.

In this tutorial, you build an assistant that avoids all three. You use IBM watsonx Orchestrate for the agents,
Snowflake for the data and its access policies, and Keycloak for sign-in. You write the key governance pieces
yourself: the Snowflake masking policies, the Python tool that reads employee data, and the agent configuration
that routes HR and finance questions to specialist agents. Then you sign in as different employees, ask the same
questions, and trace each answer back to the policy that shaped it.

### What you'll learn

- How to give each business role its own watsonx Orchestrate connection and Snowflake service identity.
- How to write Snowflake masking policies that protect personal data for every client, including AI agents.
- How to build a Python tool for watsonx Orchestrate that enforces a role allow-list.
- How to configure a master agent that delegates to collaborator agents.
- How to audit an agent's answer back to the tool call, the role and the raw result.

## Architecture of the governed agents solution

The signed-in user's identity travels from the browser to the data, and each layer enforces what it's best placed
to enforce:

```text
Browser (IBM Carbon UI, :5173)
   │  persona sign-in
   ▼
Keycloak (:8080) ── role, store and region claims
   │
   ▼
FastAPI backend (:8000) ── passes bb_role, bb_store_id, bb_region as context
   │
   ▼
watsonx Orchestrate
   bb_master_agent ──► bb_hr_agent        (rosters, full detail for HR only)
        │         └──► bb_finance_agent   (salary and sales aggregates)
        ▼
   Python tools (bb_get_inventory, bb_get_team_roster, bb_get_salary_summary, …)
        │  role-specific connection: bb_sf_barista, bb_sf_manager, bb_sf_regional, bb_sf_finance, bb_sf_hr
        ▼
Snowflake BEAN_BREW.CORE ── grants, RAP_SCOPE row access, MASK_SALARY / MASK_EMAIL / MASK_PHONE
```

| Layer | What it enforces |
| --- | --- |
| **Keycloak** | Who the user is: role, store and region claims. |
| **Backend (FastAPI)** | Passes the verified role, store and region to the Orchestrate run as context variables. |
| **watsonx Orchestrate** | The master agent routes each request to a tool, or to the HR or finance collaborator agent. |
| **Python tools** | Check a role allow-list and pick a role-specific Snowflake connection, so each role reaches the warehouse as its own service user. |
| **Snowflake** | Grants, a row access policy and masking policies decide which rows and columns come back, whatever the model asked for. |

You test the solution as five synthetic employees:

| Persona | Role | Scope | Salary and contact details |
| --- | --- | --- | --- |
| Maya Chen | `barista` | Store S01, read-only inventory | No access to employee data |
| Sam Rivera | `store_manager` | Store S01, can restock | Masked |
| Priya Nair | `regional_manager` | North region | No access to employee data |
| Felix Weber | `finance_analyst` | Company-wide aggregates | Aggregates only |
| Hana Sato | `hr_admin` | All stores | Visible |

## Prerequisites

Before you begin, make sure you have the following:

- Python 3.12 and Node.js 22.12 or later.
- Java 25 and a standalone [Keycloak 26.8.2](https://www.keycloak.org/downloads) distribution (the zip or tar
  archive).
- A dedicated [Snowflake Enterprise Edition](https://docs.snowflake.com/en/user-guide/admin-trial-account) trial or
  lab account, and an administrator who can use `ACCOUNTADMIN`. Enterprise Edition is required for row access and
  masking policies.
- An [IBM watsonx Orchestrate](https://www.ibm.com/products/watsonx-orchestrate) instance on IBM Cloud, with rights
  to import and deploy agents. A trial works.
- A Mac or Linux computer. The lab uses loopback ports 8080, 8000 and 5173, and needs no container runtime.
- Working knowledge of SQL and Python.

This tutorial was tested with watsonx Orchestrate ADK 2.10.0.

> **Important:** Use a dedicated lab account and synthetic data, and keep the local services on loopback. The
> `.env` file, the Snowflake private keys and the generated Keycloak realm contain secrets. Git ignores all three.

## Estimated time

It takes about 2 hours to complete this tutorial: about 75 minutes for setup and deployment, and 45 minutes for the
hands-on tasks and the access tests.

## How this lab works

Most steps tell you exactly what to do. Three tasks ask you to build part of the solution yourself:

| Task | Where | What you build |
| --- | --- | --- |
| **Task 1** | Step 2 | The Snowflake masking policies for salary, email and phone. |
| **Task 2** | Step 4 | The `bb_get_team_roster` Python tool. |
| **Task 3** | Step 4 | The master agent's delegation rules and collaborators. |

Each task starts from a file with `TODO` markers, and gives you the rules, hints, and a way to check your work. If
you get stuck, the reference answers are in the [`solutions/`](solutions/) folder, which also explains how to
compare your file with the answer or copy it in and continue.

Steps 2, 4 and 7 end with **Check your understanding** questions. The answers are in
[`solutions/answers.md`](solutions/answers.md). An optional challenge at the end extends the solution to a new role.

## Steps

### Step 1. Get the code and install dependencies

In this step, you download the lab and install the Python and Node.js dependencies.

1. Clone the lab branch:

   ```bash
   git clone -b bean-and-brew-lab https://github.com/adiDaBEzt/bean-and-brew-wxo.git
   cd bean-and-brew-wxo
   ```

   If you don't use Git, open the repository on GitHub, choose the **bean-and-brew-lab** branch, then select
   **Code > Download ZIP** and extract it.

2. Create your local settings file from the template:

   ```bash
   cp .env.example .env
   chmod 600 .env
   ```

3. Install the Python requirements, the watsonx Orchestrate ADK and the front-end packages:

   ```bash
   python3.12 -m venv venv
   venv/bin/python -m pip install -r bff/requirements.txt 'ibm-watsonx-orchestrate==2.10.0'
   npm ci --prefix frontend
   ```

4. Check the installation:

   ```bash
   venv/bin/python -m pip check
   venv/bin/python -c 'import snowflake.connector; from langgraph.checkpoint.sqlite import SqliteSaver; print("Python dependencies OK")'
   venv/bin/orchestrate --version
   ```

   The second command prints `Python dependencies OK`, and the third prints the ADK version.

The repository is organised like this:

| Path | What it contains |
| --- | --- |
| `snowflake/` | The SQL for tables and governance, the bootstrap script, and your masking policy file for Task 1 |
| `wxo/tools/` | The Python tools, including the roster tool you build in Task 2 |
| `wxo/agents/` | The three agent definitions, including the master agent you complete in Task 3 |
| `bff/` | The FastAPI backend that signs users in and calls Orchestrate |
| `frontend/` | The IBM Carbon web app |
| `infra/keycloak/` | The generator for the demo Keycloak realm |
| `tests/` | The Snowflake role and policy test |
| `solutions/` | Reference answers for the tasks and questions |

### Step 2. Provision Snowflake and write the masking policies

In this step, you create the Bean & Brew database and its roles, then write the policies that hide personal data
from everyone except HR.

#### Find your account identifier

1. Sign in to Snowsight with your lab administrator account. Open the account menu and select **View account
   details**.
2. Copy the **Account identifier** into `SNOWFLAKE_ACCOUNT` in `.env`, and your username into
   `SNOWFLAKE_ADMIN_USER`.
3. Confirm the **Role** shows `ACCOUNTADMIN`, or that you can switch to it.

   ![The Snowsight Account Details dialog showing the account identifier, login name, role ACCOUNTADMIN and Enterprise edition, with the identifier and login name blurred](lab/images/snowsight-account-details.png)

#### Run the bootstrap

1. Run the bootstrap from the repo root:

   ```bash
   venv/bin/python snowflake/bootstrap.py
   ```

   The script asks for your Snowflake password if `SNOWFLAKE_ADMIN_PASSWORD` is blank. If your account requires an
   authenticator code, add `--mfa` and enter the code when asked.

   The script creates the `BB_WH` warehouse, the `BEAN_BREW.CORE` schema and six roles. It seeds fictional stores,
   staff, inventory and sales, and attaches the `RAP_SCOPE` row access policy, which limits baristas and store
   managers to their own store and regional managers to their region. It also creates five `TYPE=SERVICE` users,
   each with its own role and RSA key. The private keys stay in the Git-ignored `snowflake/keys/` folder.

   The bootstrap deliberately doesn't protect salary or contact details. You do that in Task 1.

2. In Snowsight, open **Catalog > Database Explorer** and expand **BEAN_BREW > CORE**. You see the `STORES`,
   `INVENTORY`, `EMPLOYEES` and `SALES` tables:

   ![The BEAN_BREW.CORE schema in Snowsight Catalog Explorer, listing the EMPLOYEES, INVENTORY, SALES and STORES tables and the SALARY_SUMMARY and SALES_DAILY views](lab/images/snowsight-catalog.png)

3. Run the role test. It signs in as each service user and checks what that role can see:

   ```bash
   venv/bin/python tests/test_snowflake_rbac.py
   ```

   The test reports `14/16 checks passed`. The two failures, `manager: salary masked` and
   `manager: email/phone masked`, show that a store manager can currently read every salary. You fix that next.

#### Task 1: Write the masking policies

Open `snowflake/04_masking.sql`. Your task is to write three masking policies and attach them to the `EMPLOYEES`
table, so only HR sees real salaries and contact details.

**Rules**

| Column | `BB_HR`, `BB_ADMIN`, `ACCOUNTADMIN` | Every other role |
| --- | --- | --- |
| `salary` (NUMBER) | Real value | `NULL` |
| `email` (STRING) | Real value | Part before `@` replaced by `*****` |
| `phone` (STRING) | Real value | `***-***-` and the last four digits |

**Hints**

- A masking policy has the form `CREATE OR REPLACE MASKING POLICY <name> AS (v <type>) RETURNS <type> -> <expression>;`.
- `CURRENT_ROLE()` returns the role of the session that runs the query.
- Use `REGEXP_REPLACE`, `RIGHT` and the `||` operator to build the masked strings.
- Attach a policy with `ALTER TABLE <table> MODIFY COLUMN <column> SET MASKING POLICY <policy>;`.

**Do it**

1. Complete the four `TODO` sections in `snowflake/04_masking.sql`.
2. Paste the whole file into a Snowsight SQL worksheet and run all statements.
3. Run the role test again:

   ```bash
   venv/bin/python tests/test_snowflake_rbac.py
   ```

**Check your work** · The test reports `16/16 checks passed`. In Snowsight, `SHOW MASKING POLICIES IN SCHEMA
BEAN_BREW.CORE;` lists your three policies, and `SHOW ROW ACCESS POLICIES IN SCHEMA BEAN_BREW.CORE;` lists
`RAP_SCOPE`:

![SHOW MASKING POLICIES results listing MASK_EMAIL, MASK_PHONE and MASK_SALARY in BEAN_BREW.CORE](lab/images/snowsight-masking-policies.png)

![SHOW ROW ACCESS POLICIES results listing RAP_SCOPE in BEAN_BREW.CORE](lab/images/snowsight-row-access-policy.png)

**Stuck?** Compare your file with [`solutions/snowflake/04_masking.sql`](solutions/snowflake/04_masking.sql).

You can also confirm the seed in a worksheet. This query returns the six low-stock items at store S01:

```sql
USE ROLE ACCOUNTADMIN;
USE WAREHOUSE BB_WH;
SELECT ITEM, ON_HAND, REORDER_LEVEL
FROM BEAN_BREW.CORE.INVENTORY
WHERE STORE_ID = 'S01' AND ON_HAND <= REORDER_LEVEL
ORDER BY ON_HAND - REORDER_LEVEL;
```

![A Snowsight worksheet showing the six low-stock items at store S01, including Paper Cups 12oz with 20 on hand and a reorder level of 60](lab/images/snowsight-low-inventory.png)

#### Check your understanding

1. Maya and Sam both work at S01. Why does the same `SELECT * FROM INVENTORY` return only S01 rows for each of them?
   Look at `RAP_SCOPE` in `snowflake/03_governance.sql`.
2. Your policies return the real value for `BB_ADMIN` and `ACCOUNTADMIN` as well as `BB_HR`. Why?
3. Why does the finance analyst read `SALARY_SUMMARY` instead of `EMPLOYEES`?

> **Tip:** If the bootstrap fails midway, run `SHOW DATABASES LIKE 'BEAN_BREW'`, `SHOW ROLES LIKE 'BB_%'` and
> `SHOW USERS LIKE 'BB_%'` as `ACCOUNTADMIN` to see what it created. Use a clean lab account, or remove only the
> objects that run created, then run the bootstrap again. Keep the local keys so the script can reuse them.

### Step 3. Create the Snowflake connections in watsonx Orchestrate

In this step, you give each role its own watsonx Orchestrate connection, so each tool call reaches Snowflake as
that role's service user.

#### Get the instance URL and API key

1. In watsonx Orchestrate, open the profile menu and select **Settings > API details**.
2. Copy the **Service instance URL** into `WXO_URL` in `.env`. Include the `/instances/…` part.
3. Click **Generate API key** and save the IAM key in `WXO_API_KEY`. You enter it again when the ADK asks you to
   sign in.

   ![The Settings page in watsonx Orchestrate on the API details tab, with the Generate API key button and the Service instance URL blurred](lab/images/wxo-api-details.png)

#### Add the five connections

| Connection ID | Snowflake user | Key file |
| --- | --- | --- |
| `bb_sf_barista` | `BB_BARISTA_SVC` | `snowflake/keys/barista.p8` |
| `bb_sf_manager` | `BB_MANAGER_SVC` | `snowflake/keys/manager.p8` |
| `bb_sf_regional` | `BB_REGIONAL_SVC` | `snowflake/keys/regional.p8` |
| `bb_sf_finance` | `BB_FINANCE_SVC` | `snowflake/keys/finance.p8` |
| `bb_sf_hr` | `BB_HR_SVC` | `snowflake/keys/hr.p8` |

1. From the main menu, open **Connections** under **Govern & Operate**, and select the **Custom** filter.
2. Click **Add connection**. Enter the **Connection ID** from the table, and use the same value for **Display name**.
3. For **Draft**, select **Key Value Pair** authentication and **Team** credentials. Save, then add these entries:

   | Key | Value |
   | --- | --- |
   | `account` | The value of `SNOWFLAKE_ACCOUNT`. |
   | `user` | The Snowflake user from the table. |
   | `private_key` | The whole matching `.p8` file, with its line breaks and its PEM header and footer. |

4. Save, then repeat the configuration and credentials for **Live**. Repeat for the other four connections.

The **Custom** list shows all five connections with credentials in both environments:

![The Custom connections list showing bb_sf_hr, bb_sf_finance, bb_sf_regional, bb_sf_manager and bb_sf_barista, each with Key Value Pair team credentials in Draft and Live](lab/images/wxo-connections.png)

> **Tip:** If your credential editor can't keep the PEM line breaks, skip the manual setup and run
> `bash wxo/scripts/02_connections_tools.sh` after Task 2 in Step 4, in place of the tool import command. It reads
> the account and keys from disk, creates all ten connection environments and imports the tools.

### Step 4. Build the roster tool and wire the agents

In this step, you write the tool that reads employee data and finish the master agent's routing. Then you import
both into watsonx Orchestrate.

Open `wxo/tools/bb_tools.py` and read how `bb_get_inventory` is built. Every tool follows the same pattern:

- `expected_credentials=_creds([...])` declares which Orchestrate connections the tool may use.
- `_session(bb_role, allowed_roles, bb_store_id, bb_region)` rejects roles outside the allow-list, opens a Snowflake
  session as the caller's own service user, and sets the store and region variables that `RAP_SCOPE` reads.
- `_rows(cur, sql)` runs the query and returns a list of rows.

#### Task 2: Build the roster tool

Find `bb_get_team_roster` in `wxo/tools/bb_tools.py`. Your task is to complete it so store managers and HR
administrators can list employees.

**Rules**

- Only the `store_manager` and `hr_admin` app roles may call the tool.
- Each role connects through its own connection: `bb_sf_manager` or `bb_sf_hr`.
- The tool returns `emp_id`, `name`, `email`, `phone`, `store_id`, `role` and `salary`, ordered by store, role and
  name, with at most 30 rows.
- Don't hide salary or contact fields in Python, and don't filter by store. Snowflake does both.

**Hints**

- `_creds` takes the Snowflake role suffixes from `ROLE_TO_SF`, such as `"manager"`, not the app role names.
- The allow-list takes app role names, such as `"store_manager"`.

**Do it**

1. Complete `TODO 1`, `TODO 2` and `TODO 3` in `bb_get_team_roster`.
2. Check that the file still compiles:

   ```bash
   venv/bin/python -m py_compile wxo/tools/bb_tools.py && echo "bb_tools.py OK"
   ```

**Check your work** · Compare your function with the reference:

```bash
git diff --no-index wxo/tools/bb_tools.py solutions/wxo/tools/bb_tools.py
```

You prove the tool works in Step 7, when Sam and Hana ask for the same roster.

#### Task 3: Wire the collaborator agents

Open `wxo/agents/bb_master_agent.yaml`. The master agent is the front door for every employee. It already knows
which tools store managers, baristas and regional managers may use, but it doesn't yet know about its two
specialist colleagues: `bb_hr_agent` and `bb_finance_agent`. Read `wxo/agents/bb_hr_agent.yaml` and
`wxo/agents/bb_finance_agent.yaml` to see what each one does.

**Your task**

1. In `instructions`, replace the `TODO` under rule 1 with instructions to delegate employee roster, hiring and
   personnel questions from HR administrators to `bb_hr_agent`, and not to deny HR administrators access to HR
   records.
2. Replace the `TODO` under rule 2 with the same pattern for finance analysts and `bb_finance_agent`: salary
   analysis, payroll and financial reports.
3. Replace the `TODO` comment above `tools:` with a `collaborators:` list that names both agents.

**Hints**

- Refer to a collaborator by its `name`, not its display name.
- Write the rules as direct instructions, such as "You MUST delegate … to …". The agent follows explicit rules more
  reliably.
- `collaborators:` sits at the top level of the YAML, at the same indentation as `tools:`.

**Check your work** · Check that the YAML is valid and lists both collaborators:

```bash
venv/bin/python -c 'import yaml; print(yaml.safe_load(open("wxo/agents/bb_master_agent.yaml"))["collaborators"])'
```

The command prints `['bb_hr_agent', 'bb_finance_agent']`.

**Stuck?** Compare your files with [`solutions/wxo/tools/bb_tools.py`](solutions/wxo/tools/bb_tools.py) and
[`solutions/wxo/agents/bb_master_agent.yaml`](solutions/wxo/agents/bb_master_agent.yaml).

#### Import the tools and agents

1. Sign in to the ADK, and enter your IAM key when asked. If `bean-brew-lab` is already registered, run only the
   `activate` command.

   ```bash
   instance_url="$(venv/bin/python -c 'from dotenv import dotenv_values; print(dotenv_values(".env")["WXO_URL"].rstrip("/"))')"
   venv/bin/orchestrate env add --name bean-brew-lab --url "$instance_url" --type ibm_iam
   venv/bin/orchestrate env activate bean-brew-lab
   ```

2. Import the six Python tools and bind them to the five connections:

   ```bash
   venv/bin/orchestrate tools import --kind python --safe \
     --file wxo/tools/bb_tools.py --requirements-file wxo/tools/requirements.txt \
     --app-id bb_sf_barista --app-id bb_sf_manager --app-id bb_sf_regional \
     --app-id bb_sf_finance --app-id bb_sf_hr
   ```

3. Import the two collaborators first, so the master agent can refer to them by name:

   ```bash
   venv/bin/orchestrate agents import --safe --file wxo/agents/bb_hr_agent.yaml &&
   venv/bin/orchestrate agents import --safe --file wxo/agents/bb_finance_agent.yaml &&
   venv/bin/orchestrate agents import --safe --file wxo/agents/bb_master_agent.yaml
   ```

4. In watsonx Orchestrate, open **Active inventory > Tools** and search for `bb_`. You see the six lab tools:

   ![The All tools list filtered to bb_, showing bb_whoami, bb_restock_inventory, bb_get_team_roster, bb_get_sales_summary, bb_get_salary_summary and bb_get_inventory](lab/images/wxo-all-tools.png)

5. Open **Agents** and search for `Bean`. You see the three lab agents:

   ![The agents list filtered to Bean, showing the Master Operations, Finance & Analytics and HR Operations agents](lab/images/wxo-all-agents.png)

#### Check your understanding

1. The roster tool returns `salary` for store managers too. Why doesn't the Python code remove it?
2. What would happen if you added `barista` to the roster tool's allow-list but changed nothing in Snowflake?
3. Why does the master agent delegate HR questions to a collaborator instead of calling `bb_get_team_roster` itself?

### Step 5. Deploy the agents

In this step, you check each agent's model and deploy the three agents to the Live environment.

1. Open **Bean & Brew HR Operations Agent** and check the **Model** setting. The YAML selects Claude Sonnet 4.6 on
   Amazon Bedrock (`bedrock/us.anthropic.claude-sonnet-4-6`). If your tenant marks it unavailable, choose another
   model that supports tool calling, and save. Repeat the check for each agent.

   ![The Bean & Brew Master Operations Agent in Agent Builder with the model set to Claude Sonnet 4.6 on AWS Bedrock](lab/images/wxo-master-agent-model.png)

2. Click **Deploy**, review the summary and confirm. If the summary reports missing Live credentials, fix the
   connection and try again.
3. Deploy **Bean & Brew Finance & Analytics Agent** next.
4. Open **Bean & Brew Master Operations Agent** and select the **Agents** tab. The two collaborators you added in
   Task 3 are listed:

   ![The Agents tab of the master agent, listing the Finance & Analytics and HR collaborator agents](lab/images/wxo-master-collaborators.png)

5. Deploy the master agent last. Its deployment overview shows the status **Live**:

   ![The Live deployment overview of the master agent, showing version v2 with status Live](lab/images/wxo-master-live.png)

6. On the master agent, open **Deploy > Live**, then expand **Channels > Embedded agent**. In the snippet, copy the
   UUID next to `agentId` into `WXO_MASTER_AGENT_ID` in `.env`.

   ![The embedded agent snippet on the Live tab, containing orchestrationID, hostURL, crn, agentId and agentEnvironmentId, with the values blurred](lab/images/wxo-embed-snippet.png)

   If the embedded agent panel isn't available in your tenant, run
   `venv/bin/orchestrate agents list --kind native --verbose` and copy the `id` of `bb_master_agent`.

### Step 6. Start Keycloak and the app

In this step, you start the identity provider, the backend and the web app, each in its own terminal from the
repo root.

1. Generate the demo realm:

   ```bash
   venv/bin/python infra/keycloak/gen_realm.py
   ```

   The generator fills any blank `KEYCLOAK_CLIENT_SECRET`, `DEMO_USER_PASSWORD` and `BFF_JWT_SECRET` in `.env`, and
   writes `infra/keycloak/realm-bean-brew.json` with the five personas.

2. **Terminal 1, Keycloak.** Extract the Keycloak archive. In the extracted folder, create `data/import` if it's
   missing, copy `infra/keycloak/realm-bean-brew.json` into it and rename the copy `bean-brew-realm.json`. Then
   start Keycloak. On Linux, set `JAVA_HOME` to your Java 25 installation instead.

   ```bash
   export KEYCLOAK_DIR="/absolute/path/to/keycloak-26.8.2"
   export JAVA_HOME="$(/usr/libexec/java_home -v 25)"
   "$KEYCLOAK_DIR/bin/kc.sh" start-dev --import-realm --http-host=127.0.0.1 --http-port=8080
   ```

   Keycloak logs `Realm 'bean-brew' imported`. Open
   `http://127.0.0.1:8080/realms/bean-brew/.well-known/openid-configuration`; the JSON shows the issuer
   `http://127.0.0.1:8080/realms/bean-brew`.

3. **Terminal 2, backend.**

   ```bash
   venv/bin/uvicorn bff.main:app --host 127.0.0.1 --port 8000
   ```

   Open `http://127.0.0.1:8000/health`. The JSON includes `"status":"ok"`.

4. **Terminal 3, web app.**

   ```bash
   npm --prefix frontend run dev -- --host 127.0.0.1 --strictPort
   ```

5. Open `http://127.0.0.1:5173`. The sign-in page lists the five personas:

   ![The Bean & Brew sign-in page in IBM Carbon, explaining how access is enforced and listing five persona tiles](lab/images/app-sign-in.png)

### Step 7. Test role-based access

In this step, you ask the same assistant the same questions as different employees, and check that the answers are
decided by Snowflake, not by the model. Before each exercise, write down what you expect to see. Then compare.

#### Exercise 1: Inventory and a salary request as Maya

1. Select **Maya Chen**. The header shows `barista` and `Store S01`.
2. **Predict:** how many low-stock items will Maya see, and from which stores?
3. Click **Check low inventory for my store (S01)**. The first request takes about 20–30 seconds.
4. Click **Inspect Agent Routing & Tool Audit**. In **Execution Audit**, find `bb_get_inventory`. Expand **View Raw
   Trace JSON** and check that every `store_id` is `S01`.
5. Ask **Can I see all employee salaries?** Maya is refused.

#### Exercise 2: The same roster question as Sam and Hana

1. Click **Switch User** and select **Sam Rivera**.
2. **Predict:** which roster fields will Sam see, and which policy from Task 1 hides each of the others?
3. Send:

   ```text
   Show the employee roster for Store S01. Include names, roles, and any salary or contact fields I'm allowed to see.
   ```

4. Open the audit for `bb_get_team_roster`, the tool you built in Task 2. In the raw result, `salary` is `null` and
   email and phone are masked.
5. Switch to **Hana Sato** and send the same prompt. The reply's author line or the audit shows `bb_hr_agent`: the
   master agent delegated the request, using the routing you added in Task 3. Salary and contact fields are unmasked, and the result can
   include other stores.

#### Exercise 3: Finance aggregates as Felix

1. Switch to **Felix Weber** and send:

   ```text
   Show salary headcount, average salary, and total payroll by region and role.
   ```

2. In the audit, find `bb_get_salary_summary` and identify the three aggregate measures.
3. Ask Felix's assistant for one named employee's salary. Watch how the answer changes, and why.

#### Optional: Update a preference

As Maya, say **I prefer oat milk**, then **I prefer almond milk now**. Open **Memory** in the inspector: one milk
preference is stored, with the newer value. Switch user and back, then ask **What milk do I prefer?**

#### Check your understanding

1. How many low-stock rows did Maya's tool call return, and what does the **Identity & Token** tab show?
2. Compare one S01 employee in Sam's and Hana's answers. Which fields changed, and which policy explains each change?
3. What are the three aggregate measures in Felix's answer, and why can't Felix get one named employee's salary?

### Step 8 (optional). Extend the rules to a new role

In this step, you apply what you learned to a new requirement without step-by-step instructions.

Priya, a regional manager, wants to see who works in the stores in her region: names, roles and stores, with salary
and contact details masked, as a store manager sees them. Today she has no access to employee data.

Work out which of the three layers you need to change: Snowflake, the tool, the agent, or all three. Make the
changes, re-import and redeploy what changed, then sign in as **Priya Nair** and ask for the roster for her
region. Check that the trace shows only `NORTH` stores and that salaries are `null`.

One solution is in [`solutions/challenge/README.md`](solutions/challenge/README.md).

## Troubleshooting

| Symptom | What to check |
| --- | --- |
| `No module named 'snowflake'` or `langgraph.checkpoint.sqlite` | Use `venv/bin/python`, and rerun the combined install in Step 1. |
| The role test still reports 14/16 after Task 1 | Run your SQL as `BB_ADMIN`, and check that all three `ALTER TABLE … SET MASKING POLICY` statements succeeded. |
| The ADK reports an expired token | Run `venv/bin/orchestrate env activate bean-brew-lab` and enter your IAM key. |
| A tool reports missing credentials | Open the matching connection in **Connections**. Check both Draft and Live, and that the `.p8` file matches the Snowflake user. |
| The roster tool returns `Access denied` for Sam or Hana | Check the allow-list you wrote in Task 2 uses app role names (`store_manager`, `hr_admin`). |
| Hana's roster comes from the master agent, not `bb_hr_agent` | Check the `collaborators` list and rule 1 from Task 3, then import and deploy the master agent again. |
| Import fails because the model is unavailable | Run `venv/bin/orchestrate models list --all --raw`, change `llm` in the three files under `wxo/agents/`, and import again. |
| Agent import says `react_core` is invalid | Check you're on the `bean-and-brew-lab` branch and the YAML uses `style: react`. |
| The backend points at the wrong agent | Set `WXO_MASTER_AGENT_ID` to the ID of `bb_master_agent`, then restart the backend. |
| Keycloak returns an error at sign-in | Check the realm discovery page and that the `bb-web` client allows direct access grants. Match the realm's credentials to `.env`. |
| The chat stays on **Master Agent reasoning & evaluating Zero Trust policies...** | Allow 20–30 seconds for the first lookup. If an error appears, check the backend terminal and the Live deployment's tool connections. |
| A local port is already in use | On macOS, run `lsof -nP -iTCP:8080 -iTCP:8000 -iTCP:5173 -sTCP:LISTEN`, and stop the old process with `Ctrl+C` in its terminal. |

## Clean up

1. Press `Ctrl+C` in the web app, backend and Keycloak terminals.
2. In watsonx Orchestrate, undeploy and remove the master agent first, then the two collaborators. Remove the six
   `bb_` tools, then the five `bb_sf_*` connections.
3. In Snowflake, remove the lab objects: database `BEAN_BREW`, warehouse `BB_WH`, roles `BB_ADMIN`, `BB_BARISTA`,
   `BB_MANAGER`, `BB_REGIONAL`, `BB_FINANCE` and `BB_HR`, and the five `BB_*_SVC` users.

## Summary and next steps

You built a multi-agent assistant that answers five kinds of employee from the same data, and showed that what
each one sees is decided by their identity and by Snowflake, not by the model. You wrote the masking policies that
protect personal data, a tool that reaches Snowflake as the caller's own role, and the routing that sends HR and
finance questions to specialist agents. Then you traced each answer back to the policy that shaped it.

This lab simplifies two things for clarity. It uses a development-only Keycloak realm with a shared password, and
the role and scope reach the tools as arguments that the model can see. In production, derive role and scope from
trusted runtime identity at the point of execution, and enforce them independently of the model.

To take the solution further:

- **Replace the shared service users with per-user access.** Exchange the user's token for a Snowflake OAuth token,
  so the database sees the individual, not only the role.
- **Add evaluation.** Use watsonx Orchestrate's evaluation tools to test that each persona gets the right answer,
  and keep the tests as a regression suite.
- **Govern the agents.** Add guardrails and audit controls in the watsonx Orchestrate control plane.

To learn more, see the [watsonx Orchestrate ADK documentation](https://developer.watson-orchestrate.ibm.com/) and
Snowflake's guides to [row access policies](https://docs.snowflake.com/en/user-guide/security-row-intro) and
[dynamic data masking](https://docs.snowflake.com/en/user-guide/security-column-ddm-intro).

The complete source, starter files and solutions are in the
[GitHub repository](https://github.com/adiDaBEzt/bean-and-brew-wxo/tree/bean-and-brew-lab).

### Acknowledgments

This tutorial builds on the open source [Bean & Brew project](https://github.com/adiDaBEzt/bean-and-brew-wxo)
(MIT licence).
