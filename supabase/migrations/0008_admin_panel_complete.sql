-- Admin panel API: authentication hardening, player management, catalog editing, bans and notifications.

CREATE OR REPLACE FUNCTION internal.admin_actor_role()
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_role text;
begin
  if auth.uid() is null then
    raise exception 'admin_auth_required';
  end if;

  select au.role into v_role
  from public.admin_users au
  where au.user_id = auth.uid();

  if v_role is null then
    raise exception 'admin_forbidden';
  end if;

  return v_role;
end;
$function$


CREATE OR REPLACE FUNCTION public.admin_adjust_balance(p_admin_user uuid, p_target_user uuid, p_amount bigint, p_reason text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_role text;
  v_new_balance bigint;
begin
  v_role := internal.admin_actor_role();
  if v_role not in ('owner','admin') then raise exception 'admin_forbidden'; end if;
  if p_admin_user is distinct from auth.uid() then raise exception 'admin_actor_mismatch'; end if;
  if p_target_user is null or p_request_id is null then raise exception 'bad_request'; end if;
  if p_amount = 0 or p_amount > 1000000000 or p_amount < -1000000000 then
    raise exception 'bad_amount';
  end if;
  if length(trim(coalesce(p_reason,''))) < 3 then raise exception 'reason_required'; end if;

  perform 1 from public.player_state where user_id = p_target_user for update;
  if not found then raise exception 'player_not_found'; end if;

  if exists (
    select 1 from public.transactions
    where user_id = p_target_user and kind = 'admin_adjustment' and ref = p_request_id::text
  ) then
    select balance into v_new_balance from public.player_state where user_id = p_target_user;
    return jsonb_build_object('ok',true,'duplicate',true,'balance',v_new_balance);
  end if;

  update public.player_state
  set balance = balance + p_amount, updated_at = now()
  where user_id = p_target_user and balance + p_amount >= 0
  returning balance into v_new_balance;

  if not found then raise exception 'insufficient_funds'; end if;

  insert into public.transactions(user_id,kind,amount,counts_as_earned,ref)
  values (p_target_user,'admin_adjustment',p_amount,false,p_request_id::text);

  insert into public.admin_audit_log(admin_user_id,action,target_user_id,reason,metadata)
  values (auth.uid(),'balance_adjustment',p_target_user,p_reason,
    jsonb_build_object('amount',p_amount,'balance_after',v_new_balance,'request_id',p_request_id));

  return jsonb_build_object('ok',true,'duplicate',false,'balance',v_new_balance);
end;
$function$


CREATE OR REPLACE FUNCTION public.admin_dashboard_stats(p_admin_user uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_role text;
  v_out jsonb;
begin
  v_role := internal.admin_actor_role();
  if p_admin_user is distinct from auth.uid() then
    raise exception 'admin_actor_mismatch';
  end if;

  select jsonb_build_object(
    'total_players', (select count(*) from public.profiles),
    'online_players', (select count(*) from public.profiles where last_seen >= now() - interval '90 seconds'),
    'active_24h', (select count(*) from public.profiles where last_seen >= now() - interval '24 hours'),
    'new_today', (select count(*) from public.profiles where created_at >= date_trunc('day', now())),
    'new_7d', (select count(*) from public.profiles where created_at >= now() - interval '7 days'),
    'total_balance', (select coalesce(sum(balance),0) from public.player_state),
    'lifetime_earned', (select coalesce(sum(lifetime_earned),0) from public.player_state),
    'transactions_today', (select count(*) from public.transactions where created_at >= date_trunc('day', now())),
    'active_listings', (select count(*) from public.car_listings where status = 'active'),
    'completed_trades', (select count(*) from public.car_trades),
    'cars_total', (select count(*) from public.player_cars),
    'banned_players', (select count(*) from public.player_bans where revoked_at is null and (banned_until is null or banned_until > now())),
    'updated_at', now()
  ) into v_out;

  return v_out;
end;
$function$


CREATE OR REPLACE FUNCTION public.admin_list_players(p_query text DEFAULT NULL::text, p_limit integer DEFAULT 50, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_role text;
  v_rows jsonb;
  v_q text := nullif(trim(coalesce(p_query,'')),'');
begin
  v_role := internal.admin_actor_role();

  select coalesce(jsonb_agg(to_jsonb(x) order by x.last_seen desc nulls last), '[]'::jsonb)
  into v_rows
  from (
    select
      p.id,
      coalesce(nullif(p.display_name,''), nullif(p.username,''), p.first_name, 'Игрок') as display_name,
      p.username,
      p.first_name,
      p.created_at,
      p.last_seen,
      coalesce(ps.balance,0) as balance,
      coalesce(ps.xp,0) as xp,
      coalesce(ps.lifetime_earned,0) as lifetime_earned,
      (b.user_id is not null and b.revoked_at is null and (b.banned_until is null or b.banned_until > now())) as is_banned,
      b.banned_until
    from public.profiles p
    left join public.player_state ps on ps.user_id = p.id
    left join public.player_bans b on b.user_id = p.id
    where v_q is null
       or p.username ilike '%' || v_q || '%'
       or p.first_name ilike '%' || v_q || '%'
       or p.display_name ilike '%' || v_q || '%'
       or p.id::text = v_q
    order by p.last_seen desc nulls last
    limit greatest(1,least(coalesce(p_limit,50),100))
    offset greatest(0,coalesce(p_offset,0))
  ) x;

  return jsonb_build_object('items',v_rows,'limit',greatest(1,least(coalesce(p_limit,50),100)),'offset',greatest(0,coalesce(p_offset,0)));
end;
$function$


CREATE OR REPLACE FUNCTION public.admin_player_detail(p_target_user uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_role text;
  v_profile jsonb;
  v_state jsonb;
  v_transactions jsonb;
  v_cars jsonb;
  v_ban jsonb;
begin
  v_role := internal.admin_actor_role();

  select to_jsonb(p) - 'tg_id' into v_profile
  from public.profiles p where p.id = p_target_user;
  if v_profile is null then raise exception 'player_not_found'; end if;

  select to_jsonb(ps) into v_state from public.player_state ps where ps.user_id = p_target_user;

  select coalesce(jsonb_agg(to_jsonb(t) order by t.created_at desc),'[]'::jsonb)
  into v_transactions
  from (
    select id,kind,amount,counts_as_earned,ref,created_at
    from public.transactions where user_id=p_target_user
    order by created_at desc limit 50
  ) t;

  select coalesce(jsonb_agg(jsonb_build_object(
    'id',pc.id,'model_id',pc.model_id,'model_name',cc.name,'class',cc.class,
    'garage_id',pc.garage_id,'condition',pc.condition,'invested',pc.invested,
    'status',pc.status,'created_at',pc.created_at
  ) order by pc.created_at desc),'[]'::jsonb)
  into v_cars
  from public.player_cars pc
  left join public.cat_cars cc on cc.id=pc.model_id
  where pc.owner_id=p_target_user;

  select to_jsonb(b) into v_ban
  from public.player_bans b where b.user_id=p_target_user;

  return jsonb_build_object(
    'profile',v_profile,
    'state',coalesce(v_state,'{}'::jsonb),
    'transactions',v_transactions,
    'cars',v_cars,
    'ban',v_ban
  );
end;
$function$


CREATE OR REPLACE FUNCTION public.admin_get_catalog(p_catalog text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_role text;
  v_table text;
  v_sort text;
  v_rows jsonb;
begin
  v_role := internal.admin_actor_role();

  case p_catalog
    when 'properties' then v_table:='cat_properties'; v_sort:='id';
    when 'cars' then v_table:='cat_cars'; v_sort:='id';
    when 'tasks' then v_table:='cat_tasks'; v_sort:='id';
    when 'tools' then v_table:='cat_tools'; v_sort:='id';
    when 'works' then v_table:='cat_works'; v_sort:='sort';
    when 'business' then v_table:='cat_business'; v_sort:='id';
    when 'district' then v_table:='cat_district'; v_sort:='id';
    when 'rep_levels' then v_table:='cat_rep_levels'; v_sort:='level';
    when 'daily' then v_table:='cat_daily'; v_sort:='day';
    when 'streak_bonus' then v_table:='cat_streak_bonus'; v_sort:='streak';
    else raise exception 'unknown_catalog';
  end case;

  execute format('select coalesce(jsonb_agg(to_jsonb(t) order by %I), ''[]''::jsonb) from public.%I t',v_sort,v_table)
    into v_rows;

  return jsonb_build_object('catalog',p_catalog,'items',v_rows);
end;
$function$


CREATE OR REPLACE FUNCTION public.admin_update_catalog(p_catalog text, p_id text, p_values jsonb, p_reason text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_role text;
  v_table text;
  v_pk text;
  v_allowed text[];
  v_set text;
  v_bad text[];
  v_before jsonb;
  v_after jsonb;
begin
  v_role := internal.admin_actor_role();
  if v_role not in ('owner','admin') then raise exception 'admin_forbidden'; end if;
  if length(trim(coalesce(p_reason,''))) < 3 then raise exception 'reason_required'; end if;
  if p_request_id is null or p_values is null or jsonb_typeof(p_values)<>'object' or p_values='{}'::jsonb then
    raise exception 'bad_request';
  end if;

  case p_catalog
    when 'properties' then v_table:='cat_properties'; v_pk:='id'; v_allowed:=array['name','price','flats','rent_per_hour','slots'];
    when 'cars' then v_table:='cat_cars'; v_pk:='id'; v_allowed:=array['name','class','price','hp'];
    when 'tasks' then v_table:='cat_tasks'; v_pk:='id'; v_allowed:=array['category','name','description','metric','target','reward','xp','enabled'];
    when 'tools' then v_table:='cat_tools'; v_pk:='id'; v_allowed:=array['name','category','base_price'];
    when 'works' then v_table:='cat_works'; v_pk:='id'; v_allowed:=array['property_id','name','description','cost','minutes','tool','xp','requires','sort'];
    when 'business' then v_table:='cat_business'; v_pk:='id'; v_allowed:=array['name','cost','income_per_hour','min_level'];
    when 'district' then v_table:='cat_district'; v_pk:='id'; v_allowed:=array['name','cost','minutes','rep','xp','min_level'];
    when 'rep_levels' then v_table:='cat_rep_levels'; v_pk:='level'; v_allowed:=array['name','need','money','unlock'];
    when 'daily' then v_table:='cat_daily'; v_pk:='day'; v_allowed:=array['label','money','xp','tool_up','unlock'];
    when 'streak_bonus' then v_table:='cat_streak_bonus'; v_pk:='streak'; v_allowed:=array['money','unlock'];
    else raise exception 'unknown_catalog';
  end case;

  select array_agg(k) into v_bad
  from jsonb_object_keys(p_values) as k
  where not (k = any(v_allowed));
  if coalesce(array_length(v_bad,1),0)>0 then
    raise exception 'invalid_fields:%',array_to_string(v_bad,',');
  end if;

  select string_agg(format('%1$I = v.%1$I',k),', ')
  into v_set
  from unnest(v_allowed) as k
  where p_values ? k;

  execute format('select to_jsonb(t) from public.%I t where t.%I::text=$1',v_table,v_pk)
    into v_before using p_id;
  if v_before is null then raise exception 'catalog_item_not_found'; end if;

  execute format(
    'update public.%I as t set %s from jsonb_populate_record(null::public.%I,$1) as v where t.%I::text=$2 returning to_jsonb(t)',
    v_table,v_set,v_table,v_pk
  ) into v_after using p_values,p_id;

  insert into public.admin_audit_log(admin_user_id,action,reason,metadata)
  values(auth.uid(),'catalog_update',p_reason,
    jsonb_build_object('catalog',p_catalog,'id',p_id,'request_id',p_request_id,'before',v_before,'after',v_after));

  return jsonb_build_object('ok',true,'item',v_after);
end;
$function$


CREATE OR REPLACE FUNCTION public.admin_send_notification(p_kind text, p_title text, p_body text, p_target_user uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_role text;
  v_id bigint;
begin
  v_role := internal.admin_actor_role();
  if v_role not in ('owner','admin','moderator') then raise exception 'admin_forbidden'; end if;
  if length(trim(coalesce(p_title,'')))<2 or length(trim(coalesce(p_body,'')))<2 then
    raise exception 'notification_content_required';
  end if;
  if p_target_user is not null and not exists(select 1 from public.profiles where id=p_target_user) then
    raise exception 'player_not_found';
  end if;

  insert into public.admin_notifications(kind,title,body,target_user_id)
  values(coalesce(nullif(trim(p_kind),''),'info'),trim(p_title),trim(p_body),p_target_user)
  returning id into v_id;

  insert into public.admin_audit_log(admin_user_id,action,target_user_id,reason,metadata)
  values(auth.uid(),'notification_sent',p_target_user,trim(p_title),
    jsonb_build_object('notification_id',v_id,'kind',p_kind,'broadcast',p_target_user is null));

  return jsonb_build_object('ok',true,'id',v_id);
end;
$function$


CREATE OR REPLACE FUNCTION public.admin_set_ban(p_target_user uuid, p_reason text, p_banned_until timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_role text;
begin
  v_role := internal.admin_actor_role();
  if v_role not in ('owner','admin') then raise exception 'admin_forbidden'; end if;
  if p_target_user is null or length(trim(coalesce(p_reason,'')))<3 then raise exception 'bad_request'; end if;
  if p_banned_until is not null and p_banned_until<=now() then raise exception 'invalid_ban_expiry'; end if;
  if not exists(select 1 from public.profiles where id=p_target_user) then raise exception 'player_not_found'; end if;

  insert into public.player_bans(user_id,reason,banned_until,banned_by,created_at,revoked_at,revoked_by,revoke_reason)
  values(p_target_user,trim(p_reason),p_banned_until,auth.uid(),now(),null,null,null)
  on conflict(user_id) do update set
    reason=excluded.reason,banned_until=excluded.banned_until,banned_by=excluded.banned_by,
    created_at=now(),revoked_at=null,revoked_by=null,revoke_reason=null;

  insert into public.admin_audit_log(admin_user_id,action,target_user_id,reason,metadata)
  values(auth.uid(),'player_banned',p_target_user,trim(p_reason),jsonb_build_object('banned_until',p_banned_until));

  return jsonb_build_object('ok',true,'user_id',p_target_user,'banned_until',p_banned_until);
end;
$function$


CREATE OR REPLACE FUNCTION public.admin_revoke_ban(p_target_user uuid, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_role text;
begin
  v_role := internal.admin_actor_role();
  if v_role not in ('owner','admin') then raise exception 'admin_forbidden'; end if;
  if length(trim(coalesce(p_reason,'')))<3 then raise exception 'reason_required'; end if;

  update public.player_bans
  set revoked_at=now(),revoked_by=auth.uid(),revoke_reason=trim(p_reason)
  where user_id=p_target_user and revoked_at is null;

  if not found then raise exception 'active_ban_not_found'; end if;

  insert into public.admin_audit_log(admin_user_id,action,target_user_id,reason)
  values(auth.uid(),'player_unbanned',p_target_user,trim(p_reason));

  return jsonb_build_object('ok',true);
end;
$function$


CREATE OR REPLACE FUNCTION public.admin_list_audit(p_limit integer DEFAULT 100, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_role text;
  v_rows jsonb;
begin
  v_role := internal.admin_actor_role();

  select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc),'[]'::jsonb)
  into v_rows
  from (
    select a.id,a.action,a.target_user_id,a.reason,a.result,a.metadata,a.created_at,
      coalesce(p.display_name,p.username,p.first_name,'Администратор') as admin_name,
      coalesce(tp.display_name,tp.username,tp.first_name,'') as target_name
    from public.admin_audit_log a
    left join public.profiles p on p.id=a.admin_user_id
    left join public.profiles tp on tp.id=a.target_user_id
    order by a.created_at desc
    limit greatest(1,least(coalesce(p_limit,100),200))
    offset greatest(0,coalesce(p_offset,0))
  ) x;

  return jsonb_build_object('items',v_rows);
end;
$function$


revoke all on function internal.admin_actor_role() from public, anon;
grant execute on function internal.admin_actor_role() to authenticated;

revoke all on function public.admin_adjust_balance(uuid,uuid,bigint,text,uuid) from public, anon;
grant execute on function public.admin_adjust_balance(uuid,uuid,bigint,text,uuid) to authenticated;

revoke all on function public.admin_dashboard_stats(uuid) from public, anon;
grant execute on function public.admin_dashboard_stats(uuid) to authenticated;

revoke all on function public.admin_list_players(text,integer,integer) from public, anon;
grant execute on function public.admin_list_players(text,integer,integer) to authenticated;

revoke all on function public.admin_player_detail(uuid) from public, anon;
grant execute on function public.admin_player_detail(uuid) to authenticated;

revoke all on function public.admin_get_catalog(text) from public, anon;
grant execute on function public.admin_get_catalog(text) to authenticated;

revoke all on function public.admin_update_catalog(text,text,jsonb,text,uuid) from public, anon;
grant execute on function public.admin_update_catalog(text,text,jsonb,text,uuid) to authenticated;

revoke all on function public.admin_send_notification(text,text,text,uuid) from public, anon;
grant execute on function public.admin_send_notification(text,text,text,uuid) to authenticated;

revoke all on function public.admin_set_ban(uuid,text,timestamptz) from public, anon;
grant execute on function public.admin_set_ban(uuid,text,timestamptz) to authenticated;

revoke all on function public.admin_revoke_ban(uuid,text) from public, anon;
grant execute on function public.admin_revoke_ban(uuid,text) to authenticated;

revoke all on function public.admin_list_audit(integer,integer) from public, anon;
grant execute on function public.admin_list_audit(integer,integer) to authenticated;
