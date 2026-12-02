alter table public.player_racing_sessions
  add column if not exists paused_at timestamptz,
  add column if not exists paused_total_ms integer not null default 0 check (paused_total_ms>=0);
alter table public.player_racing_sessions drop constraint if exists player_racing_sessions_status_check;
alter table public.player_racing_sessions add constraint player_racing_sessions_status_check
  check (status in ('active','paused','finished','expired'));
drop index if exists public.player_racing_sessions_one_active_idx;
create unique index player_racing_sessions_one_active_idx
  on public.player_racing_sessions(user_id) where status in ('active','paused');

create or replace function public.start_race(p_mode text,p_difficulty text,p_car_id uuid)
returns jsonb language plpgsql security definer set search_path=''
as $function$
declare
  v_user uuid:=auth.uid();
  v_difficulty text:=coalesce(nullif(p_difficulty,''),'normal');
  v_track public.racing_tracks%rowtype;
  v_car record;
  v_active uuid;
  v_last timestamptz;
  v_id uuid;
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
    set status='expired',finished_at=now(),paused_at=null,result=jsonb_build_object('status','expired','reward',0)
    where user_id=v_user and status in ('active','paused') and expires_at<=now();
  select id into v_active from public.player_racing_sessions
    where user_id=v_user and status in ('active','paused') limit 1 for update;
  if v_active is not null then raise exception 'racing_in_progress'; end if;
  select max(finished_at) into v_last from public.player_racing_sessions
    where user_id=v_user and mode=p_mode and status='finished';
  if v_last is not null and v_last>now()-interval '120 seconds' then raise exception 'racing_cooldown'; end if;
  select * into v_track from public.racing_tracks where mode=p_mode and difficulty=v_difficulty and is_active;
  if not found then raise exception 'racing_track_unavailable'; end if;
  select pc.id,pc.model_id,pc.condition,pc.status,cc.class,cc.hp,cc.name
    into v_car from public.player_cars pc join public.cat_cars cc on cc.id=pc.model_id
    where pc.id=p_car_id and pc.owner_id=v_user and pc.status='parked';
  if not found then raise exception 'racing_car_not_owned'; end if;
  if v_car.condition<=0 then raise exception 'racing_car_broken'; end if;
  v_max_distance:=case when p_mode='endless' then 8000 when p_mode='coins' then 5000 else v_track.distance_m+400 end;
  v_world:=internal.race_build_world(floor(random()*2147483646)::integer+1,v_max_distance);
  v_expiry:=now()+make_interval(secs=>ceil(v_track.duration_ms::numeric/1000)::integer+30);
  insert into public.player_racing_sessions(
    user_id,mode,difficulty,track_id,car_id,car_model_id,car_class,car_hp,car_condition,world,expires_at
  ) values (v_user,p_mode,v_difficulty,v_track.id,v_car.id,v_car.model_id,v_car.class,v_car.hp,v_car.condition,v_world,v_expiry)
  returning id into v_id;
  return jsonb_build_object(
    'session_id',v_id,'mode',p_mode,'difficulty',v_difficulty,'started_at',now(),'server_time',now(),
    'duration_ms',v_track.duration_ms,'time_limit_ms',v_track.time_limit_ms,'distance_m',v_track.distance_m,
    'base_reward',v_track.base_reward,'initial_lane',1,
    'car',jsonb_build_object('id',v_car.id,'model_id',v_car.model_id,'name',v_car.name,
      'class',v_car.class,'hp',v_car.hp,'condition',v_car.condition),'objects',v_world
  );
end;
$function$;

create or replace function public.pause_race(p_session_id uuid)
returns jsonb language plpgsql security definer set search_path=''
as $function$
declare u uuid:=auth.uid(); s public.player_racing_sessions%rowtype;
begin
  if u is null then raise exception 'not_authenticated'; end if;
  perform internal.lock_player(u);
  select * into s from public.player_racing_sessions where id=p_session_id and user_id=u for update;
  if not found then raise exception 'racing_session_not_found'; end if;
  if s.status='paused' then return jsonb_build_object('paused',true,'paused_at',s.paused_at); end if;
  if s.status<>'active' then raise exception 'racing_session_expired'; end if;
  update public.player_racing_sessions set status='paused',paused_at=now() where id=s.id;
  return jsonb_build_object('paused',true,'paused_at',now(),'paused_total_ms',s.paused_total_ms);
end;
$function$;

create or replace function public.resume_race(p_session_id uuid)
returns jsonb language plpgsql security definer set search_path=''
as $function$
declare u uuid:=auth.uid(); s public.player_racing_sessions%rowtype; delta_ms integer;
begin
  if u is null then raise exception 'not_authenticated'; end if;
  perform internal.lock_player(u);
  select * into s from public.player_racing_sessions where id=p_session_id and user_id=u for update;
  if not found then raise exception 'racing_session_not_found'; end if;
  if s.status='active' then return jsonb_build_object('resumed',true,'paused_ms',0); end if;
  if s.status<>'paused' or s.paused_at is null then raise exception 'racing_session_expired'; end if;
  delta_ms:=greatest(0,floor(extract(epoch from (now()-s.paused_at))*1000)::integer);
  if now()>s.expires_at or s.paused_total_ms+delta_ms>120000 then
    update public.player_racing_sessions set status='expired',finished_at=now(),paused_at=null,
      result=jsonb_build_object('status','expired','reward',0) where id=s.id;
    return jsonb_build_object('resumed',false,'expired',true);
  end if;
  update public.player_racing_sessions set
    started_at=started_at+make_interval(secs=>delta_ms::numeric/1000.0),
    expires_at=expires_at+make_interval(secs=>delta_ms::numeric/1000.0),
    paused_total_ms=paused_total_ms+delta_ms,paused_at=null,status='active'
    where id=s.id;
  return jsonb_build_object('resumed',true,'paused_ms',delta_ms);
end;
$function$;

revoke all on function public.pause_race(uuid) from public,anon;
revoke all on function public.resume_race(uuid) from public,anon;
grant execute on function public.pause_race(uuid) to authenticated;
grant execute on function public.resume_race(uuid) to authenticated;