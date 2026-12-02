-- Server-authoritative racing foundation for Район за рубль.
create table if not exists public.racing_tracks (
  id text primary key,
  mode text not null check (mode in ('endless','time','coins')),
  difficulty text not null,
  distance_m integer not null check (distance_m > 0),
  duration_ms integer not null check (duration_ms > 0),
  time_limit_ms integer,
  base_reward bigint not null default 0 check (base_reward >= 0),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  unique(mode,difficulty),
  check ((mode='time' and time_limit_ms is not null and time_limit_ms > 0) or (mode<>'time' and time_limit_ms is null))
);
insert into public.racing_tracks(id,mode,difficulty,distance_m,duration_ms,time_limit_ms,base_reward)
values
 ('endless_normal','endless','normal',8000,180000,null,0),
 ('coins_normal','coins','normal',5000,90000,null,0),
 ('time_easy','time','easy',1200,55000,55000,1500),
 ('time_medium','time','medium',1600,60000,60000,2500),
 ('time_hard','time','hard',2200,65000,65000,4000),
 ('time_expert','time','expert',2800,70000,70000,5500)
on conflict (id) do update set
 mode=excluded.mode,difficulty=excluded.difficulty,distance_m=excluded.distance_m,
 duration_ms=excluded.duration_ms,time_limit_ms=excluded.time_limit_ms,
 base_reward=excluded.base_reward,is_active=true;

create table if not exists public.player_racing_sessions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  mode text not null check (mode in ('endless','time','coins')),
  difficulty text not null,
  track_id text not null references public.racing_tracks(id),
  car_id uuid references public.player_cars(id) on delete set null,
  car_model_id text not null,
  car_class text not null,
  car_hp integer not null check (car_hp > 0),
  car_condition integer not null check (car_condition between 0 and 100),
  world jsonb not null default '[]'::jsonb check (jsonb_typeof(world)='array'),
  started_at timestamptz not null default now(),
  expires_at timestamptz not null,
  status text not null default 'active' check (status in ('active','finished','expired')),
  result jsonb not null default '{}'::jsonb,
  reward bigint not null default 0 check (reward >= 0),
  finished_at timestamptz
);
create index if not exists player_racing_sessions_user_mode_finished_idx
  on public.player_racing_sessions(user_id,mode,finished_at desc);
create unique index if not exists player_racing_sessions_one_active_idx
  on public.player_racing_sessions(user_id) where status='active';

