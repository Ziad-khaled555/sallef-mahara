-- 0005_profile_rpc_and_column_lock.sql
-- Applied on 2026-12-10 right after 0003, in the same dashboard session.
--
-- 0003 kept the moderation columns away from visitors. This closes the same gap for
-- signed-in users: the client used to read its own row with select('*') and the admin
-- screens read other people's banned / ban_reason / verify_note directly. Now
--   * my_profile() returns the caller's own row only, and
--   * admin_list_banned(), admin_verify_requests(), admin_search_users(q),
--     admin_deleted_users() return the admin views, each refusing anyone who is not
--     is_admin().
-- The app was switched to those functions in the same commit, and only then were the
-- sensitive columns taken away from the authenticated role.
--
-- Order matters: create the functions, ship the app, then revoke.

begin;

-- ---------------------------------------------------------------- own profile
create or replace function public.my_profile() returns jsonb
language sql stable security definer set search_path to 'public' as $function$
  select to_jsonb(p) from public.profiles p where p.id = auth.uid()
$function$;
grant execute on function public.my_profile() to authenticated;
revoke execute on function public.my_profile() from anon, public;

-- ---------------------------------------------------------------- admin screens
create or replace function public.admin_list_banned() returns jsonb
language plpgsql stable security definer set search_path to 'public' as $function$
begin
  if not public.is_admin() then raise exception 'not_admin' using errcode = '42501'; end if;
  return coalesce((
    select jsonb_agg(to_jsonb(p) order by p.banned_at desc nulls last)
    from (select id, name, avatar_url, role, verified, banned, ban_reason, banned_at
          from public.profiles where banned is true
          order by banned_at desc nulls last limit 50) p), '[]'::jsonb);
end $function$;
grant execute on function public.admin_list_banned() to authenticated;
revoke execute on function public.admin_list_banned() from anon, public;

create or replace function public.admin_verify_requests() returns jsonb
language plpgsql stable security definer set search_path to 'public' as $function$
begin
  if not public.is_admin() then raise exception 'not_admin' using errcode = '42501'; end if;
  return coalesce((
    select jsonb_agg(to_jsonb(p) order by p.verify_at asc nulls last)
    from (select id, name, avatar_url, city, bio, verify_note, verify_status, verify_at, created_at, taught_mins
          from public.profiles where verify_status = 'pending'
          order by verify_at asc nulls last limit 50) p), '[]'::jsonb);
end $function$;
grant execute on function public.admin_verify_requests() to authenticated;
revoke execute on function public.admin_verify_requests() from anon, public;

create or replace function public.admin_search_users(q text) returns jsonb
language plpgsql stable security definer set search_path to 'public' as $function$
declare term text := btrim(coalesce(q, ''));
begin
  if not public.is_admin() then raise exception 'not_admin' using errcode = '42501'; end if;
  if term = '' then return '[]'::jsonb; end if;
  return coalesce((
    select jsonb_agg(to_jsonb(p) order by p.name)
    from (select id, name, city, verified, role, banned, ban_reason, verify_status, created_at, taught_mins
          from public.profiles where name ilike '%' || term || '%'
          order by name limit 30) p), '[]'::jsonb);
end $function$;
grant execute on function public.admin_search_users(text) to authenticated;
revoke execute on function public.admin_search_users(text) from anon, public;

create or replace function public.admin_deleted_users() returns jsonb
language plpgsql stable security definer set search_path to 'public' as $function$
begin
  if not public.is_admin() then raise exception 'not_admin' using errcode = '42501'; end if;
  return coalesce((
    select jsonb_agg(to_jsonb(p) order by p.deleted_at desc)
    from (select id, name, avatar_url, deleted_at
          from public.profiles where deleted_at is not null
          order by deleted_at desc limit 100) p), '[]'::jsonb);
end $function$;
grant execute on function public.admin_deleted_users() to authenticated;
revoke execute on function public.admin_deleted_users() from anon, public;

commit;

begin;
revoke select on public.profiles from authenticated;
grant select (id, name, bio, city, teach, learn, lang, theme, rating, ratings_count, created_at,
              is_demo, avatar_url, taught_mins, verified, role)
  on public.profiles to authenticated;
commit;