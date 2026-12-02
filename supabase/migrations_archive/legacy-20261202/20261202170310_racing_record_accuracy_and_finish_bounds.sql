-- Fix racing record flags, bound time-trial simulation to the finish line,
-- and count only successful no-collision runs for the clean-race task.
create or replace function public.finish_race(p_session_id uuid,p_actions jsonb)
returns jsonb
language plpgsql security definer
set search_path = ''
as $function$
declare
  v_user uuid := auth.uid();
  v_session public.player_racing_sessions%rowtype;
  v_track public.racing_tracks%rowtype;
  v_elapsed integer;
  v_total_distance integer;
  v_lane_at integer;
  v_last_lane integer := 1;
  v_last_t integer := 0;
  v_min_shift integer;
  v_action jsonb;
  v_obj jsonb;
  v_normalized jsonb := '[]'::jsonb;
  v_t integer;
  v_new_lane integer;
  v_action_distance integer;
  v_coin_count integer := 0;
  v_coin_value bigint := 0;
  v_collision integer := 0;
  v_bonus_count integer := 0;
  v_reward bigint := 0;
  v_success boolean := false;
  v_medal text;
  v_result jsonb;
  v_old_distance integer;
  v_old_elapsed integer;
  v_old_coins bigint;
  v_new_record boolean := false;
