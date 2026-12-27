-- AURA Music - Admin Panel Backend Setup (Only for cyberpatel6001@gmail.com)
-- Paste this entire script into Supabase Dashboard -> SQL Editor -> Click RUN

create extension if not exists pgcrypto with schema extensions;

create or replace function public.admin_list_users()
returns table (
  id uuid,
  email text,
  username text,
  created_at timestamptz,
  last_sign_in_at timestamptz,
  playlist_count int,
  favorite_count int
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
    coalesce(jsonb_array_length(l.favorites), 0)::int as favorite_count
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
grant execute on function public.admin_delete_user(uuid) to authenticated;
