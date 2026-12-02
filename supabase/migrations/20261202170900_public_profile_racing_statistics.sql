create or replace function public.get_public_player_racing_stats(p_profile_id uuid)
returns jsonb
language plpgsql stable security definer
set search_path = ''
as $function$
declare
  v_user uuid:=auth.uid();
  v_result jsonb;
begin
  if v_user is null then raise exception 'not_authenticated'; end if;
  if p_profile_id is null then raise exception 'profile_not_found'; end if;
  select jsonb_build_object(
    'total_runs',coalesce(s.total_runs,0),
    'total_distance_m',coalesce(s.total_distance_m,0),
    'total_collisions',coalesce(s.total_collisions,0),
    'total_coins',coalesce(s.total_coins,0),
    'total_coin_value',coalesce(s.total_coin_value,0),
    'total_rewards',coalesce(s.total_rewards,0),
    'endless_best_distance',coalesce(s.endless_best_distance,0),
    'coins_best_value',coalesce(s.coins_best_value,0),
    'time_best_ms',s.time_best_ms,
    'time_trials_completed',coalesce(s.time_trials_completed,0)
  ) into v_result
  from public.profiles p
  left join public.player_racing_statistics s on s.user_id=p.id
  where p.id=p_profile_id;
  if v_result is null then raise exception 'profile_not_found'; end if;
  return v_result;
end;
$function$;
revoke all on function public.get_public_player_racing_stats(uuid) from public,anon;
grant execute on function public.get_public_player_racing_stats(uuid) to authenticated;