
drop function if exists public.get_random_event();
create function public.get_random_event(p_weather text default null,p_winter boolean default false)
returns jsonb language plpgsql security definer set search_path=public,internal,pg_temp as $$
declare u uuid:=internal.me(); st public.player_event_state; ev public.player_random_events; weather_event smallint;
begin
 perform internal.lock_player(u);
 insert into public.player_event_state(user_id) values(u) on conflict(user_id) do nothing;
 select * into st from public.player_event_state where user_id=u for update;
 if st.active_event_id is not null then
  select * into ev from public.player_random_events where id=st.active_event_id and user_id=u and resolved_at is null;
  if found then return jsonb_build_object('event_id',ev.id,'event_key',ev.event_key,'created_at',ev.created_at,'available',true); end if;
  update public.player_event_state set active_event_id=null where user_id=u;
 end if;
 if now()<st.next_event_at then return jsonb_build_object('available',false,'next_event_at',st.next_event_at); end if;
 weather_event:=case p_weather when 'storm' then 6 when 'heavy' then 7 when 'snow' then 8 when 'blizzard' then 8 when 'wind' then 9 when 'sunny' then 10 else null end;
 if random()<0.6 and weather_event is not null then
  insert into public.player_random_events(user_id,event_key) values(u,weather_event) returning * into ev;
 elsif p_winter and random()<0.3 then
  insert into public.player_random_events(user_id,event_key) values(u,11) returning * into ev;
 else
  insert into public.player_random_events(user_id,event_key) values(u,floor(random()*6)::smallint) returning * into ev;
 end if;
 update public.player_event_state set active_event_id=ev.id,updated_at=now() where user_id=u;
 return jsonb_build_object('event_id',ev.id,'event_key',ev.event_key,'created_at',ev.created_at,'available',true);
end; $$;
revoke all on function public.get_random_event(text,boolean) from public,anon;
grant execute on function public.get_random_event(text,boolean) to authenticated;