create table if not exists public.player_racing_results (
  id uuid primary key default gen_random_uuid(),
  session_id uuid not null unique references public.player_racing_sessions(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  mode text not null check (mode in ('endless','time','coins')),
  difficulty text not null,
  distance_m integer not null default 0 check (distance_m >= 0),
  elapsed_ms integer not null default 0 check (elapsed_ms >= 0),
  coins_count integer not null default 0 check (coins_count >= 0),
  coins_value bigint not null default 0 check (coins_value >= 0),
  collisions integer not null default 0 check (collisions >= 0),
  bonuses_count integer not null default 0 check (bonuses_count >= 0),
  successful boolean not null default false,
  medal text check (medal in ('bronze','silver','gold') or medal is null),
  reward bigint not null default 0 check (reward >= 0),
  created_at timestamptz not null default now()
);
create index if not exists player_racing_results_user_created_idx
  on public.player_racing_results(user_id,created_at desc);
create index if not exists player_racing_results_mode_distance_idx
  on public.player_racing_results(mode,distance_m desc);
create index if not exists player_racing_results_time_idx
  on public.player_racing_results(mode,successful,elapsed_ms);

create table if not exists public.player_racing_records (
  user_id uuid not null references auth.users(id) on delete cascade,
  mode text not null check (mode in ('endless','time','coins')),
  difficulty text not null,
  best_distance_m integer not null default 0,
  best_elapsed_ms integer,
  best_coins_count integer not null default 0,
  best_coins_value bigint not null default 0,
  best_reward bigint not null default 0,
  best_medal text check (best_medal in ('bronze','silver','gold') or best_medal is null),
  updated_at timestamptz not null default now(),
  primary key(user_id,mode,difficulty)
);
create index if not exists player_racing_records_endless_idx
  on public.player_racing_records(best_distance_m desc) where mode='endless';
create index if not exists player_racing_records_coins_idx
  on public.player_racing_records(best_coins_value desc) where mode='coins';
create index if not exists player_racing_records_time_idx
  on public.player_racing_records(best_elapsed_ms asc) where mode='time' and best_elapsed_ms is not null;

create table if not exists public.player_racing_statistics (
  user_id uuid primary key references auth.users(id) on delete cascade,
  endless_best_distance integer not null default 0,
  endless_best_coin_value bigint not null default 0,
  coins_best_value bigint not null default 0,
  time_best_ms integer,
  time_trials_completed integer not null default 0,
  total_runs bigint not null default 0,
  total_distance_m bigint not null default 0,
  total_collisions bigint not null default 0,
  total_coins bigint not null default 0,
  total_coin_value bigint not null default 0,
  total_rewards bigint not null default 0,
  updated_at timestamptz not null default now()
);

alter table public.racing_tracks enable row level security;
alter table public.player_racing_sessions enable row level security;
alter table public.player_racing_results enable row level security;
alter table public.player_racing_records enable row level security;
alter table public.player_racing_statistics enable row level security;

drop policy if exists racing_tracks_read_active on public.racing_tracks;
create policy racing_tracks_read_active on public.racing_tracks
  for select to authenticated using (is_active);
drop policy if exists racing_results_read_own on public.player_racing_results;
create policy racing_results_read_own on public.player_racing_results
  for select to authenticated using (user_id=(select auth.uid()));
drop policy if exists racing_records_read_own on public.player_racing_records;
create policy racing_records_read_own on public.player_racing_records
  for select to authenticated using (user_id=(select auth.uid()));
drop policy if exists racing_statistics_read_own on public.player_racing_statistics;
create policy racing_statistics_read_own on public.player_racing_statistics
  for select to authenticated using (user_id=(select auth.uid()));

revoke all on public.player_racing_sessions,public.player_racing_results,public.player_racing_records,public.player_racing_statistics from anon,authenticated;
grant select on public.player_racing_results,public.player_racing_records,public.player_racing_statistics to authenticated;
revoke all on public.racing_tracks from anon,authenticated;
grant select on public.racing_tracks to authenticated;

create or replace function internal.race_distance_m(
  p_elapsed_ms integer,p_mode text,p_difficulty text,p_car_hp integer,p_condition integer
) returns numeric
language plpgsql immutable
set search_path = ''
as $function$
declare
  v_sec numeric := greatest(0,p_elapsed_ms)::numeric/1000.0;
  v_hp_factor numeric := 0.9 + least(500,greatest(50,p_car_hp))::numeric/1000.0;
  v_condition_factor numeric := 0.75 + least(100,greatest(0,p_condition))::numeric*0.0025;
  v_speed numeric;
begin
  if p_mode='time' then
    v_speed := case p_difficulty
      when 'easy' then 30 when 'medium' then 34 when 'hard' then 38 when 'expert' then 42 else 30 end;
    return v_sec*v_speed*v_hp_factor*v_condition_factor;
  end if;
  return (
    v_sec*(22.0 + least(500,greatest(50,p_car_hp))::numeric/100.0)
    + 0.09*power(least(v_sec,60),2)
    + greatest(v_sec-60,0)*10.8
  )*v_condition_factor;
end;
$function$;

create or replace function internal.race_build_world(p_seed integer,p_max_distance integer)
returns jsonb language plpgsql immutable
set search_path = ''
as $function$
declare v_world jsonb;
begin
  with rows as (
    select g.i,
      mod((p_seed::bigint*48271 + g.i::bigint*69621),4)::integer as obstacle_lane,
      mod((p_seed::bigint*69621 + g.i::bigint*31337),3)::integer as obstacle_kind,
      mod((p_seed::bigint*31337 + g.i::bigint*7919),3)::integer as coin_offset,
      mod((p_seed::bigint*7919 + g.i::bigint*104729),12)::integer as coin_kind
    from generate_series(1,greatest(1,ceil(greatest(80,p_max_distance)::numeric/80)::integer)) g(i)
  ), objects as (
    select jsonb_build_object(
      'distance_m',i*80,'lane',obstacle_lane,
      'kind',case obstacle_kind when 0 then 'car' when 1 then 'truck' else 'bus' end,
      'value',0
    ) as obj, i*80 as dist, 0 as ord from rows
    union all
    select jsonb_build_object(
      'distance_m',i*80,'lane',mod(obstacle_lane+1+coin_offset,4),
      'kind',case when coin_kind=0 then 'gold' when coin_kind between 1 and 3 then 'silver' else 'coin' end,
      'value',case when coin_kind=0 then 1000 when coin_kind between 1 and 3 then 500 else 100 end
    ), i*80, 1 from rows
  )
  select coalesce(jsonb_agg(obj order by dist,ord),'[]'::jsonb) into v_world from objects;
  return v_world;
end;
$function$;

create or replace function public.start_race(p_mode text,p_difficulty text,p_car_id uuid)
returns jsonb
language plpgsql security definer
set search_path = ''
as $function$
declare
  v_user uuid := auth.uid();
  v_difficulty text := coalesce(nullif(p_difficulty,''),'normal');
  v_track public.racing_tracks%rowtype;
  v_car record;
  v_active uuid;
  v_last timestamptz;
  v_id uuid;
  v_seed integer;
  v_world jsonb;
  v_max_distance integer;
  v_expiry timestamptz;
begin
  if v_user is null then raise exception 'not_authenticated'; end if;
  if p_mode not in ('endless','time','coins') then raise exception 'bad_racing_mode'; end if;
  if p_mode<>'time' then v_difficulty:='normal';
  elsif v_difficulty not in ('easy','medium','hard','expert') then raise exception 'bad_racing_difficulty'; end if;
  perform internal.lock_player(v_user);
  update public.player_racing_sessions
    set status='expired',finished_at=now(),result=jsonb_build_object('status','expired','reward',0)
    where user_id=v_user and status='active' and expires_at<=now();
  select id into v_active from public.player_racing_sessions
    where user_id=v_user and status='active' limit 1 for update;
  if v_active is not null then raise exception 'racing_in_progress'; end if;
  select max(finished_at) into v_last from public.player_racing_sessions
    where user_id=v_user and mode=p_mode and status='finished';
  if v_last is not null and v_last>now()-interval '120 seconds' then raise exception 'racing_cooldown'; end if;
  select * into v_track from public.racing_tracks
    where mode=p_mode and difficulty=v_difficulty and is_active;
  if not found then raise exception 'racing_track_unavailable'; end if;
  select pc.id,pc.model_id,pc.condition,pc.status,cc.class,cc.hp,cc.name
    into v_car
    from public.player_cars pc
    join public.cat_cars cc on cc.id=pc.model_id
    where pc.id=p_car_id and pc.owner_id=v_user and pc.status='parked';
  if not found then raise exception 'racing_car_not_owned'; end if;
  if v_car.condition<=0 then raise exception 'racing_car_broken'; end if;
  v_seed:=floor(random()*2147483646)::integer+1;
  v_max_distance:=case when p_mode='endless' then 8000 when p_mode='coins' then 5000 else v_track.distance_m+400 end;
  v_world:=internal.race_build_world(v_seed,v_max_distance);
  v_expiry:=now()+make_interval(secs=>ceil(v_track.duration_ms::numeric/1000)::integer+30);
  insert into public.player_racing_sessions(
    user_id,mode,difficulty,track_id,car_id,car_model_id,car_class,car_hp,car_condition,world,expires_at
  ) values (
    v_user,p_mode,v_difficulty,v_track.id,v_car.id,v_car.model_id,v_car.class,v_car.hp,v_car.condition,v_world,v_expiry
  ) returning id into v_id;
  return jsonb_build_object(
    'session_id',v_id,'mode',p_mode,'difficulty',v_difficulty,
    'started_at',now(),'server_time',now(),'duration_ms',v_track.duration_ms,
    'time_limit_ms',v_track.time_limit_ms,'distance_m',v_track.distance_m,
    'base_reward',v_track.base_reward,'initial_lane',1,
    'car',jsonb_build_object('id',v_car.id,'model_id',v_car.model_id,'name',v_car.name,
      'class',v_car.class,'hp',v_car.hp,'condition',v_car.condition),
    'objects',v_world
  );
end;
$function$;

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
  v_target integer;
  v_max_duration integer;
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
    'reward',v_reward,'new_record',true,'finished_at',now()
  );
  update public.player_racing_sessions
    set status='finished',finished_at=now(),reward=v_reward,result=v_result
    where id=v_session.id;
  return v_result;
