-- The anon key is public, so RLS is the only thing between a client and the rows in the exposed schemas
-- (.claude/specs/SECURITY.md): `public` and `graphql_public`, as in config.jsonc `api.schemas`.
-- A failure lists the offending objects under "Unexpected records".
begin;
select plan(3);

-- Foreign tables are listed too: they can't have RLS.
select is_empty(
  $$
    select oid::regclass::text from pg_class
    where relnamespace in ('public'::regnamespace, 'graphql_public'::regnamespace)
      and relkind in ('r', 'p', 'f')
      and not relrowsecurity
  $$,
  'every exposed table has RLS enabled'
);

-- A view without security_invoker reads as its owner and skips RLS. A materialized view can't set it.
select is_empty(
  $$
    select oid::regclass::text from pg_class
    where relnamespace in ('public'::regnamespace, 'graphql_public'::regnamespace)
      and relkind in ('v', 'm')
      and not coalesce(
        (select option_value::boolean from pg_options_to_table(reloptions)
         where option_name = 'security_invoker'),
        false)
  $$,
  'every exposed view has security_invoker = true'
);

-- A security definer function skips RLS too, and PUBLIC may execute new functions. Whatever its
-- grants, it belongs in `private`.
select is_empty(
  $$
    select oid::regprocedure::text from pg_proc
    where pronamespace in ('public'::regnamespace, 'graphql_public'::regnamespace)
      and prosecdef
  $$,
  'no exposed schema has a security definer function'
);

select * from finish();
rollback;
