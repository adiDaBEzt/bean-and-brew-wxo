-- 04_masking.sql: column masking for BEAN_BREW.CORE.EMPLOYEES  (lab Step 2, Task 1)
--
-- Your task: write three masking policies and attach them to the EMPLOYEES table, so that
-- only the HR role sees real salaries and contact details. Then run this file in a
-- Snowsight SQL worksheet and check your work with:  venv/bin/python tests/test_snowflake_rbac.py
--
-- Rules
--   * Roles that see the real value: BB_HR, BB_ADMIN, ACCOUNTADMIN.
--   * Everyone else:
--       salary -> NULL
--       email  -> the part before @ replaced by five asterisks   (maya.chen@beanandbrew.example -> *****@beanandbrew.example)
--       phone  -> '***-***-' followed by the last four digits     (555-010-1001 -> ***-***-1001)
--
-- Hints
--   * Policy syntax:  CREATE OR REPLACE MASKING POLICY <name> AS (v <type>) RETURNS <type> -> <expression>;
--   * CURRENT_ROLE() returns the role of the session running the query.
--   * Useful functions: REGEXP_REPLACE(value, pattern, replacement), RIGHT(value, n), and || to join strings.
--   * Attach a policy with:  ALTER TABLE <table> MODIFY COLUMN <column> SET MASKING POLICY <policy>;
--   * Column types: salary is NUMBER, email and phone are STRING.
--
-- Stuck? The reference answer is in solutions/snowflake/04_masking.sql.

USE ROLE BB_ADMIN;
USE WAREHOUSE BB_WH;
USE SCHEMA BEAN_BREW.CORE;

-- TODO 1: create MASK_SALARY (NUMBER).


-- TODO 2: create MASK_EMAIL (STRING).


-- TODO 3: create MASK_PHONE (STRING).


-- TODO 4: attach the three policies to EMPLOYEES.salary, EMPLOYEES.email and EMPLOYEES.phone.

