-- Make admin broadcasts appear in the actual in-game phone notification feed.
create or replace function public.admin_send_notification(
  p_kind text,
  p_title text,
  p_body text,
  p_target_user uuid default null
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_role text;
  v_sent integer;
  v_kind text := coalesce(nullif(trim(p_kind),''),'info');
begin
  v_role := internal.admin_actor_role();
  if v_role not in ('owner','admin','moderator') then raise exception 'admin_forbidden'; end if;
  if length(trim(coalesce(p_title,'')))<2 or length(trim(coalesce(p_body,'')))<2 then
    raise exception 'notification_content_required';
  end if;
  if p_target_user is not null and not exists(select 1 from public.profiles where id=p_target_user) then
    raise exception 'player_not_found';
  end if;

  insert into public.notifications(user_id,kind,from_name,body)
  select p.id,v_kind,trim(p_title),trim(p_body)
  from public.profiles p
  where p_target_user is null or p.id=p_target_user;

  get diagnostics v_sent = row_count;

  insert into public.admin_audit_log(admin_user_id,action,target_user_id,reason,metadata)
  values(auth.uid(),'notification_sent',p_target_user,trim(p_title),
    jsonb_build_object('kind',v_kind,'broadcast',p_target_user is null,'recipients',v_sent));

  return jsonb_build_object('ok',true,'sent',v_sent,'target_user',p_target_user);
end;
$$;

revoke all on function public.admin_send_notification(text,text,text,uuid) from public,anon;
grant execute on function public.admin_send_notification(text,text,text,uuid) to authenticated;
