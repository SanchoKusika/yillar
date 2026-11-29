-- ============================================
-- YILLAR · 0008 — Allow own-row visibility during room_players upsert + service_role grants
-- ============================================
-- PostgreSQL evaluates SELECT RLS during INSERT ... ON CONFLICT DO UPDATE (upsert)
-- used by joinRoom(). Including `player_id = (select auth.uid())` lets a joining
-- player upsert their own row without exposing other players' rows to non-members.

grant all on public.rooms to service_role;
grant all on public.room_players to service_role;
grant all on public.room_guesses to service_role;

drop policy if exists "room_players: members can read" on public.room_players;
create policy "room_players: members can read"
  on public.room_players for select
  to authenticated, anon
  using (
    player_id = (select auth.uid())
    or private.is_room_member(room_id)
  );
