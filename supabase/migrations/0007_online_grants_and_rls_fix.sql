-- ============================================
-- YILLAR · 0007 — Explicit grants and recursion-free RLS for online rooms
-- ============================================
-- 0003_grants.sql only granted access on tracks/profiles/games tables;
-- Supabase projects created under the post-May 2026 default require explicit
-- grants on rooms, room_players, and room_guesses too.
--
-- Also fixes 0006_rls_members_only.sql self-referencing SELECT policy on
-- room_players (which triggers Postgres error 42P17 infinite recursion) by
-- moving the membership lookup into a SECURITY DEFINER helper in `private`,
-- and adds UPDATE/DELETE policies for room_guesses upserts and room resets.

grant select, insert, update, delete on public.rooms to authenticated;
grant select on public.rooms to anon;

grant select, insert, update, delete on public.room_players to authenticated;
grant select on public.room_players to anon;

grant select, insert, update, delete on public.room_guesses to authenticated;
grant select on public.room_guesses to anon;

create schema if not exists private;
revoke all on schema private from public, anon, authenticated;
grant usage on schema private to anon, authenticated;

create or replace function private.is_room_member(p_room_id uuid)
returns boolean
language sql
security definer
stable
set search_path = ''
as $$
  select (select auth.uid()) is not null and exists (
    select 1
    from public.room_players rp
    where rp.room_id = p_room_id
      and rp.player_id = (select auth.uid())
  );
$$;

drop policy if exists "room_players: members can read" on public.room_players;
create policy "room_players: members can read"
  on public.room_players for select
  to authenticated, anon
  using (private.is_room_member(room_id));

drop policy if exists "room_guesses: room members can read" on public.room_guesses;
create policy "room_guesses: room members can read"
  on public.room_guesses for select
  to authenticated, anon
  using (private.is_room_member(room_id));

drop policy if exists "room_guesses: auth can insert own" on public.room_guesses;
create policy "room_guesses: auth can insert own"
  on public.room_guesses for insert
  to authenticated
  with check (
    player_id = (select auth.uid())
    and private.is_room_member(room_id)
  );

drop policy if exists "room_guesses: auth can update own" on public.room_guesses;
create policy "room_guesses: auth can update own"
  on public.room_guesses for update
  to authenticated
  using (player_id = (select auth.uid()) and private.is_room_member(room_id))
  with check (player_id = (select auth.uid()) and private.is_room_member(room_id));

drop policy if exists "room_guesses: host can delete" on public.room_guesses;
create policy "room_guesses: host can delete"
  on public.room_guesses for delete
  to authenticated
  using (
    exists (
      select 1 from public.rooms r
      where r.id = room_guesses.room_id and r.host_id = (select auth.uid())
    )
  );
