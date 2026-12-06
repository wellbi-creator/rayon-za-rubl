-- One construction boost grants five construction starts.
alter table public.player_unlocks
  add column if not exists uses_remaining integer not null default 5;

update public.player_unlocks
   set uses_remaining = 5
 where kind = 'construction_boost'
   and consumed_at is null
   and uses_remaining <= 0;

create or replace function public.game_bootstrap()
returns jsonb
language plpgsql
security definer
set search_path = public, internal
as $function$
declare u uuid := internal.me(); sb bigint;
begin
  select (value #>> '{}')::bigint into sb from game_config where key = 'start_balance';
  insert into player_state(user_id, balance) values (u, sb) on conflict (user_id) do nothing;
  if found then
    insert into transactions(user_id, kind, amount, counts_as_earned, ref)
      values (u, 'start_balance', sb, false, null);
    perform internal.notify(u, 'message', 'Баба Зина', 'Сосед, у меня опять батарея холодная! Посмотри, пожалуйста.');
  end if;
  insert into player_properties(user_id, property_id) values (u, 'zina') on conflict do nothing;
  insert into player_tools(user_id, tool_id, level)
    values (u, 'hammer', 1), (u, 'screw', 1), (u, 'clean', 1)
    on conflict (user_id, tool_id) do nothing;
  insert into player_streak(user_id) values (u) on conflict do nothing;
  perform internal.lock_player(u);
  perform internal.finish_due(u);
  perform internal.accrue_rent(u);
  perform internal.daily_base(u);
  perform internal.check_rep(u);
  update profiles set last_seen = now() where id = u;
  return jsonb_build_object(
    'server_time', now(),
    'state', (select to_jsonb(s) from player_state s where s.user_id = u),
    'properties', coalesce((select jsonb_agg(property_id) from player_properties where user_id = u), '[]'::jsonb),
    'works', coalesce((select jsonb_agg(jsonb_build_object('work_id', work_id, 'status', status, 'started_at', started_at, 'ends_at', ends_at)) from player_works where user_id = u), '[]'::jsonb),
    'tools', coalesce((select jsonb_object_agg(tool_id, level) from player_tools where user_id = u), '{}'::jsonb),
    'claims', coalesce((select jsonb_agg(jsonb_build_object('task_id', task_id, 'period', period)) from player_task_claims where user_id = u), '[]'::jsonb),
    'rent', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'source', source, 'amount', amount, 'created_at', created_at) order by created_at) from rent_payments where user_id = u and claimed_at is null), '[]'::jsonb),
    'notifications', coalesce((select jsonb_agg(x) from (select id, kind, from_name, body, created_at, read_at from notifications where user_id = u order by created_at desc limit 30) x), '[]'::jsonb),
    'district', coalesce((select jsonb_agg(jsonb_build_object('obj_id', obj_id, 'status', status, 'ends_at', ends_at)) from player_district where user_id = u), '[]'::jsonb),
    'business', coalesce((select jsonb_object_agg(biz_id, level) from player_business where user_id = u), '{}'::jsonb),
    'streak', (select to_jsonb(s) from player_streak s where s.user_id = u),
    'cars', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'model_id', model_id, 'garage_id', garage_id, 'condition', condition, 'status', status)) from player_cars where owner_id = u), '[]'::jsonb),
    'rep', jsonb_build_object('points', internal.rep_points(u), 'level', internal.rep_level(u)),
    'unlocks', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'kind', kind, 'ref', ref, 'source', source, 'uses_remaining', uses_remaining)) from player_unlocks where user_id = u and consumed_at is null and (kind <> 'construction_boost' or uses_remaining > 0)), '[]'::jsonb),
    'equipped_title', (select equipped_title from profiles where id = u),
    'deals', public.car_deals(),
    'daily_base', internal.daily_base(u)
  );
end
$function$;

create or replace function public.start_district(p_obj text)
returns jsonb
language plpgsql
security definer
set search_path = public, internal
as $function$
declare
  u uuid := internal.me();
  d public.cat_district;
  ends timestamptz;
  base_mins integer;
  mins integer;
  boost public.player_unlocks;
  boost_pct integer := 0;
  remaining_after integer := 0;
begin
  perform internal.lock_player(u);
  perform internal.finish_due(u);
  select * into d from public.cat_district where id=p_obj;
  if not found then raise exception 'unknown_object'; end if;
  if exists(select 1 from public.player_district where user_id=u and obj_id=p_obj) then
    raise exception 'already_started';
  end if;
  if internal.rep_level(u)<d.min_level then raise exception 'level_too_low'; end if;
  perform internal.spend(u,d.cost,'district',p_obj,true);
  base_mins := d.minutes;
  select * into boost from public.player_unlocks
    where user_id=u and kind='construction_boost'
      and consumed_at is null and uses_remaining > 0
    order by case ref when 'build_50' then 3 when 'build_25' then 2 when 'build_10' then 1 else 0 end desc, created_at
    limit 1 for update skip locked;
  if found then
    boost_pct := case boost.ref when 'build_50' then 50 when 'build_25' then 25 when 'build_10' then 10 else 0 end;
  end if;
  mins := greatest(1,ceil(base_mins*(100-boost_pct)/100.0)::integer);
  ends := now()+make_interval(mins=>mins);
  insert into public.player_district(user_id,obj_id,status,started_at,ends_at)
    values(u,p_obj,'running',now(),ends);
  if boost.id is not null then
    remaining_after := greatest(0,coalesce(boost.uses_remaining,5)-1);
    update public.player_unlocks
       set uses_remaining = remaining_after,
           consumed_at = case when remaining_after = 0 then now() else null end
     where id = boost.id and consumed_at is null;
  end if;
  return jsonb_build_object(
    'ends_at',ends,
    'base_minutes',base_mins,
    'minutes',mins,
    'boost_percent',boost_pct,
    'boost_uses_remaining',remaining_after
  );
end
$function$;
