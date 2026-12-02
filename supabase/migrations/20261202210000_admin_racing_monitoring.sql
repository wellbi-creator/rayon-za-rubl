create or replace function public.admin_racing_monitoring_snapshot(
  p_hours integer default 24,
  p_limit integer default 100
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public, internal, pg_temp
as $function$
declare
  v_role text;
  v_hours integer := greatest(1, least(coalesce(p_hours,24), 720));
  v_limit integer := greatest(10, least(coalesce(p_limit,100), 200));
  v_cutoff timestamptz;
  v_summary jsonb;
  v_modes jsonb;
  v_alerts jsonb;
  v_results jsonb;
begin
  v_role := internal.admin_actor_role();
  if coalesce(v_role,'') not in ('owner','admin','moderator') then
    raise exception 'admin_forbidden';
  end if;
  v_cutoff := now() - make_interval(hours => v_hours);

  select jsonb_build_object(
    'races_total', count(*)::bigint,
    'players_total', count(distinct r.user_id)::bigint,
    'rewards_total', coalesce(sum(r.reward),0)::bigint,
    'distance_total_m', coalesce(sum(r.distance_m),0)::bigint,
    'collisions_total', coalesce(sum(r.collisions),0)::bigint,
    'coins_total', coalesce(sum(r.coins_count),0)::bigint,
    'coin_value_total', coalesce(sum(r.coins_value),0)::bigint,
    'successful_time_trials', count(*) filter (where r.mode='time' and r.successful)::bigint,
    'gold_medals', count(*) filter (where r.medal='gold')::bigint,
    'silver_medals', count(*) filter (where r.medal='silver')::bigint,
    'bronze_medals', count(*) filter (where r.medal='bronze')::bigint,
    'active_sessions', (select count(*) from public.player_racing_sessions s where s.started_at >= v_cutoff and s.status in ('active','paused'))::bigint,
    'expired_sessions', (select count(*) from public.player_racing_sessions s where s.started_at >= v_cutoff and s.status='expired')::bigint
  )
  into v_summary
  from public.player_racing_results r
  where r.created_at >= v_cutoff;

  select jsonb_build_object(
    'endless', jsonb_build_object(
      'runs', count(*) filter (where r.mode='endless')::bigint,
      'distance_m', coalesce(sum(r.distance_m) filter (where r.mode='endless'),0)::bigint,
      'rewards', coalesce(sum(r.reward) filter (where r.mode='endless'),0)::bigint
    ),
    'time', jsonb_build_object(
      'runs', count(*) filter (where r.mode='time')::bigint,
      'successful', count(*) filter (where r.mode='time' and r.successful)::bigint,
      'best_elapsed_ms', min(r.elapsed_ms) filter (where r.mode='time' and r.successful),
      'rewards', coalesce(sum(r.reward) filter (where r.mode='time'),0)::bigint
    ),
    'coins', jsonb_build_object(
      'runs', count(*) filter (where r.mode='coins')::bigint,
      'coins', coalesce(sum(r.coins_count) filter (where r.mode='coins'),0)::bigint,
      'coin_value', coalesce(sum(r.coins_value) filter (where r.mode='coins'),0)::bigint,
      'rewards', coalesce(sum(r.reward) filter (where r.mode='coins'),0)::bigint
    )
  )
  into v_modes
  from public.player_racing_results r
  where r.created_at >= v_cutoff;

  select coalesce(jsonb_agg(to_jsonb(a) order by
      case a.severity when 'high' then 1 else 2 end, a.last_at desc), '[]'::jsonb)
  into v_alerts
  from (
    select
      'racing_rapid_completions'::text as code,
      'high'::text as severity,
      r.user_id,
      coalesce(p.display_name,p.username,p.first_name,'Игрок') as player_name,
      'Слишком частые завершения гонок'::text as title,
      format('%s гонок завершено за последние 30 минут',count(*)) as details,
      count(*)::bigint as event_count,
      coalesce(sum(r.reward),0)::bigint as amount,
      max(r.created_at) as last_at
    from public.player_racing_results r
    join public.profiles p on p.id=r.user_id
    where r.created_at >= greatest(v_cutoff,now()-interval '30 minutes')
    group by r.user_id,p.display_name,p.username,p.first_name
    having count(*) >= 8

    union all

    select
      'racing_reward_over_cap','high',r.user_id,
      coalesce(p.display_name,p.username,p.first_name,'Игрок'),
      'Награда выше серверного лимита',
      format('Режим %s: начислено %s ₽',r.mode,r.reward),
      1::bigint,
      r.reward::bigint,
      r.created_at
    from public.player_racing_results r
    join public.profiles p on p.id=r.user_id
    where r.created_at >= v_cutoff
      and ((r.mode='endless' and r.reward>3000)
        or (r.mode='time' and r.reward>7000)
        or (r.mode='coins' and r.reward>5000))

    union all

    select
      'racing_elapsed_too_short','high',r.user_id,
      coalesce(p.display_name,p.username,p.first_name,'Игрок'),
      'Подозрительно короткая гонка',
      format('Режим %s: длительность %s мс (серверный минимум 5000 мс)',r.mode,r.elapsed_ms),
      1::bigint,
      r.reward::bigint,
      r.created_at
    from public.player_racing_results r
    join public.profiles p on p.id=r.user_id
    where r.created_at >= v_cutoff and r.elapsed_ms<5000
  ) a;

  select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc),'[]'::jsonb)
  into v_results
  from (
    select r.id,r.user_id,r.mode,r.difficulty,r.distance_m,r.elapsed_ms,
      r.coins_count,r.coins_value,r.collisions,r.bonuses_count,
      r.successful,r.medal,r.reward,r.created_at,
      coalesce(p.display_name,p.username,p.first_name,'Игрок') as player_name,
      s.car_model_id
    from public.player_racing_results r
    join public.profiles p on p.id=r.user_id
    left join public.player_racing_sessions s on s.id=r.session_id
    where r.created_at >= v_cutoff
    order by r.created_at desc
    limit v_limit
  ) x;

  return jsonb_build_object(
    'summary',coalesce(v_summary,'{}'::jsonb),
    'modes',coalesce(v_modes,'{}'::jsonb),
    'alerts',v_alerts,
    'results',v_results,
    'hours',v_hours,
    'generated_at',now()
  );
end;
$function$;

revoke all on function public.admin_racing_monitoring_snapshot(integer,integer) from public, anon;
grant execute on function public.admin_racing_monitoring_snapshot(integer,integer) to authenticated;

create index if not exists player_racing_results_created_at_idx
  on public.player_racing_results(created_at desc);
create index if not exists player_racing_sessions_started_status_idx
  on public.player_racing_sessions(started_at desc,status);
