-- The anon key is public, so RLS is the only thing between a client and the rows in `public`
-- (.claude/specs/SECURITY.md). A failure lists the offending objects under "Unexpected records".
begin;
select plan(2);

-- Foreign tables are listed too: they can't have RLS.
select is_empty(
  $$
    select relname from pg_class
    where relnamespace = 'public'::regnamespace
      and relkind in ('r', 'p', 'f')
      and not relrowsecurity
  $$,
  'every table in public has RLS enabled'
);

-- A view without security_invoker reads as its owner and skips RLS. A materialized view can't set it.
select is_empty(
  $$
    select relname from pg_class
    where relnamespace = 'public'::regnamespace
      and relkind in ('v', 'm')
      and not coalesce(
        (select option_value::boolean from pg_options_to_table(reloptions)
         where option_name = 'security_invoker'),
        false)
  $$,
  'every view in public has security_invoker = true'
);

select * from finish();
rollback;
