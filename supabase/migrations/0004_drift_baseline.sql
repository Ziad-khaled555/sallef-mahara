-- 0004_drift_baseline.sql
-- Baseline of everything that was applied straight from the Supabase dashboard or the SQL
-- editor before 2026-12-10 and never lived in the repo. The definitions below are the live
-- ones, read back from the database with pg_get_functiondef() on 2026-12-10, so this file
-- describes what actually runs and not what was intended.
--
-- It is documentation: the objects already exist. Running it again is harmless (create or
-- replace), but it is not needed for a fresh project, where 0001 + 0002 + 0003 build the
-- schema in order.
--
-- Not covered here because they came from the first build of the project: the base tables
-- (profiles, offers, posts, post_comments, post_likes, sessions, messages, chat_reads,
-- ratings, certificates, credit_events, reports, blocks, follows, support_messages,
-- push_subs) and their original policies. What is covered is the drift: the columns and
-- functions added from the dashboard afterwards.

-- profiles columns added from the dashboard after the first build
alter table public.profiles add column if not exists role text;
alter table public.profiles add column if not exists deleted_at timestamptz;
alter table public.profiles add column if not exists banned boolean not null default false;
alter table public.profiles add column if not exists ban_reason text;
alter table public.profiles add column if not exists banned_at timestamptz;
alter table public.profiles add column if not exists email_ok boolean not null default true;
alter table public.profiles add column if not exists verify_status text not null default 'none';
alter table public.profiles add column if not exists verify_note text;
alter table public.profiles add column if not exists verify_at timestamptz;
alter table public.profiles add column if not exists taught_mins integer not null default 0;
alter table public.profiles add column if not exists notif_msg boolean not null default true;
alter table public.profiles add column if not exists notif_sess boolean not null default true;
alter table public.profiles add column if not exists name_changed_at timestamptz;

do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'profiles_role_check') then
    alter table public.profiles
      add constraint profiles_role_check check (role is null or role in ('owner','support'));
  end if;
end $$;

-- ---------------------------------------------------------------- functions

create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path to 'public' as $function$
  select exists (select 1 from public.app_admins a where a.user_id = auth.uid())
      or exists (
           select 1 from public.admin_emails e
           join auth.users u on u.id = auth.uid()
           where lower(e.email) = lower(u.email)
             and exists (select 1 from auth.identities i
                         where i.user_id = u.id and i.provider = 'google'))
$function$;

create or replace function public.is_deleted_user(u uuid) returns boolean
language sql stable security definer set search_path to 'public' as $function$
  select coalesce((select p.deleted_at is not null from public.profiles p where p.id = u), false)
$function$;

create or replace function public.blocked_pair(a uuid, b uuid) returns boolean
language sql stable security definer set search_path to 'public' as $function$
  select exists (select 1 from public.blocks
                 where (blocker_id = a and blocked_id = b)
                    or (blocker_id = b and blocked_id = a))
$function$;

create or replace function public.protect_profile() returns trigger
language plpgsql security definer set search_path to 'public' as $function$
begin
  if auth.uid() is not null and not public.is_admin()
     and coalesce(current_setting('app.internal', true), '') <> '1' then
    new.banned := old.banned;
    new.ban_reason := old.ban_reason;
    new.banned_at := old.banned_at;
    new.taught_mins := old.taught_mins;
    new.email_ok := old.email_ok;
    new.is_demo := old.is_demo;
    new.verified := old.verified;
    new.verify_status := old.verify_status;
    new.verify_note := old.verify_note;
    new.verify_at := old.verify_at;
    new.rating := old.rating;
    new.ratings_count := old.ratings_count;
    new.role := old.role;
  end if;
  return new;
end $function$;

create or replace function public.handle_new_user() returns trigger
language plpgsql security definer as $function$
begin
  insert into public.profiles (id, name)
    values (new.id, coalesce(new.raw_user_meta_data->>'name',''))
    on conflict (id) do nothing;
  insert into public.credit_events(user_id, delta, reason)
    select new.id, 3, 'starter'
    where not exists (select 1 from public.credit_events c
                      where c.user_id = new.id and c.reason = 'starter');
  return new;
