-- AURA Music - Complete Supabase Setup & Sync Fix
-- Paste this entire script into Supabase SQL Editor and click RUN

create table if not exists public.user_library (
  user_id uuid primary key references auth.users(id) on delete cascade,
  username text default 'Aryan Patel',
  playlists jsonb default '[]'::jsonb,
  favorites jsonb default '[]'::jsonb,
  updated_at timestamptz default now()
);

-- Grant schema & table permissions to logged-in users
grant usage on schema public to authenticated;
grant select, insert, update, delete on table public.user_library to authenticated;

-- Enable Row Level Security (RLS)
alter table public.user_library enable row level security;

-- Recreate clean policy
drop policy if exists "Users can manage own library" on public.user_library;
create policy "Users can manage own library"
  on public.user_library
  for all
  to authenticated
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);