begin
  if v_user is null then raise exception 'not_authenticated'; end if;
  if p_session_id is null then raise exception 'bad_racing_session'; end if;
  if coalesce(jsonb_typeof(p_actions),'')<>'array' or jsonb_array_length(p_actions)>1000 then
    raise exception 'bad_racing_actions';
  end if;
  perform internal.lock_player(v_user);
  select * into v_session from public.player_racing_sessions
    where id=p_session_id and user_id=v_user for update;
  if not found then raise exception 'racing_session_not_found'; end if;
  if v_session.status='finished' then
    return v_session.result || jsonb_build_object('already_finished',true);
  end if;
  if v_session.status<>'active' then raise exception 'racing_session_expired'; end if;
  if now()>v_session.expires_at then
    update public.player_racing_sessions set status='expired',finished_at=now() where id=v_session.id;
    raise exception 'racing_session_expired';
  end if;
  select * into v_track from public.racing_tracks where id=v_session.track_id;
  v_elapsed:=greatest(0,floor(extract(epoch from (now()-v_session.started_at))*1000)::integer);
  if v_elapsed<5000 then raise exception 'racing_too_fast'; end if;
  if v_session.mode='time' then
    v_total_distance:=least(v_track.distance_m,
      floor(internal.race_distance_m(least(v_elapsed,v_track.time_limit_ms),v_session.mode,
      v_session.difficulty,v_session.car_hp,v_session.car_condition))::integer);
  else
    v_total_distance:=floor(internal.race_distance_m(least(v_elapsed,v_track.duration_ms),v_session.mode,
      v_session.difficulty,v_session.car_hp,v_session.car_condition))::integer;
  end if;
  v_min_shift:=case v_session.car_class
    when 'economy' then 220 when 'comfort' then 190 when 'suv' then 210
    when 'business' then 180 when 'sport' then 140 when 'premium' then 165 else 200 end;
  for v_action in
    select value from jsonb_array_elements(p_actions) with ordinality as a(value,ord) order by ord
  loop
    if jsonb_typeof(v_action)<>'object' or not (v_action ? 't') or not (v_action ? 'lane') then
      raise exception 'bad_racing_action';
    end if;
    begin
      v_t:=(v_action->>'t')::integer;
      v_new_lane:=(v_action->>'lane')::integer;
    exception when others then raise exception 'bad_racing_action'; end;
    if v_t<0 or v_t>v_elapsed or v_t<v_last_t or v_new_lane<0 or v_new_lane>3 then
      raise exception 'bad_racing_action';
    end if;
    if abs(v_new_lane-v_last_lane)<>1 or v_t-v_last_t<v_min_shift then
      raise exception 'impossible_racing_control';
    end if;
    v_action_distance:=floor(internal.race_distance_m(v_t,v_session.mode,v_session.difficulty,
      v_session.car_hp,v_session.car_condition))::integer;
    v_normalized:=v_normalized||jsonb_build_array(jsonb_build_object(
      't',v_t,'lane',v_new_lane,'distance_m',v_action_distance
    ));
    v_last_t:=v_t;
    v_last_lane:=v_new_lane;
  end loop;
  for v_obj in
    select value from jsonb_array_elements(v_session.world) as x(value)
    order by (value->>'distance_m')::integer,
      case when value->>'kind' in ('car','truck','bus') then 0 else 1 end
  loop
    if (v_obj->>'distance_m')::integer>v_total_distance then exit; end if;
    v_lane_at:=1;
    for v_action in
      select value from jsonb_array_elements(v_normalized) as a(value)
      order by (value->>'distance_m')::integer,(value->>'t')::integer
    loop
      if (v_action->>'distance_m')::integer<=(v_obj->>'distance_m')::integer then
        v_lane_at:=(v_action->>'lane')::integer;
      else exit;
      end if;
    end loop;
    if v_lane_at=(v_obj->>'lane')::integer then
      if v_obj->>'kind' in ('car','truck','bus') then
        v_collision:=1;
        v_total_distance:=(v_obj->>'distance_m')::integer;
        exit;
      elsif v_obj->>'kind' in ('coin','silver','gold') then
        v_coin_count:=v_coin_count+1;
        v_coin_value:=v_coin_value+coalesce((v_obj->>'value')::bigint,0);
      else
        v_bonus_count:=v_bonus_count+1;
      end if;
    end if;
  end loop;
  if v_session.mode='time' then
    v_success:=v_collision=0 and v_elapsed<=v_track.time_limit_ms and v_total_distance>=v_track.distance_m;
    if v_collision=0 and v_elapsed<v_track.time_limit_ms and v_total_distance<v_track.distance_m then
      raise exception 'racing_not_finished';
    end if;
    if v_success then
      v_medal:=case
        when v_elapsed<=floor(v_track.time_limit_ms*0.72) then 'gold'
        when v_elapsed<=floor(v_track.time_limit_ms*0.88) then 'silver'
        else 'bronze' end;
      v_reward:=least(7000,v_track.base_reward+least(v_coin_value,1000));
    end if;
  elsif v_session.mode='endless' then
    if v_collision=0 and v_elapsed<v_track.duration_ms then raise exception 'racing_not_finished'; end if;
    v_success:=v_total_distance>0;
    v_reward:=least(3000,(floor(v_total_distance/100.0)::bigint*20)+least(v_coin_value,2000));
  else
    if v_collision=0 and v_elapsed<v_track.duration_ms then raise exception 'racing_not_finished'; end if;
    v_success:=true;
    v_reward:=least(5000,v_coin_value);
  end if;
  select best_distance_m,best_elapsed_ms,best_coins_value
    into v_old_distance,v_old_elapsed,v_old_coins
    from public.player_racing_records
    where user_id=v_user and mode=v_session.mode and difficulty=v_session.difficulty;
  if not found then
    v_new_record:=true;
  elsif v_session.mode='endless' then
    v_new_record:=v_total_distance>coalesce(v_old_distance,0);
  elsif v_session.mode='coins' then
    v_new_record:=v_coin_value>coalesce(v_old_coins,0);
  elsif v_session.mode='time' and v_success then
    v_new_record:=v_old_elapsed is null or v_elapsed<v_old_elapsed;
  end if;
  if v_reward>0 then perform internal.credit(v_user,v_reward,'racing',v_session.id::text,true); end if;
  insert into public.player_racing_results(
    session_id,user_id,mode,difficulty,distance_m,elapsed_ms,coins_count,coins_value,
    collisions,bonuses_count,successful,medal,reward
  ) values (
    v_session.id,v_user,v_session.mode,v_session.difficulty,greatest(0,v_total_distance),v_elapsed,
    v_coin_count,v_coin_value,v_collision,v_bonus_count,v_success,v_medal,v_reward
  );
  insert into public.player_racing_records(
    user_id,mode,difficulty,best_distance_m,best_elapsed_ms,best_coins_count,best_coins_value,best_reward,best_medal,updated_at
  ) values (
    v_user,v_session.mode,v_session.difficulty,greatest(0,v_total_distance),
    case when v_session.mode='time' and v_success then v_elapsed else null end,
    v_coin_count,v_coin_value,v_reward,v_medal,now()
  )
  on conflict(user_id,mode,difficulty) do update set
    best_distance_m=greatest(public.player_racing_records.best_distance_m,excluded.best_distance_m),
    best_elapsed_ms=case
      when excluded.best_elapsed_ms is null then public.player_racing_records.best_elapsed_ms
      when public.player_racing_records.best_elapsed_ms is null then excluded.best_elapsed_ms
      else least(public.player_racing_records.best_elapsed_ms,excluded.best_elapsed_ms) end,
    best_coins_count=greatest(public.player_racing_records.best_coins_count,excluded.best_coins_count),
    best_coins_value=greatest(public.player_racing_records.best_coins_value,excluded.best_coins_value),
    best_reward=greatest(public.player_racing_records.best_reward,excluded.best_reward),
    best_medal=case
      when excluded.best_medal='gold' then 'gold'
      when excluded.best_medal='silver' and public.player_racing_records.best_medal is distinct from 'gold' then 'silver'
      when public.player_racing_records.best_medal is null then excluded.best_medal
      else public.player_racing_records.best_medal end,
    updated_at=now();
  insert into public.player_racing_statistics(user_id) values(v_user) on conflict(user_id) do nothing;
  update public.player_racing_statistics set
    endless_best_distance=case when v_session.mode='endless' then greatest(endless_best_distance,v_total_distance) else endless_best_distance end,
    endless_best_coin_value=case when v_session.mode='endless' then greatest(endless_best_coin_value,v_coin_value) else endless_best_coin_value end,
    coins_best_value=case when v_session.mode='coins' then greatest(coins_best_value,v_coin_value) else coins_best_value end,
    time_best_ms=case when v_session.mode='time' and v_success then least(coalesce(time_best_ms,v_elapsed),v_elapsed) else time_best_ms end,
    time_trials_completed=time_trials_completed+case when v_session.mode='time' and v_success then 1 else 0 end,
    total_runs=total_runs+1,total_distance_m=total_distance_m+greatest(0,v_total_distance),
    total_collisions=total_collisions+v_collision,total_coins=total_coins+v_coin_count,
    total_coin_value=total_coin_value+v_coin_value,total_rewards=total_rewards+v_reward,updated_at=now()
  where user_id=v_user;
  v_result:=jsonb_build_object(
    'session_id',v_session.id,'mode',v_session.mode,'difficulty',v_session.difficulty,
    'distance_m',greatest(0,v_total_distance),'elapsed_ms',v_elapsed,
    'coins_count',v_coin_count,'coins_value',v_coin_value,'collisions',v_collision,
    'bonuses_count',v_bonus_count,'successful',v_success,'medal',v_medal,
    'reward',v_reward,'new_record',v_new_record,'finished_at',now()
  );
  update public.player_racing_sessions
    set status='finished',finished_at=now(),reward=v_reward,result=v_result
    where id=v_session.id;
  return v_result;
