# Solutions

Reference answers for the hands-on tasks in the [lab guide](../README.md). Try each task yourself first, then
compare your work with the files here.

| Lab task | Your file | Reference answer |
| --- | --- | --- |
| Step 2, Task 1 · Write the masking policies | `snowflake/04_masking.sql` | [`snowflake/04_masking.sql`](snowflake/04_masking.sql) |
| Step 4, Task 2 · Build the roster tool | `wxo/tools/bb_tools.py` | [`wxo/tools/bb_tools.py`](wxo/tools/bb_tools.py) |
| Step 4, Task 3 · Wire the collaborator agents | `wxo/agents/bb_master_agent.yaml` | [`wxo/agents/bb_master_agent.yaml`](wxo/agents/bb_master_agent.yaml) |
| Check your understanding | — | [`answers.md`](answers.md) |
| Optional challenge · Regional roster | — | [`challenge/README.md`](challenge/README.md) |

## Compare your work

From the repo root, see how your file differs from the reference:

```bash
git diff --no-index snowflake/04_masking.sql solutions/snowflake/04_masking.sql
git diff --no-index wxo/tools/bb_tools.py solutions/wxo/tools/bb_tools.py
git diff --no-index wxo/agents/bb_master_agent.yaml solutions/wxo/agents/bb_master_agent.yaml
```

## Use a reference answer to continue

If you want to move on, copy the reference file over yours, then carry on from the step where you stopped:

```bash
cp solutions/snowflake/04_masking.sql snowflake/04_masking.sql
cp solutions/wxo/tools/bb_tools.py wxo/tools/bb_tools.py
cp solutions/wxo/agents/bb_master_agent.yaml wxo/agents/bb_master_agent.yaml
```

Copy only the file for the task you're on. Each later step expects the earlier tasks to be complete.
