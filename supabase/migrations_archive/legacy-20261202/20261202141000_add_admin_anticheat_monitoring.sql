create or replace function public.admin_anticheat_snapshot(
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
  v_alerts jsonb;
  v_runs jsonb;
  v_earnings jsonb;
  v_summary jsonb;
  v_hours integer := greatest(1, least(coalesce(p_hours,24), 720));
  v_limit integer := greatest(10, least(coalesce(p_limit,100), 200));
begin
  v_role := internal.admin_actor_role();
  if v_role not in ('owner','admin','moderator') then
    raise exception 'admin_forbidden';
  end if;

  select coalesce(jsonb_agg(to_jsonb(a) order by
      case a.severity when 'high' then 1 when 'medium' then 2 else 3 end,
      a.last_at desc), '[]'::jsonb)
  into v_alerts
  from (
    select
      'minigame_perfect_burst'::text as code,
      'high'::text as severity,
      r.user_id,
      coalesce(p.display_name,p.username,p.first_name,'Игрок') as player_name,
      'Много идеальных результатов'::text as title,
      format('Идеальных результатов (100/100): %s за последние 30 минут', count(*) filter (where r.score=100)) as details,
      count(*) filter (where r.score=100)::bigint as event_count,
      coalesce(sum(r.reward) filter (where r.score=100),0)::bigint as amount,
      max(r.completed_at) as last_at
    from public.player_minigame_runs r
    join public.profiles p on p.id=r.user_id
    where r.completed_at >= now()-interval '30 minutes'
    group by r.user_id,p.display_name,p.username,p.first_name
    having count(*) filter (where r.score=100) >= 4

    union all

    select
      'minigame_rapid_sessions','high',r.user_id,
      coalesce(p.display_name,p.username,p.first_name,'Игрок'),
      'Слишком частые мини-игры',
      format('Завершено %s мини-игр за последние 10 минут',count(*)),
      count(*)::bigint,
      coalesce(sum(r.reward),0)::bigint,
      max(r.completed_at)
    from public.player_minigame_runs r
    join public.profiles p on p.id=r.user_id
    where r.completed_at >= now()-interval '10 minutes'
    group by r.user_id,p.display_name,p.username,p.first_name
    having count(*) >= 6

    union all

    select
      'minigame_reward_mismatch','high',r.user_id,
      coalesce(p.display_name,p.username,p.first_name,'Игрок'),
      'Несоответствие награды результату',
      format('Игра %s: результат %s/100, выплата %s ₽',r.game_id,r.score,r.reward),
      1::bigint,
      r.reward::bigint,
      r.completed_at
    from public.player_minigame_runs r
    join public.profiles p on p.id=r.user_id
    where r.completed_at >= now()-make_interval(hours => v_hours)
      and r.reward is distinct from
        (case when r.score=100 then 3000 when r.score>=50 then 2000 when r.score>=25 then 1000 else 0 end)::bigint

    union all

    select
      'minigame_over_cap','high',r.user_id,
      coalesce(p.display_name,p.username,p.first_name,'Игрок'),
      'Награда выше лимита',
      format('Выплата за мини-игру: %s ₽',r.reward),
      1::bigint,
      r.reward::bigint,
      r.completed_at
    from public.player_minigame_runs r
    join public.profiles p on p.id=r.user_id
    where r.completed_at >= now()-make_interval(hours => v_hours)
      and r.reward > 3000

    union all

    select
      'earning_burst','medium',t.user_id,
      coalesce(p.display_name,p.username,p.first_name,'Игрок'),
      'Резкий рост начислений',
      format('%s начислений на сумму %s ₽ за последние 10 минут',count(*),sum(t.amount)),
      count(*)::bigint,
      sum(t.amount)::bigint,
      max(t.created_at)
    from public.transactions t
    join public.profiles p on p.id=t.user_id
    where t.created_at >= now()-interval '10 minutes'
      and t.amount > 0 and t.counts_as_earned is true
    group by t.user_id,p.display_name,p.username,p.first_name
    having sum(t.amount) >= 150000 or count(*) >= 8
  ) a;

  select coalesce(jsonb_agg(to_jsonb(x) order by x.completed_at desc),'[]'::jsonb)
  into v_runs
  from (
    select r.id,r.user_id,r.game_id,r.score,r.reward,r.started_at,r.completed_at,
      greatest(0,round(extract(epoch from (r.completed_at-r.started_at))))::integer as duration_seconds,
      coalesce(p.display_name,p.username,p.first_name,'Игрок') as player_name
    from public.player_minigame_runs r
    join public.profiles p on p.id=r.user_id
    where r.completed_at >= now()-make_interval(hours => v_hours)
    order by r.completed_at desc
    limit v_limit
  ) x;

  select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc),'[]'::jsonb)
  into v_earnings
  from (
    select t.id,t.user_id,t.kind,t.amount,t.ref,t.created_at,
      coalesce(p.display_name,p.username,p.first_name,'Игрок') as player_name
    from public.transactions t
    join public.profiles p on p.id=t.user_id
    where t.created_at >= now()-make_interval(hours => v_hours)
      and t.amount > 0 and t.counts_as_earned is true
    order by t.created_at desc
    limit v_limit
  ) x;

  select jsonb_build_object(
    'hours',v_hours,
    'minigame_runs',(select count(*) from public.player_minigame_runs where completed_at >= now()-make_interval(hours => v_hours)),
    'perfect_runs',(select count(*) from public.player_minigame_runs where completed_at >= now()-make_interval(hours => v_hours) and score=100),
    'earned_total',(select coalesce(sum(amount),0) from public.transactions where created_at >= now()-make_interval(hours => v_hours) and amount>0 and counts_as_earned is true),
    'earning_transactions',(select count(*) from public.transactions where created_at >= now()-make_interval(hours => v_hours) and amount>0 and counts_as_earned is true),
    'alerts',jsonb_array_length(v_alerts)
  ) into v_summary;

  return jsonb_build_object(
    'summary',v_summary,
    'alerts',v_alerts,
    'minigame_runs',v_runs,
    'earnings',v_earnings,
    'generated_at',now()
  );
end;
$function$;

revoke all on function public.admin_anticheat_snapshot(integer,integer) from public, anon;
grant execute on function public.admin_anticheat_snapshot(integer,integer) to authenticated;
