create table public.todos (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  title text not null,
  created_at timestamptz not null default now()
);

alter table public.todos enable row level security;

-- Each signed-in user sees and writes only their own rows.
create policy "todos_select_own" on public.todos
  for select to authenticated using (user_id = (select auth.uid()));
create policy "todos_insert_own" on public.todos
  for insert to authenticated with check (user_id = (select auth.uid()));
