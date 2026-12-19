-- Proof of primary keys and foreign keys (run in Supabase SQL Editor)
-- 1. All primary keys and foreign keys in the public schema
SELECT conrelid::regclass AS table_name,
       conname AS constraint_name,
       CASE contype WHEN 'p' THEN 'PRIMARY KEY' WHEN 'f' THEN 'FOREIGN KEY' WHEN 'u' THEN 'UNIQUE' WHEN 'c' THEN 'CHECK' END AS kind,
       pg_get_constraintdef(oid) AS definition
FROM pg_constraint
WHERE connamespace = 'public'::regnamespace
  AND contype IN ('p','f','u','c')
ORDER BY kind, table_name, constraint_name;

-- 2. Tables without a primary key (expect 0 rows)
SELECT t.table_name
FROM information_schema.tables t
LEFT JOIN information_schema.table_constraints c
  ON c.table_schema = t.table_schema AND c.table_name = t.table_name AND c.constraint_type = 'PRIMARY KEY'
WHERE t.table_schema = 'public' AND t.table_type = 'BASE TABLE' AND c.constraint_name IS NULL;

-- 3. Foreign keys and their ON DELETE rule (expect no NO ACTION unless intended)
SELECT conrelid::regclass AS child_table,
       confrelid::regclass AS parent_table,
       conname,
       pg_get_constraintdef(oid) AS definition
FROM pg_constraint
WHERE connamespace = 'public'::regnamespace AND contype = 'f'
ORDER BY 1, 3;