end $function$;

create or replace function public.admin_soft_delete_user(target uuid) returns void
language plpgsql security definer set search_path to 'public' as $function$
begin
  if not public.is_admin() then raise exception 'not_admin'; end if;
  update public.profiles
     set deleted_at = now(), banned = true, ban_reason = 'deleted', banned_at = now()
   where id = target;
end $function$;

create or replace function public.admin_restore_user(target uuid) returns void
language plpgsql security definer set search_path to 'public' as $function$
begin
  if not public.is_admin() then raise exception 'not_admin'; end if;
  update public.profiles
     set deleted_at = null, banned = false, ban_reason = null, banned_at = null
   where id = target;
end $function$;

create or replace function public.admin_delete_user(target uuid) returns void
language plpgsql security definer set search_path to 'public' as $function$
begin
  if not public.is_admin() then raise exception 'not allowed' using errcode = '42501'; end if;
  if target is null then raise exception 'no user'; end if;
  if target = auth.uid() then raise exception 'مش تقدر تحذف حسابك من هنا'; end if;
  delete from public.messages where sender_id = target or session_id in (select id from public.sessions where teacher_id = target or learner_id = target);
  delete from public.chat_reads where user_id = target;
  delete from public.ratings where rater_id = target or ratee_id = target;
  delete from public.certificates where user_id = target;
  delete from public.credit_events where user_id = target;
  delete from public.sessions where teacher_id = target or learner_id = target;
  delete from public.post_comments where user_id = target;
  delete from public.post_likes where user_id = target;
  delete from public.posts where user_id = target;
  delete from public.reports where reporter_id = target;
  delete from public.blocks where blocker_id = target or blocked_id = target;
  delete from public.follows where follower_id = target or followee_id = target;
  delete from public.offers where user_id = target;
  delete from public.support_messages where user_id = target;
  delete from public.push_subs where user_id = target;
  delete from public.analytics_events where user_id = target;
  delete from public.profiles where id = target;
  delete from auth.users where id = target;
end $function$;

create or replace function public.analytics_overview() returns json
language plpgsql security definer set search_path to 'public' as $function$
declare r json;
begin
  if not public.is_admin() then raise exception 'not allowed' using errcode = '42501'; end if;
  select json_build_object(
    'opens',    (select count(*) from public.analytics_events where kind = 'open'),
    'devices',  (select count(distinct anon_id) from public.analytics_events where kind = 'open' and anon_id is not null),
    'users',    (select count(*) from public.profiles),
    'logins',   (select count(*) from public.analytics_events where kind = 'login'),
    'signups7', (select count(*) from public.profiles where created_at > now() - interval '7 days'),
    'active7',  (select count(distinct user_id) from public.analytics_events where user_id is not null and created_at > now() - interval '7 days'),
    'returning',(select count(*) from (
                   select anon_id from public.analytics_events
                   where kind = 'open' and anon_id is not null
                   group by anon_id having count(distinct date_trunc('day', created_at)) > 1) z),
    'daily',    (select coalesce(json_agg(json_build_object('d', d::date, 'o', o, 'u', u) order by d), '[]'::json)
                 from (select date_trunc('day', created_at) d, count(*) o, count(distinct anon_id) u
                       from public.analytics_events
                       where kind = 'open' and created_at > now() - interval '14 days'
                       group by 1) x)
  ) into r;
  return r;
end $function$;

-- ---------------------------------------------------------------- auth settings
-- Set from the dashboard on 2026-12-10 (Authentication -> Rate Limits), not SQL, recorded
-- here because it is part of the security posture:
--   rate limit for sign-ups and sign-ins: 10 per 5 minutes per IP (120/hour, was 30 per 5 min,
--                                         briefly 2, then relaxed the same day). Supabase has one
--                                         combined knob for both, so a separate 10-per-hour cap
--                                         on sign-ups alone is not available from this screen.
--   rate limit for token verifications:   2 per 5 minutes per IP
--   rate limit for sending emails:        2 per hour
--   rate limit for anonymous users:       30 per hour (unused by this app)
--   minimum interval per user:            60 seconds
--   mailer_autoconfirm stays ON until custom SMTP is configured.
