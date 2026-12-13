-- READ-ONLY audit queries for Supabase Postgres.
-- Safe to inspect; contains no INSERT, UPDATE, DELETE, ALTER, DROP, or GRANT.
-- Run manually only after reviewing the query text. This file is not an auto-migration.

-- 1. RLS enabled state for application tables.
SELECT n.nspname AS schema_name, c.relname AS table_name, c.relrowsecurity AS rls_enabled,
       c.relforcerowsecurity AS force_rls
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname IN ('public', 'storage')
  AND c.relkind = 'r'
ORDER BY n.nspname, c.relname;

-- 2. Policies and effective predicates.
SELECT schemaname, tablename, policyname, permissive, roles, cmd, qual, with_check
FROM pg_policies
WHERE schemaname IN ('public', 'storage')
ORDER BY schemaname, tablename, policyname;

-- 3. Exposed functions, security mode, and search_path configuration.
SELECT n.nspname AS schema_name,
       p.proname AS function_name,
       pg_get_function_identity_arguments(p.oid) AS identity_arguments,
       p.prosecdef AS security_definer,
       p.proconfig AS function_settings,
       pg_get_userbyid(p.proowner) AS owner
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname IN ('public', 'storage')
ORDER BY n.nspname, p.proname;

-- 4. Function EXECUTE grants.
SELECT routine_schema, routine_name, grantee, privilege_type
FROM information_schema.routine_privileges
WHERE routine_schema IN ('public', 'storage')
  AND privilege_type = 'EXECUTE'
ORDER BY routine_schema, routine_name, grantee;

-- 5. Storage bucket visibility (do not select object names or customer file paths).
SELECT id, name, public, file_size_limit, allowed_mime_types
FROM storage.buckets
ORDER BY name;

-- 6. Table grants for API roles.
SELECT table_schema, table_name, grantee, privilege_type
FROM information_schema.role_table_grants
WHERE table_schema = 'public'
  AND grantee IN ('anon', 'authenticated')
ORDER BY table_name, grantee, privilege_type;
