create or replace function public.admin_adjust_xp(
  p_target_user uuid,
  p_xp bigint,
  p_reason text,
  p_request_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_role text;
  v_before bigint;
begin
  v_role := internal.admin_actor_role();
  if v_role not in ('owner','admin') then raise exception 'admin_forbidden'; end if;
  if p_target_user is null or p_request_id is null
     or length(trim(coalesce(p_reason,''))) < 3
     or p_xp is null or p_xp < 0 or p_xp > 1000000000000 then
    raise exception 'bad_request';
  end if;

  perform 1 from public.player_state where user_id=p_target_user for update;
  if not found then raise exception 'player_not_found'; end if;

  select xp into v_before from public.player_state where user_id=p_target_user;

  if exists (
    select 1 from public.admin_audit_log
    where admin_user_id=auth.uid()
      and action='player_xp_set'
      and target_user_id=p_target_user
      and metadata->>'request_id'=p_request_id::text
  ) then
    return jsonb_build_object('ok',true,'duplicate',true,'xp',v_before);
  end if;

  update public.player_state
  set xp=p_xp, updated_at=now()
  where user_id=p_target_user;

  insert into public.admin_audit_log(admin_user_id,action,target_user_id,reason,metadata)
  values(auth.uid(),'player_xp_set',p_target_user,trim(p_reason),
    jsonb_build_object('before',v_before,'after',p_xp,'request_id',p_request_id));

  return jsonb_build_object('ok',true,'duplicate',false,'xp',p_xp,'before',v_before);
end;
$$;

revoke all on function public.admin_adjust_xp(uuid,bigint,text,uuid) from public, anon;
grant execute on function public.admin_adjust_xp(uuid,bigint,text,uuid) to authenticated;
notify pgrst, 'reload schema';