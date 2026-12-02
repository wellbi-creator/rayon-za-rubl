create table if not exists public.player_minigame_runs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  game_id text not null check (game_id in ('wire','leak','trash','del')),
  score integer check (score between 0 and 100),
  reward bigint not null default 0 check (reward >= 0),
  started_at timestamptz not null default now(),
  completed_at timestamptz
);
create index if not exists player_minigame_runs_user_game_completed_idx
  on public.player_minigame_runs(user_id, game_id, completed_at desc);
create unique index if not exists player_minigame_runs_one_active_idx
  on public.player_minigame_runs(user_id) where completed_at is null;
alter table public.player_minigame_runs enable row level security;
revoke all on public.player_minigame_runs from anon, authenticated;
grant usage on schema public to authenticated;

create or replace function public.start_minigame(p_game_id text)
returns jsonb language plpgsql security definer
set search_path = public, internal, pg_temp as $$
declare u uuid := internal.me(); v_last timestamptz; v_active uuid; v_id uuid; v_started timestamptz;
begin
  if p_game_id not in ('wire','leak','trash','del') then raise exception 'bad_minigame'; end if;
  perform internal.lock_player(u);
  delete from public.player_minigame_runs where user_id=u and completed_at is null and started_at < now()-interval '10 minutes';
  select id into v_active from public.player_minigame_runs where user_id=u and completed_at is null limit 1;
  if v_active is not null then raise exception 'minigame_in_progress'; end if;
  select max(completed_at) into v_last from public.player_minigame_runs where user_id=u and game_id=p_game_id and completed_at is not null;
  if v_last is not null and v_last > now()-interval '3 minutes' then raise exception 'minigame_cooldown'; end if;
  insert into public.player_minigame_runs(user_id,game_id) values(u,p_game_id) returning id,started_at into v_id,v_started;
  return jsonb_build_object('session_id',v_id,'game_id',p_game_id,'started_at',v_started);
end; $$;

create or replace function public.finish_minigame(p_session_id uuid, p_score integer)
returns jsonb language plpgsql security definer
set search_path = public, internal, pg_temp as $$
declare u uuid := internal.me(); r public.player_minigame_runs%rowtype; v_reward bigint; v_count bigint;
begin
  if p_score is null or p_score < 0 or p_score > 100 then raise exception 'bad_minigame_score'; end if;
  perform internal.lock_player(u);
  select * into r from public.player_minigame_runs where id=p_session_id and user_id=u for update;
  if not found then raise exception 'minigame_session_not_found'; end if;
  if r.completed_at is not null then raise exception 'minigame_already_finished'; end if;
  if r.started_at < now()-interval '10 minutes' then raise exception 'minigame_session_expired'; end if;
  v_reward := case when p_score=100 then 3000 when p_score>=50 then 2000 when p_score>=25 then 1000 else 0 end;
  update public.player_minigame_runs set score=p_score,reward=v_reward,completed_at=now() where id=p_session_id;
  if v_reward>0 then perform internal.credit(u,v_reward,'minigame',r.game_id,true); end if;
  select count(*) into v_count from public.player_minigame_runs where user_id=u and completed_at is not null;
  return jsonb_build_object('score',p_score,'reward',v_reward,'game_id',r.game_id,'completed_at',now(),'games_played',v_count);
end; $$;
revoke all on function public.start_minigame(text) from public, anon;
revoke all on function public.finish_minigame(uuid,integer) from public, anon;
grant execute on function public.start_minigame(text) to authenticated;
grant execute on function public.finish_minigame(uuid,integer) to authenticated;

create or replace function internal.metric(p_user uuid,k text)
returns bigint language plpgsql stable set search_path=public,internal as $function$
begin
  if k like 'w:%' then return (select count(*) from public.player_works where user_id=p_user and status='done' and work_id=substr(k,3)); end if;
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
    else null end;
end $function$;

create or replace function public.reset_my_game()
returns jsonb language plpgsql security definer set search_path=public,internal as $$
declare u uuid := internal.me();
begin
  delete from car_trades where seller_id=u or buyer_id=u;
  delete from car_listings where seller_id=u;
  delete from player_cars where owner_id=u;
  delete from player_achievements where user_id=u;
  delete from player_unlocks where user_id=u;
  delete from player_reward_history where user_id=u;
  delete from player_rep_claims where user_id=u;
  delete from player_task_claims where user_id=u;
  delete from player_daily where user_id=u;
  delete from player_streak where user_id=u;
  delete from player_works where user_id=u;
  delete from player_district where user_id=u;
  delete from player_business where user_id=u;
  delete from player_tools where user_id=u;
  delete from player_properties where user_id=u;
  delete from player_minigame_runs where user_id=u;
  delete from rent_payments where user_id=u;
  delete from transactions where user_id=u;
  delete from notifications where user_id=u;
  delete from admin_notifications where target_user_id=u;
  delete from player_state where user_id=u;
  delete from profile_visits where visitor_id=u or profile_id=u;
  delete from profile_ratings where voter_id=u or profile_id=u;
  update profiles set display_name=null,bio='',avatar_kind='tg',avatar_data=null,avatar_frame=null,updated_at=now() where id=u;
  return jsonb_build_object('ok',true,'reset_at',now());
end; $$;
