create or replace function public.finish_minigame(p_session_id uuid, p_score integer)
returns jsonb language plpgsql security definer
set search_path=public,internal,pg_temp as $$
declare u uuid:=internal.me(); r public.player_minigame_runs%rowtype; v_reward bigint; v_count bigint; v_min interval;
begin
  if p_score is null or p_score<0 or p_score>100 then raise exception 'bad_minigame_score'; end if;
  perform internal.lock_player(u);
  select * into r from public.player_minigame_runs where id=p_session_id and user_id=u for update;
  if not found then raise exception 'minigame_session_not_found'; end if;
  if r.completed_at is not null then raise exception 'minigame_already_finished'; end if;
  if r.started_at<now()-interval '10 minutes' then raise exception 'minigame_session_expired'; end if;
  v_min:=case r.game_id when 'wire' then interval '8 seconds' when 'leak' then interval '18 seconds' when 'trash' then interval '4 seconds' when 'del' then interval '18 seconds' end;
  if now()-r.started_at<v_min then raise exception 'minigame_too_fast'; end if;
  v_reward:=case when p_score=100 then 3000 when p_score>=50 then 2000 when p_score>=25 then 1000 else 0 end;
  update public.player_minigame_runs set score=p_score,reward=v_reward,completed_at=now() where id=p_session_id;
  if v_reward>0 then perform internal.credit(u,v_reward,'minigame',r.game_id,true); end if;
  select count(*) into v_count from public.player_minigame_runs where user_id=u and completed_at is not null;
  return jsonb_build_object('score',p_score,'reward',v_reward,'game_id',r.game_id,'completed_at',now(),'games_played',v_count);
end; $$;
