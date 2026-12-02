create or replace function public.get_minigame_status()
returns jsonb language plpgsql security definer
set search_path=public,internal,pg_temp as $$
declare u uuid := internal.me();
begin
  return jsonb_build_object(
    'games',coalesce((select jsonb_object_agg(game_id,last_played) from (
      select game_id,max(completed_at) as last_played from public.player_minigame_runs
      where user_id=u and completed_at is not null group by game_id
    ) s),'{}'::jsonb),
    'games_played',(select count(*) from public.player_minigame_runs where user_id=u and completed_at is not null)
  );
end; $$;
revoke all on function public.get_minigame_status() from public,anon;
grant execute on function public.get_minigame_status() to authenticated;
