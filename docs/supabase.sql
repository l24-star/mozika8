-- MOZIKA 8 - Supabase schema (v1)
-- Run this in: Supabase Dashboard -> SQL Editor -> New query -> Run
--
-- One row per user holds the whole synced library (favorites, playlists,
-- history, prefs). Audio files never leave the device.

create table if not exists public.mozika8_state (
  user_id     uuid primary key references auth.users (id) on delete cascade,
  data        jsonb not null default '{}'::jsonb,
  updated_at  bigint not null default 0
);

alter table public.mozika8_state enable row level security;

drop policy if exists "mozika read own"   on public.mozika8_state;
drop policy if exists "mozika insert own" on public.mozika8_state;
drop policy if exists "mozika update own" on public.mozika8_state;
drop policy if exists "mozika delete own" on public.mozika8_state;

create policy "mozika read own"
  on public.mozika8_state for select
  using (auth.uid() = user_id);

create policy "mozika insert own"
  on public.mozika8_state for insert
  with check (auth.uid() = user_id);

create policy "mozika update own"
  on public.mozika8_state for update
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

create policy "mozika delete own"
  on public.mozika8_state for delete
  using (auth.uid() = user_id);

grant select, insert, update, delete on public.mozika8_state to authenticated;
