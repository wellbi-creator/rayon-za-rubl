-- Admin market moderation endpoints.

CREATE OR REPLACE FUNCTION public.admin_market_overview(p_limit integer DEFAULT 50)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_role text;
  v_listings jsonb;
  v_trades jsonb;
begin
  v_role := internal.admin_actor_role();

  select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc),'[]'::jsonb)
  into v_listings
  from (
    select cl.id,cl.car_id,cl.seller_id,cl.price,cl.status,cl.created_at,
      cc.name as car_name,cc.class as car_class,
      coalesce(p.display_name,p.username,p.first_name,'Игрок') as seller_name
    from public.car_listings cl
    left join public.player_cars pc on pc.id=cl.car_id
    left join public.cat_cars cc on cc.id=pc.model_id
    left join public.profiles p on p.id=cl.seller_id
    where cl.status='active'
    order by cl.created_at desc
    limit greatest(1,least(coalesce(p_limit,50),100))
  ) x;

  select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc),'[]'::jsonb)
  into v_trades
  from (
    select ct.id,ct.listing_id,ct.price,ct.commission,ct.seller_profit,ct.created_at,
      coalesce(sp.display_name,sp.username,sp.first_name,'Продавец') as seller_name,
      coalesce(bp.display_name,bp.username,bp.first_name,'Покупатель') as buyer_name,
      cc.name as car_name
    from public.car_trades ct
    left join public.profiles sp on sp.id=ct.seller_id
    left join public.profiles bp on bp.id=ct.buyer_id
    left join public.player_cars pc on pc.id=ct.car_id
    left join public.cat_cars cc on cc.id=pc.model_id
    order by ct.created_at desc
    limit greatest(1,least(coalesce(p_limit,50),100))
  ) x;

  return jsonb_build_object('active_listings',v_listings,'recent_trades',v_trades);
end;
$function$


CREATE OR REPLACE FUNCTION public.admin_close_listing(p_listing_id uuid, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_role text;
  v_row jsonb;
begin
  v_role := internal.admin_actor_role();
  if v_role not in ('owner','admin') then raise exception 'admin_forbidden'; end if;
  if length(trim(coalesce(p_reason,'')))<3 then raise exception 'reason_required'; end if;

  update public.car_listings
  set status='cancelled',closed_at=now()
  where id=p_listing_id and status='active'
  returning to_jsonb(car_listings) into v_row;

  if v_row is null then raise exception 'active_listing_not_found'; end if;

  insert into public.admin_audit_log(admin_user_id,action,target_user_id,reason,metadata)
  values(auth.uid(),'market_listing_closed',(v_row->>'seller_id')::uuid,trim(p_reason),
    jsonb_build_object('listing_id',p_listing_id,'price',v_row->'price'));

  return jsonb_build_object('ok',true,'listing',v_row);
end;
$function$


revoke all on function public.admin_market_overview(integer) from public, anon;
grant execute on function public.admin_market_overview(integer) to authenticated;

revoke all on function public.admin_close_listing(uuid,text) from public, anon;
grant execute on function public.admin_close_listing(uuid,text) to authenticated;
