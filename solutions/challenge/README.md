# Optional challenge: give regional managers a masked roster

**The request** · Priya, a regional manager, wants to see who works in the stores in her region. She should see
names, roles and stores, with salary and contact details masked, exactly as a store manager does.

Try it yourself first. You need to change three layers. Here is one solution.

## 1. Snowflake: grant read access

Run in a Snowsight SQL worksheet:

```sql
USE ROLE BB_ADMIN;
GRANT SELECT ON TABLE BEAN_BREW.CORE.EMPLOYEES TO ROLE BB_REGIONAL;
```

Nothing else changes in Snowflake. `RAP_SCOPE` already limits `BB_REGIONAL` to rows where `region` equals
`BB_REGION`, and your masking policies already mask every role except HR.

> **Note:** `tests/test_snowflake_rbac.py` checks that the regional role *can't* read employees. After this
> challenge, that one check fails by design. Update the test to match your new rule.

## 2. Tool: allow the regional role

In `wxo/tools/bb_tools.py`, change the roster tool:

```python
@tool(name="bb_get_team_roster",
      description="List employees. Store and regional managers see their own scope with salary and contact details hidden; HR admins see everyone in full.",
      expected_credentials=_creds(["manager", "regional", "hr"]))
def bb_get_team_roster(...):
    ...
        with _session(bb_role, {"store_manager", "regional_manager", "hr_admin"}, bb_store_id, bb_region) as cur:
```

Re-import the tools with the same `orchestrate tools import` command as Step 4.

## 3. Agent: tell the master agent

In `wxo/agents/bb_master_agent.yaml`, extend rule 5:

```yaml
  5. Regional Manager ({bb_role} == "regional_manager"):
     - Permitted tools: `bb_get_inventory`, `bb_get_sales_summary`, `bb_get_team_roster` for region {bb_region}.
     - Salaries and contact details in the roster are masked by Snowflake policy.
```

Re-import the agent, then deploy it again in Agent Builder.

## Check it

Sign in as **Priya Nair** and ask *Show the team roster for my region.* The raw trace shows only `NORTH` stores,
`salary` is `null`, and email and phone are masked.
