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
  if s.paused_total_ms+delta_ms>120000 then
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

create or replace function public.abandon_race(p_session_id uuid)
returns jsonb language plpgsql security definer set search_path=''
as $function$
declare u uuid:=auth.uid(); s public.player_racing_sessions%rowtype;
begin
  if u is null then raise exception 'not_authenticated'; end if;
  perform internal.lock_player(u);
  select * into s from public.player_racing_sessions where id=p_session_id and user_id=u for update;
  if not found then raise exception 'racing_session_not_found'; end if;
  if s.status in ('active','paused') then
    update public.player_racing_sessions set status='expired',finished_at=now(),paused_at=null,
      result=jsonb_build_object('status','abandoned','reward',0) where id=s.id;
  end if;
  return jsonb_build_object('abandoned',true,'reward',0);
end;
$function$;
revoke all on function public.abandon_race(uuid) from public,anon;
grant execute on function public.abandon_race(uuid) to authenticated;