end;
$function$;

create or replace function public.get_my_racing_stats()
returns jsonb language plpgsql security definer
set search_path = ''
as $function$
declare v_user uuid:=auth.uid(); v_stats jsonb; v_records jsonb; v_recent jsonb;
begin
  if v_user is null then raise exception 'not_authenticated'; end if;
  select to_jsonb(s) into v_stats from public.player_racing_statistics s where s.user_id=v_user;
  select coalesce(jsonb_agg(to_jsonb(r) order by r.mode,r.difficulty),'[]'::jsonb)
    into v_records from public.player_racing_records r where r.user_id=v_user;
  select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc),'[]'::jsonb)
    into v_recent from (
      select mode,difficulty,distance_m,elapsed_ms,coins_count,coins_value,collisions,
        successful,medal,reward,created_at
      from public.player_racing_results where user_id=v_user order by created_at desc limit 20
    ) x;
  return jsonb_build_object('statistics',coalesce(v_stats,'{}'::jsonb),'records',v_records,'recent',v_recent);
end;
$function$;

create or replace function public.get_racing_leaderboard(p_metric text,p_limit integer default 20)
returns jsonb language plpgsql security definer
set search_path = ''
as $function$
declare v_user uuid:=auth.uid(); v_rows jsonb;
begin
  if v_user is null then raise exception 'not_authenticated'; end if;
  if p_metric not in ('distance','time','coins') then raise exception 'bad_racing_metric'; end if;
  if p_metric='distance' then
    select coalesce(jsonb_agg(jsonb_build_object('rank',q.rn,'user_id',q.user_id,'display_name',q.display_name,'value',q.value) order by q.rn),'[]'::jsonb) into v_rows
    from (
      select row_number() over(order by r.best_distance_m desc,r.updated_at asc) rn,
        r.user_id,coalesce(nullif(p.display_name,''),nullif(p.username,''),nullif(p.first_name,''),'Игрок') display_name,
        r.best_distance_m value
      from public.player_racing_records r join public.profiles p on p.id=r.user_id
      where r.mode='endless' and r.best_distance_m>0
      order by r.best_distance_m desc,r.updated_at asc limit greatest(1,least(100,coalesce(p_limit,20)))
    ) q;
  elsif p_metric='coins' then
    select coalesce(jsonb_agg(jsonb_build_object('rank',q.rn,'user_id',q.user_id,'display_name',q.display_name,'value',q.value) order by q.rn),'[]'::jsonb) into v_rows
    from (
      select row_number() over(order by r.best_coins_value desc,r.updated_at asc) rn,
        r.user_id,coalesce(nullif(p.display_name,''),nullif(p.username,''),nullif(p.first_name,''),'Игрок') display_name,
        r.best_coins_value value
      from public.player_racing_records r join public.profiles p on p.id=r.user_id
      where r.mode='coins' and r.best_coins_value>0
      order by r.best_coins_value desc,r.updated_at asc limit greatest(1,least(100,coalesce(p_limit,20)))
    ) q;
  else
    select coalesce(jsonb_agg(jsonb_build_object('rank',q.rn,'user_id',q.user_id,'display_name',q.display_name,'value',q.value) order by q.rn),'[]'::jsonb) into v_rows
    from (
      select row_number() over(order by r.best_elapsed_ms asc,r.updated_at asc) rn,
        r.user_id,coalesce(nullif(p.display_name,''),nullif(p.username,''),nullif(p.first_name,''),'Игрок') display_name,
        r.best_elapsed_ms value
      from public.player_racing_records r join public.profiles p on p.id=r.user_id
      where r.mode='time' and r.best_elapsed_ms is not null
      order by r.best_elapsed_ms asc,r.updated_at asc limit greatest(1,least(100,coalesce(p_limit,20)))
    ) q;
  end if;
  return jsonb_build_object('metric',p_metric,'entries',v_rows);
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

