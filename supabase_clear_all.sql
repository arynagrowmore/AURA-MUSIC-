-- AURA Music - Delete ALL Accounts & Clear Entire Database
-- Paste in Supabase Dashboard -> SQL Editor -> Click RUN

delete from public.user_library;
delete from auth.users;
