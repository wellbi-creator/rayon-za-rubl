create or replace function public.admin_get_config()
returns jsonb
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
declare
  v_role text;
  v_rows jsonb;
begin
  v_role := internal.admin_actor_role();
  select coalesce(jsonb_agg(jsonb_build_object('key',key,'value',value) order by key),'[]'::jsonb)
  into v_rows
  from public.game_config
  where key in ('start_balance','market_commission','rent_cap_hours','rent_cap_payments');
  return jsonb_build_object('items',v_rows);
end;
$$;

create or replace function public.admin_update_config(
  p_key text,
  p_value jsonb,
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
  v_before jsonb;
  v_number numeric;
begin
  v_role := internal.admin_actor_role();
  if v_role not in ('owner','admin') then raise exception 'admin_forbidden'; end if;
  if length(trim(coalesce(p_reason,'')))<3 or p_request_id is null then raise exception 'bad_request'; end if;
  if jsonb_typeof(p_value)<>'number' then raise exception 'config_value_must_be_number'; end if;
  v_number := (p_value #>> '{}')::numeric;

  case p_key
    when 'start_balance' then
      if v_number < 0 or v_number > 1000000000 or trunc(v_number)<>v_number then raise exception 'config_value_out_of_range'; end if;
    when 'market_commission' then
      if v_number < 0 or v_number > 0.50 then raise exception 'config_value_out_of_range'; end if;
    when 'rent_cap_hours' then
      if v_number < 1 or v_number > 24 or trunc(v_number)<>v_number then raise exception 'config_value_out_of_range'; end if;
    when 'rent_cap_payments' then
      if v_number < 1 or v_number > 1000 or trunc(v_number)<>v_number then raise exception 'config_value_out_of_range'; end if;
    else raise exception 'unknown_config_key';
  end case;

  select value into v_before from public.game_config where key=p_key for update;
  if not found then raise exception 'config_key_not_found'; end if;

  update public.game_config set value=p_value where key=p_key;

  insert into public.admin_audit_log(admin_user_id,action,reason,metadata)
  values(auth.uid(),'config_update',trim(p_reason),
    jsonb_build_object('key',p_key,'before',v_before,'after',p_value,'request_id',p_request_id));

  return jsonb_build_object('ok',true,'key',p_key,'value',p_value);
end;
$$;

revoke all on function public.admin_get_config() from public,anon;
revoke all on function public.admin_update_config(text,jsonb,text,uuid) from public,anon;
grant execute on function public.admin_get_config() to authenticated;
grant execute on function public.admin_update_config(text,jsonb,text,uuid) to authenticated;