create or replace function internal.daily_base(p_user uuid)
returns jsonb language plpgsql set search_path = ''
as $function$
declare d date := (now() at time zone 'utc')::date; b jsonb; extra jsonb;
begin
  select base into b from public.player_daily where user_id=p_user and day=d;
  if b is null then
    b:=jsonb_build_object(
      'done',internal.metric(p_user,'done'),'sp',internal.metric(p_user,'sp'),
      'tb',internal.metric(p_user,'tb'),'tk',internal.metric(p_user,'tk'),'mg',internal.metric(p_user,'mg'),
      'race_distance',internal.metric(p_user,'race_distance'),'race_coins',internal.metric(p_user,'race_coins'),
      'race_runs',internal.metric(p_user,'race_runs'),'race_time',internal.metric(p_user,'race_time'),
      'race_clean',internal.metric(p_user,'race_clean')
    );
    insert into public.player_daily(user_id,day,base) values(p_user,d,b) on conflict do nothing;
    select base into b from public.player_daily where user_id=p_user and day=d;
  else
    extra:=jsonb_build_object(
      'race_distance',case when b ? 'race_distance' then b->'race_distance' else to_jsonb(internal.metric(p_user,'race_distance')) end,
      'race_coins',case when b ? 'race_coins' then b->'race_coins' else to_jsonb(internal.metric(p_user,'race_coins')) end,
      'race_runs',case when b ? 'race_runs' then b->'race_runs' else to_jsonb(internal.metric(p_user,'race_runs')) end,
      'race_time',case when b ? 'race_time' then b->'race_time' else to_jsonb(internal.metric(p_user,'race_time')) end,
      'race_clean',case when b ? 'race_clean' then b->'race_clean' else to_jsonb(internal.metric(p_user,'race_clean')) end
    );
    b:=b||extra;
    update public.player_daily set base=b where user_id=p_user and day=d;
  end if;
  return b;