end;
$function$;

create or replace function internal.metric(p_user uuid,k text)
returns bigint language plpgsql stable set search_path = ''
as $function$
begin
  if k like 'w:%' then
    return (select count(*) from public.player_works where user_id=p_user and status='done' and work_id=substr(k,3));
  end if;
  return case k
    when 'done' then (select count(*) from public.player_works where user_id=p_user and status='done')::bigint
    when 'sp' then (select materials_spent from public.player_state where user_id=p_user)
    when 'tb' then (select tool_purchases from public.player_state where user_id=p_user)::bigint
    when 'tk' then (select talks from public.player_state where user_id=p_user)::bigint
    when 'lvl' then (select xp/100+1 from public.player_state where user_id=p_user)
    when 'houses' then (select count(*) from public.player_properties pp join public.cat_properties c on c.id=pp.property_id where pp.user_id=p_user and c.kind='house' and not c.is_story)::bigint
    when 'gar' then (select count(*) from public.player_properties pp join public.cat_properties c on c.id=pp.property_id where pp.user_id=p_user and c.kind='garage')::bigint
    when 'rest' then (select count(*) from public.player_properties pp join public.cat_properties c on c.id=pp.property_id where pp.user_id=p_user and c.kind='house' and internal.prog(p_user,c.id)>=100)::bigint
    when 'mg' then (select count(*) from public.player_minigame_runs where user_id=p_user and completed_at is not null)::bigint
    when 'evc' then (select events_solved from public.player_state where user_id=p_user)::bigint
    when 'race_runs' then (select count(*) from public.player_racing_results where user_id=p_user)::bigint
    when 'race_distance' then (select coalesce(sum(distance_m),0) from public.player_racing_results where user_id=p_user)::bigint
    when 'race_coins' then (select coalesce(sum(coins_count),0) from public.player_racing_results where user_id=p_user)::bigint
    when 'race_time' then (select count(*) from public.player_racing_results where user_id=p_user and mode='time' and successful)::bigint
    when 'race_clean' then (select count(*) from public.player_racing_results where user_id=p_user and collisions=0 and successful)::bigint
    else null
  end;
end;
$function$;
