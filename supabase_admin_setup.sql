-- AURA Music - Complete Admin Panel Backend Setup (Only for cyberpatel6001@gmail.com)
-- Paste this entire script into Supabase Dashboard -> SQL Editor -> Click RUN

create extension if not exists pgcrypto with schema extensions;

create table if not exists public.app_settings (
  id text primary key,
  announcement text default '',
  updated_at timestamptz default now()
);

grant select on table public.app_settings to authenticated, anon;
alter table public.app_settings enable row level security;

drop policy if exists "Anyone can read app settings" on public.app_settings;
create policy "Anyone can read app settings"
  on public.app_settings
  for select
  to authenticated, anon
  using (true);

insert into public.app_settings (id, announcement)
values ('global', '')
on conflict (id) do nothing;

drop function if exists public.admin_list_users();
create or replace function public.admin_list_users()
returns table (
  id uuid,
  email text,
  username text,
  created_at timestamptz,
  last_sign_in_at timestamptz,
  playlist_count int,
  favorite_count int,
  is_banned boolean
)
language plpgsql
security definer
set search_path = public, auth, extensions
as $$
begin
  if lower(coalesce(auth.jwt() ->> 'email', '')) <> 'cyberpatel6001@gmail.com' then
    raise exception 'Unauthorized: Admin access only';
  end if;

  return query
  select
    u.id,
    u.email::text,
    coalesce(l.username, u.raw_user_meta_data ->> 'username', split_part(u.email::text, '@', 1))::text as username,
    u.created_at,
    u.last_sign_in_at,
    coalesce(jsonb_array_length(l.playlists), 0)::int as playlist_count,
    coalesce(jsonb_array_length(l.favorites), 0)::int as favorite_count,
    (u.banned_until is not null and u.banned_until > now()) as is_banned
  from auth.users u
  left join public.user_library l on l.user_id = u.id
  order by coalesce(u.last_sign_in_at, u.created_at) desc;
end;
$$;

create or replace function public.admin_reset_user_password(
  target_user_id uuid,
  new_password text
)
returns void
language plpgsql
security definer
set search_path = public, auth, extensions
as $$
begin
  if lower(coalesce(auth.jwt() ->> 'email', '')) <> 'cyberpatel6001@gmail.com' then
    raise exception 'Unauthorized: Admin access only';
  end if;

  if length(coalesce(new_password, '')) < 6 then
    raise exception 'Password must be at least 6 characters';
  end if;

  update auth.users
  set
    encrypted_password = extensions.crypt(new_password, extensions.gen_salt('bf')),
    updated_at = now()
  where id = target_user_id;

  if not found then
    raise exception 'User not found';
  end if;
end;
$$;

create or replace function public.admin_set_user_ban(
  target_user_id uuid,
  ban_user boolean
)
returns void
language plpgsql
security definer
set search_path = public, auth, extensions
as $$
declare
  target_email text;
begin
  if lower(coalesce(auth.jwt() ->> 'email', '')) <> 'cyberpatel6001@gmail.com' then
    raise exception 'Unauthorized: Admin access only';
  end if;

  select email::text into target_email from auth.users where id = target_user_id;
  if lower(coalesce(target_email, '')) = 'cyberpatel6001@gmail.com' then
    raise exception 'Cannot block main admin account';
  end if;

  update auth.users
  set
    banned_until = case when ban_user then '2099-12-31T23:59:59Z'::timestamptz else null end,
    updated_at = now()
  where id = target_user_id;
end;
$$;

create or replace function public.admin_create_user(
  new_email text,
  new_password text,
  new_username text
)
returns uuid
language plpgsql
security definer
set search_path = public, auth, extensions
as $$
declare
  new_uid uuid := gen_random_uuid();
  clean_email text := lower(trim(coalesce(new_email, '')));
  clean_name text := trim(coalesce(new_username, ''));
begin
  if lower(coalesce(auth.jwt() ->> 'email', '')) <> 'cyberpatel6001@gmail.com' then
    raise exception 'Unauthorized: Admin access only';
  end if;

  if clean_email = '' or position('@' in clean_email) = 0 then
    raise exception 'Invalid email address';
  end if;

  if length(coalesce(new_password, '')) < 6 then
    raise exception 'Password must be at least 6 characters';
  end if;

  if exists (select 1 from auth.users where lower(email) = clean_email) then
    raise exception 'An account with this email already exists';
  end if;

  if clean_name = '' then
    clean_name := split_part(clean_email, '@', 1);
  end if;

  insert into auth.users (
    instance_id,
    id,
    aud,
    role,
    email,
    encrypted_password,
    email_confirmed_at,
    raw_app_meta_data,
    raw_user_meta_data,
    created_at,
    updated_at,
    confirmation_token,
    email_change,
    email_change_token_new,
    recovery_token
  ) values (
    '00000000-0000-0000-0000-000000000000',
    new_uid,
    'authenticated',
    'authenticated',
    clean_email,
    extensions.crypt(new_password, extensions.gen_salt('bf')),
    now(),
    '{"provider":"email","providers":["email"]}'::jsonb,
    jsonb_build_object('username', clean_name),
    now(),
    now(),
    '',
    '',
    '',
    ''
  );

  insert into auth.identities (
    id,
    user_id,
    provider_id,
    identity_data,
    provider,
    last_sign_in_at,
    created_at,
    updated_at
  ) values (
    gen_random_uuid(),
    new_uid,
    new_uid::text,
    jsonb_build_object('sub', new_uid::text, 'email', clean_email),
    'email',
    now(),
    now(),
    now()
  );

  insert into public.user_library (user_id, username, playlists, favorites)
  values (new_uid, clean_name, '[]'::jsonb, '[]'::jsonb);

  return new_uid;
end;
$$;

create or replace function public.admin_set_announcement(
  msg text
)
returns void
language plpgsql
security definer
set search_path = public, auth, extensions
as $$
begin
  if lower(coalesce(auth.jwt() ->> 'email', '')) <> 'cyberpatel6001@gmail.com' then
    raise exception 'Unauthorized: Admin access only';
  end if;

  insert into public.app_settings (id, announcement, updated_at)
  values ('global', trim(coalesce(msg, '')), now())
  on conflict (id) do update
  set announcement = excluded.announcement, updated_at = excluded.updated_at;
end;
$$;

create or replace function public.admin_delete_user(
  target_user_id uuid
)
returns void
language plpgsql
security definer
set search_path = public, auth, extensions
as $$
declare
  target_email text;
begin
  if lower(coalesce(auth.jwt() ->> 'email', '')) <> 'cyberpatel6001@gmail.com' then
    raise exception 'Unauthorized: Admin access only';
  end if;

  select email::text into target_email from auth.users where id = target_user_id;
  if lower(coalesce(target_email, '')) = 'cyberpatel6001@gmail.com' then
    raise exception 'Cannot delete main admin account';
  end if;

  delete from auth.users where id = target_user_id;
end;
$$;

grant execute on function public.admin_list_users() to authenticated;
grant execute on function public.admin_reset_user_password(uuid, text) to authenticated;
grant execute on function public.admin_set_user_ban(uuid, boolean) to authenticated;
grant execute on function public.admin_create_user(text, text, text) to authenticated;
grant execute on function public.admin_set_announcement(text) to authenticated;
grant execute on function public.admin_delete_user(uuid) to authenticated;