end;
$function$;

insert into public.cat_tasks(id,category,name,description,metric,target,reward,xp,enabled)
values
 ('rd1','daily','Проехать 1 000 метров','Наберите суммарно 1 000 метров в гоночных заездах за день.','race_distance',1000,2000,10,true),
 ('rd2','daily','Собрать 10 монет','Подберите 10 монет в любых гоночных режимах за день.','race_coins',10,2000,10,true),
 ('rd3','daily','Завершить 3 заезда','Завершите три гоночных заезда за день.','race_runs',3,3000,15,true),
 ('rd4','daily','Пройти гонку на время','Успешно завершите одну гонку на время за день.','race_time',1,2500,15,true),
 ('rd5','daily','Чистый заезд','Завершите гоночный заезд без столкновений.','race_clean',1,3500,20,true)
on conflict(id) do update set
 category=excluded.category,name=excluded.name,description=excluded.description,
 metric=excluded.metric,target=excluded.target,reward=excluded.reward,xp=excluded.xp,enabled=true;

revoke all on function internal.race_distance_m(integer,text,text,integer,integer) from public,anon,authenticated;
revoke all on function internal.race_build_world(integer,integer) from public,anon,authenticated;
revoke all on function public.start_race(text,text,uuid) from public,anon;
revoke all on function public.finish_race(uuid,jsonb) from public,anon;
revoke all on function public.get_my_racing_stats() from public,anon;
revoke all on function public.get_racing_leaderboard(text,integer) from public,anon;
grant execute on function public.start_race(text,text,uuid) to authenticated;
grant execute on function public.finish_race(uuid,jsonb) to authenticated;
grant execute on function public.get_my_racing_stats() to authenticated;
grant execute on function public.get_racing_leaderboard(text,integer) to authenticated;
