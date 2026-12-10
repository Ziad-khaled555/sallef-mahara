-- 0006_user_messages.sql
-- Owner -> user messages that land in the app bell.
--
-- * public.user_messages holds one row per message the owner sends to one user.
--   Rows are durable; nothing in the app deletes them.
-- * A signed-in user can read only their own rows (RLS) and can only set read_at
--   through mark_user_message_read(). There is no insert, update or delete policy
--   for the authenticated role at all, so a normal user cannot send a message to
--   anyone, cannot edit a message body and cannot read someone else's messages.
-- * Sending is admin_send_user_message(), gated by is_admin().
-- * admin_search_users() now matches on email as well as name and returns the
--   email, so the owner can find an account by the address it signed up with.

begin;

create table if not exists public.user_messages (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  from_admin boolean not null default true,
  title text,
  body text not null,
  created_at timestamptz not null default now(),
  read_at timestamptz
);

create index if not exists user_messages_user_idx on public.user_messages (user_id, created_at desc);

alter table public.user_messages enable row level security;

drop policy if exists um_read_own on public.user_messages;
create policy um_read_own on public.user_messages
  for select to authenticated
  using (user_id = auth.uid());

revoke all on public.user_messages from anon, authenticated;
grant select on public.user_messages to authenticated;

-- ---------------------------------------------------------------- read marker
create or replace function public.mark_user_message_read(mid uuid) returns boolean
language plpgsql security definer set search_path to 'public' as $function$
begin
  if auth.uid() is null then return false; end if;
  update public.user_messages
     set read_at = now()
   where id = mid and user_id = auth.uid() and read_at is null;
  return found;
end $function$;
grant execute on function public.mark_user_message_read(uuid) to authenticated;
revoke execute on function public.mark_user_message_read(uuid) from anon, public;

-- ---------------------------------------------------------------- owner sends
create or replace function public.admin_send_user_message(target uuid, body text, title text default null)
returns jsonb
language plpgsql security definer set search_path to 'public' as $function$
declare row_out public.user_messages;
begin
  if not public.is_admin() then raise exception 'not_admin' using errcode = '42501'; end if;
  if target is null then raise exception 'no_target'; end if;
  if btrim(coalesce(body, '')) = '' then raise exception 'empty_body'; end if;
  if not exists (select 1 from public.profiles p where p.id = target) then
    raise exception 'no_such_user';
  end if;
  insert into public.user_messages (user_id, from_admin, title, body)
  values (target, true, nullif(btrim(coalesce(title, '')), ''), btrim(body))
  returning * into row_out;
  return to_jsonb(row_out);
end $function$;
grant execute on function public.admin_send_user_message(uuid, text, text) to authenticated;
revoke execute on function public.admin_send_user_message(uuid, text, text) from anon, public;

-- ---------------------------------------------------------------- search by email too
create or replace function public.admin_search_users(q text) returns jsonb
language plpgsql stable security definer set search_path to 'public' as $function$
declare term text := btrim(coalesce(q, ''));
begin
  if not public.is_admin() then raise exception 'not_admin' using errcode = '42501'; end if;
  if term = '' then return '[]'::jsonb; end if;
  return coalesce((
    select jsonb_agg(x order by x->>'name')
    from (
      select jsonb_build_object(
               'id', p.id, 'name', p.name, 'city', p.city, 'verified', p.verified,
               'role', p.role, 'banned', p.banned, 'ban_reason', p.ban_reason,
               'verify_status', p.verify_status, 'created_at', p.created_at,
               'taught_mins', p.taught_mins, 'email', u.email) as x
      from public.profiles p
      left join auth.users u on u.id = p.id
      where p.name ilike '%' || term || '%'
         or coalesce(u.email, '') ilike '%' || term || '%'
      order by p.name
      limit 30) s), '[]'::jsonb);
end $function$;
grant execute on function public.admin_search_users(text) to authenticated;
revoke execute on function public.admin_search_users(text) from anon, public;

commit;
