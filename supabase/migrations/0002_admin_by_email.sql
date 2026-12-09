-- Owner mode by email, so the owner can be made admin before (or without) his uid being known.
-- The real owner address is set in the database from the dashboard, never in this file:
--   update public.admin_emails set email = '<owner address>' where note = 'owner';
-- Applied to project xsmtszexmzerghromxjr on 2026-12-09.

create table if not exists public.admin_emails (
  email text primary key,
  note text,
  created_at timestamptz not null default now()
);

-- No policies on purpose: only the security-definer is_admin() reads this table.
alter table public.admin_emails enable row level security;

insert into public.admin_emails (email, note)
values ('owner@example.com', 'owner')
on conflict (email) do nothing;

create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path to 'public' as $fn$
  select exists (select 1 from public.app_admins a where a.user_id = auth.uid())
      or exists (
        select 1 from public.admin_emails e
        where lower(e.email) = lower(coalesce(auth.jwt() ->> 'email', ''))
      )
$fn$;

grant execute on function public.is_admin() to authenticated, anon;

-- The prototype demo admin is removed; app_admins stays as the uid-based list.
delete from public.app_admins where user_id = '0fe7ff5f-b36b-41d8-b872-d72c868fce39';
