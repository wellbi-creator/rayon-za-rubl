create or replace function public.get_my_racing_stats()
returns jsonb language plpgsql security definer
set search_path = ''
as $function$
declare
  v_user uuid:=auth.uid();
  v_stats jsonb;
  v_records jsonb;
  v_recent jsonb;
  v_daily_base jsonb;
  v_daily_metrics jsonb;
begin
  if v_user is null then raise exception 'not_authenticated'; end if;
  v_daily_base:=internal.daily_base(v_user);
  v_daily_metrics:=jsonb_build_object(
    'race_distance',internal.metric(v_user,'race_distance'),
    'race_coins',internal.metric(v_user,'race_coins'),
    'race_runs',internal.metric(v_user,'race_runs'),
    'race_time',internal.metric(v_user,'race_time'),
    'race_clean',internal.metric(v_user,'race_clean')
  );
  select to_jsonb(s) into v_stats from public.player_racing_statistics s where s.user_id=v_user;
  select coalesce(jsonb_agg(to_jsonb(r) order by r.mode,r.difficulty),'[]'::jsonb)
    into v_records from public.player_racing_records r where r.user_id=v_user;
  select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc),'[]'::jsonb)
    into v_recent from (
      select mode,difficulty,distance_m,elapsed_ms,coins_count,coins_value,collisions,
        successful,medal,reward,created_at
      from public.player_racing_results where user_id=v_user order by created_at desc limit 20
    ) x;
  return jsonb_build_object(
    'statistics',coalesce(v_stats,'{}'::jsonb),
    'records',v_records,'recent',v_recent,
    'daily_base',coalesce(v_daily_base,'{}'::jsonb),
    'daily_metrics',v_daily_metrics
  );
end;
$function$;