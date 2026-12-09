-- ============================================================
-- سلّف مهارة — v1.0 release migration
-- Adds: verification review flow, session meeting link,
--       first-party analytics, owner account deletion.
-- Safe to re-run (idempotent).
-- ============================================================

-- 1) التوثيق: طلب من المستخدم → مراجعة المالك → شارة
alter table public.profiles
  add column if not exists verify_status text not null default 'none',
  add column if not exists verify_note   text,
  add column if not exists verify_at     timestamptz;

alter table public.profiles drop constraint if exists profiles_verify_status_chk;
alter table public.profiles add constraint profiles_verify_status_chk
  check (verify_status in ('none','pending','approved','rejected'));

-- 2) المستخدم ما يقدرش يعدّل شارة التوثيق أو الحظر بنفسه
create or replace function public.protect_profile()
returns trigger language plpgsql security definer set search_path to 'public' as $function$
begin
  if auth.uid() is not null and not public.is_admin() and coalesce(current_setting('app.internal', true), '') <> '1' then
    new.banned := old.banned; new.ban_reason := old.ban_reason; new.banned_at := old.banned_at;
    new.taught_mins := old.taught_mins; new.email_ok := old.email_ok; new.is_demo := old.is_demo;
    new.verified := old.verified;
    new.verify_status := old.verify_status;
    new.verify_note := old.verify_note;
    new.verify_at := old.verify_at;
  end if;
  return new;
end $function$;

-- 3) مكان الجلسة: لينك Google Meet / Zoom (مفيش فيديو مبني في التطبيق)
alter table public.sessions add column if not exists meeting_url text;

-- 4) إحصائيات أول-طرف (من غير أي خدمة خارجية ومن غير كوكيز)
create table if not exists public.analytics_events (
  id         bigserial primary key,
  kind       text not null,
  anon_id    text,
  user_id    uuid,
  path       text,
  created_at timestamptz not null default now()
);
create index if not exists analytics_events_created_idx on public.analytics_events (created_at desc);
create index if not exists analytics_events_kind_idx    on public.analytics_events (kind, created_at desc);

alter table public.analytics_events enable row level security;
grant insert on public.analytics_events to anon, authenticated;
grant usage, select on sequence public.analytics_events_id_seq to anon, authenticated;

drop policy if exists ae_ins on public.analytics_events;
create policy ae_ins on public.analytics_events for insert to anon, authenticated
  with check (kind in ('open','signup','login'));

drop policy if exists ae_sel_admin on public.analytics_events;
create policy ae_sel_admin on public.analytics_events for select to authenticated using (public.is_admin());

create or replace function public.analytics_overview()
returns json language plpgsql security definer set search_path to 'public' as $function$
declare r json;
begin
  if not public.is_admin() then raise exception 'not allowed' using errcode = '42501'; end if;
  select json_build_object(
    'opens',     (select count(*) from public.analytics_events where kind = 'open'),
    'devices',   (select count(distinct anon_id) from public.analytics_events where kind = 'open' and anon_id is not null),
    'users',     (select count(*) from public.profiles),
    'logins',    (select count(*) from public.analytics_events where kind = 'login'),
    'signups7',  (select count(*) from public.profiles where created_at > now() - interval '7 days'),
    'active7',   (select count(distinct user_id) from public.analytics_events where user_id is not null and created_at > now() - interval '7 days'),
    'returning', (select count(*) from (
                    select anon_id from public.analytics_events
                    where kind = 'open' and anon_id is not null
                    group by anon_id having count(distinct date_trunc('day', created_at)) > 1
                  ) z),
    'daily',     (select coalesce(json_agg(json_build_object('d', d::date, 'o', o, 'u', u) order by d), '[]'::json) from (
                    select date_trunc('day', created_at) d, count(*) o, count(distinct anon_id) u
                    from public.analytics_events
                    where kind = 'open' and created_at > now() - interval '14 days'
                    group by 1
                  ) x)
  ) into r;
  return r;
end $function$;
grant execute on function public.analytics_overview() to authenticated;

-- 5) حذف حساب أي مستخدم من نسخة المالك
create or replace function public.admin_delete_user(target uuid)
returns void language plpgsql security definer set search_path to 'public' as $function$
begin
  if not public.is_admin() then raise exception 'not allowed' using errcode = '42501'; end if;
  if target is null then raise exception 'no user'; end if;
  if target = auth.uid() then raise exception 'مش تقدر تحذف حسابك من هنا'; end if;

  delete from public.messages where sender_id = target
     or session_id in (select id from public.sessions where teacher_id = target or learner_id = target);
  delete from public.chat_reads  where user_id = target;
  delete from public.ratings     where rater_id = target or ratee_id = target;
  delete from public.certificates where user_id = target;
  delete from public.credit_events where user_id = target;
  delete from public.sessions    where teacher_id = target or learner_id = target;
  delete from public.post_comments where user_id = target;
  delete from public.post_likes  where user_id = target;
  delete from public.posts       where user_id = target;
  delete from public.reports     where reporter_id = target;
  delete from public.blocks      where blocker_id = target or blocked_id = target;
  delete from public.follows     where follower_id = target or followee_id = target;
  delete from public.offers      where user_id = target;
  delete from public.support_messages where user_id = target;
  delete from public.push_subs   where user_id = target;
  delete from public.analytics_events where user_id = target;
  delete from public.profiles    where id = target;
  delete from auth.users         where id = target;
end $function$;
grant execute on function public.admin_delete_user(uuid) to authenticated;
