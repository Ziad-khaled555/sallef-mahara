-- 0003_security_hardening.sql
-- Applied on 2026-12-10 in the Supabase SQL editor for project xsmtszexmzerghromxjr,
-- after the security audit of the same day. Recorded here verbatim so the dashboard
-- state and the repo stay in step.
--
-- 1) profiles: the anon role loses table SELECT and keeps the display columns only, so a
--    visitor can no longer read banned, ban_reason, banned_at, deleted_at, email_ok,
--    verify_note, notif_msg or notif_sess. role and verified stay readable on purpose:
--    the owner and verified badges are drawn on public cards. anon also loses every
--    write privilege on these tables.
-- 2) offers: readers see active offers, their own offers, or everything if admin.
--    (Was: any non-deleted user's offer, active or not.)
-- 8) ratings: only the rater, the ratee, and admins. (Was: true for any signed-in user.)
-- 7) analytics_events: inserts require a signed-in session. (Was: anon inserts allowed.)
-- 3) posts and post_comments needed no change: their select policies already filter
--    hidden, blocked pairs and deleted users. Checked, not assumed.

begin;

-- ============ 1) profiles: visitors get display columns only ============
revoke select on public.profiles from anon;
revoke select on public.profiles from public;
grant select on public.profiles to authenticated;
grant select on public.profiles to service_role;
grant select (id, name, bio, city, teach, learn, rating, ratings_count, created_at,
              is_demo, avatar_url, taught_mins, verified, role)
  on public.profiles to anon;

-- anon has no business writing to any of these tables
revoke insert, update, delete, truncate, references, trigger
  on public.profiles, public.offers, public.posts, public.post_comments,
     public.ratings, public.analytics_events
  from anon;

-- ============ 2) offers: active offers, your own, or admin ============
do $$
declare p record;
begin
  for p in select policyname from pg_policies
           where schemaname = 'public' and tablename = 'offers' and cmd = 'SELECT'
  loop
    execute format('drop policy %I on public.offers', p.policyname);
  end loop;
end $$;
create policy offers_select on public.offers for select
  using (is_admin()
         or user_id = auth.uid()
         or (active = true and not is_deleted_user(user_id)));

-- ============ 8) ratings: only the rater, the ratee, and admins ============
do $$
declare p record;
begin
  for p in select policyname from pg_policies
           where schemaname = 'public' and tablename = 'ratings' and cmd = 'SELECT'
  loop
    execute format('drop policy %I on public.ratings', p.policyname);
  end loop;
end $$;
create policy ratings_select on public.ratings for select
  using (rater_id = auth.uid() or ratee_id = auth.uid() or is_admin());

-- ============ 7) analytics_events: no anonymous inserts ============
do $$
declare p record;
begin
  for p in select policyname from pg_policies
           where schemaname = 'public' and tablename = 'analytics_events' and cmd = 'INSERT'
  loop
    execute format('drop policy %I on public.analytics_events', p.policyname);
  end loop;
end $$;
create policy ae_ins on public.analytics_events for insert to authenticated
  with check (auth.uid() is not null);

commit;
