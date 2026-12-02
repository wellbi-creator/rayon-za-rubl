-- Starting a different mini-game explicitly abandons any unfinished run.
-- This prevents an interrupted run from locking the player out of all other games.
create or replace function public.start_minigame(p_game_id text)
returns jsonb
language plpgsql
security definer
set search_path = 'public', 'internal', 'pg_temp'
as $function$
declare
  u uuid := internal.me();
  v_last timestamptz;
  v_id uuid;
  v_started timestamptz;
begin
  if p_game_id not in ('wire','leak','trash','del') then
    raise exception 'bad_minigame';
  end if;
  perform internal.lock_player(u);

  -- Any unfinished run is abandoned when the player starts another game.
  -- It is deleted (not completed), so it cannot grant a reward or count as played.
  delete from public.player_minigame_runs
   where user_id = u and completed_at is null;

  select max(completed_at) into v_last
    from public.player_minigame_runs
   where user_id = u and game_id = p_game_id and completed_at is not null;
  if v_last is not null and v_last > now() - interval '3 minutes' then
    raise exception 'minigame_cooldown';
  end if;

  insert into public.player_minigame_runs(user_id,game_id)
  values(u,p_game_id) returning id,started_at into v_id,v_started;

  return jsonb_build_object('session_id',v_id,'game_id',p_game_id,'started_at',v_started);
end;
$function$;

revoke all on function public.start_minigame(text) from public, anon;
grant execute on function public.start_minigame(text) to authenticated;
