-- 0007_welcome_message.sql
-- An automatic welcome message in the bell of every new account, with an optional
-- link that the app draws as a button.
--
-- * public.message_templates holds the text in one editable place, keyed by name.
--   The welcome row is the only one for now; changing the text is one update.
--   link_url / link_label are optional: when link_url is set the app draws a green
--   button with that label instead of showing the address as text.
-- * public.send_template_message(user, key) copies a template into user_messages.
--   It is idempotent: a partial unique index on (user_id, template_key) means the
--   same template can never land twice for the same user, so signing in again,
--   updating the profile, or a second profile insert changes nothing.
-- * A trigger on public.profiles (after insert) sends it, so it happens the moment
--   the account exists, whether or not the app is open. Failures are swallowed on
--   purpose: a welcome message must never block a signup.
-- * admin_send_user_message() takes the same optional link so the owner can send a
--   message with a button by hand later.
-- * Nothing here is reachable by the anon or authenticated role: the table and the
--   functions are revoked from them, and the insert runs as the function owner.

begin;

create table if not exists public.message_templates (
  key text primary key,
  title text,
  body text not null,
  link_url text,
  link_label text,
  updated_at timestamptz not null default now()
);

revoke all on public.message_templates from anon, authenticated;

insert into public.message_templates (key, title, body, link_url, link_label) values (
  'welcome',
  'أهلاً بيك في سلّف مهارة',
  E'أهلاً بيك في سلّف مهارة 🌟\nتابع تحديثات المطور والرد على أسئلتك في قناة الواتساب.',
  'https://whatsapp.com/channel/0029Vb9t7m2F6sn1PC1aOU46',
  'انضم للقناة'
)
on conflict (key) do nothing;

alter table public.user_messages add column if not exists template_key text;
alter table public.user_messages add column if not exists link_url text;
alter table public.user_messages add column if not exists link_label text;

create unique index if not exists user_messages_template_once
  on public.user_messages (user_id, template_key)
  where template_key is not null;

create or replace function public.send_template_message(target uuid, tkey text)
returns uuid
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  t_title text;
  t_body text;
  t_url text;
  t_label text;
  new_id uuid;
begin
  select title, body, link_url, link_label into t_title, t_body, t_url, t_label
    from public.message_templates where key = tkey;
  if not found then
    return null;
  end if;
  insert into public.user_messages (user_id, from_admin, title, body, template_key, link_url, link_label)
    values (target, true, t_title, t_body, tkey, t_url, t_label)
    on conflict do nothing
    returning id into new_id;
  return new_id;
end
$function$;

create or replace function public.welcome_new_profile()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
begin
  begin
    perform public.send_template_message(new.id, 'welcome');
  exception when others then
    null;
  end;
  return new;
end
$function$;

drop trigger if exists profiles_welcome_msg on public.profiles;
create trigger profiles_welcome_msg
  after insert on public.profiles
  for each row execute function public.welcome_new_profile();

-- The owner can send a message with an optional button too.
drop function if exists public.admin_send_user_message(uuid, text, text);
create function public.admin_send_user_message(
  target uuid,
  body text,
  title text default null,
  link_url text default null,
  link_label text default null
) returns uuid
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  new_id uuid;
begin
  if not public.is_admin() then
    raise exception 'not_admin';
  end if;
  if body is null or btrim(body) = '' then
    raise exception 'empty_body';
  end if;
  insert into public.user_messages (user_id, from_admin, title, body, link_url, link_label)
    values (target, true, title, body, nullif(btrim(coalesce(link_url,'')), ''), nullif(btrim(coalesce(link_label,'')), ''))
    returning id into new_id;
  return new_id;
end
$function$;

revoke all on function public.send_template_message(uuid, text) from anon, authenticated;
revoke all on function public.welcome_new_profile() from anon, authenticated;
revoke all on function public.admin_send_user_message(uuid, text, text, text, text) from anon, authenticated;

commit;
