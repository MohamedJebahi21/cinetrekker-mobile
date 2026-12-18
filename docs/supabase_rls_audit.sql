-- Read-only Supabase RLS and privilege audit for CineTrekker.
-- Run in the Supabase SQL Editor using a role allowed to inspect catalog
-- metadata. This script contains SELECT statements only and changes no data,
-- policies, grants, or table settings.

-- 1. Public tables: RLS state, owner, and whether the owner bypasses RLS.
select
  n.nspname as schema_name,
  c.relname as table_name,
  c.relrowsecurity as rls_enabled,
  c.relforcerowsecurity as rls_forced,
  pg_get_userbyid(c.relowner) as table_owner,
  owner_role.rolsuper as owner_is_superuser,
  owner_role.rolbypassrls as owner_bypasses_rls
from pg_class as c
join pg_namespace as n on n.oid = c.relnamespace
join pg_roles as owner_role on owner_role.oid = c.relowner
where n.nspname = 'public'
  and c.relkind in ('r', 'p')
order by c.relname;

-- 2. Every row-level policy in public, including its command, roles,
--    USING predicate, and WITH CHECK predicate.
select
  schemaname as schema_name,
  tablename as table_name,
  policyname as policy_name,
  permissive,
  roles,
  cmd as command,
  qual as using_expression,
  with_check as check_expression
from pg_policies
where schemaname = 'public'
order by tablename, policyname;

-- 3. Table-level privileges granted to API roles or PUBLIC.
--    RLS policies do not remove these grants; both layers must be reviewed.
select
  table_schema as schema_name,
  table_name,
  grantee,
  privilege_type,
  is_grantable
from information_schema.role_table_grants
where table_schema = 'public'
  and grantee in ('anon', 'authenticated', 'service_role', 'PUBLIC')
order by table_name, grantee, privilege_type;

-- 4. Column-level privileges, which can expose columns even when table-level
--    grants look limited.
select
  table_schema as schema_name,
  table_name,
  column_name,
  grantee,
  privilege_type,
  is_grantable
from information_schema.column_privileges
where table_schema = 'public'
  and grantee in ('anon', 'authenticated', 'service_role', 'PUBLIC')
order by table_name, column_name, grantee, privilege_type;

-- 5. API role properties relevant to RLS bypass review.
select
  rolname as role_name,
  rolsuper as is_superuser,
  rolbypassrls as bypasses_rls,
  rolcanlogin as can_login
from pg_roles
where rolname in ('anon', 'authenticated', 'service_role')
order by rolname;

-- 6. Default privileges for public-schema objects. These affect grants on
--    objects created in the future and are separate from current table grants.
select
  pg_get_userbyid(d.defaclrole) as grantor,
  n.nspname as schema_name,
  d.defaclobjtype as object_type,
  d.defaclacl as default_acl
from pg_default_acl as d
left join pg_namespace as n on n.oid = d.defaclnamespace
where n.nspname = 'public'
order by grantor, object_type;
