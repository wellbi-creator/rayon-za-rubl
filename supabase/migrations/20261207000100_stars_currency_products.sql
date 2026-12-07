-- Add server-priced Telegram Stars currency packs without changing existing cosmetics.
alter table public.stars_products
  add column if not exists currency_amount bigint;

alter table public.stars_orders
  add column if not exists currency_amount bigint;

alter table public.stars_products
  drop constraint if exists stars_products_product_type_check;
alter table public.stars_products
  add constraint stars_products_product_type_check
  check (product_type in ('frame','avatar','construction_boost','currency'));

alter table public.stars_orders
  drop constraint if exists stars_orders_product_type_check;
alter table public.stars_orders
  add constraint stars_orders_product_type_check
  check (product_type in ('frame','avatar','construction_boost','currency'));

alter table public.stars_products
  drop constraint if exists stars_products_supported_item_key;
alter table public.stars_products
  add constraint stars_products_supported_item_key
  check (
    (product_type = 'frame' and item_key in ('f3','f4','f5','f6','f7'))
    or (product_type = 'avatar' and item_key in ('a4','a7','a9','a10','a11','a12','a13','a14','a15','a16'))
    or (product_type = 'construction_boost' and item_key in ('build_10','build_25','build_50'))
    or (product_type = 'currency' and item_key = 'coins' and currency_amount > 0)
  );

alter table public.stars_products
  drop constraint if exists stars_products_currency_amount_check;
alter table public.stars_products
  add constraint stars_products_currency_amount_check
  check (
    (product_type = 'currency' and currency_amount is not null and currency_amount > 0)
    or (product_type <> 'currency' and currency_amount is null)
  );

alter table public.stars_orders
  drop constraint if exists stars_orders_currency_amount_check;
alter table public.stars_orders
  add constraint stars_orders_currency_amount_check
  check (
    (product_type = 'currency' and currency_amount is not null and currency_amount > 0)
    or (product_type <> 'currency' and currency_amount is null)
  );

-- Preserve the existing order flow; snapshot the reward so later catalog edits cannot
-- change the amount attached to an already-created invoice.
create or replace function public.create_stars_order(p_product_id text, p_invoice_payload text)
returns jsonb
language plpgsql
security definer
set search_path = public, internal, pg_temp
as $$
declare u uuid := internal.me(); p public.stars_products; o public.stars_orders;
begin
  if u is null then raise exception 'not_authenticated'; end if;
  if p_invoice_payload is null or length(p_invoice_payload)<20 or length(p_invoice_payload)>128 then
    raise exception 'bad_invoice_payload';
  end if;
  perform internal.lock_player(u);
  update public.stars_orders set status='cancelled'
   where user_id=u and status='pending' and created_at <= now()-interval '1 minute';
  if exists(select 1 from public.stars_orders x where x.user_id=u and x.status='pending'
    and x.created_at>now()-interval '1 minute') then raise exception 'stars_order_cooldown'; end if;
  select * into p from public.stars_products where id=p_product_id and enabled;
  if not found then raise exception 'stars_product_unavailable'; end if;
  if p.product_type in ('avatar','frame') and exists (
    select 1 from public.player_unlocks x where x.user_id=u and x.kind=p.product_type
      and x.ref=p.item_key and x.consumed_at is null
  ) then raise exception 'stars_product_already_owned'; end if;
  insert into public.stars_orders(user_id,product_id,product_type,item_key,product_title,
    invoice_payload,stars_price,expires_at,currency_amount)
  values(u,p.id,p.product_type,p.item_key,p.title,p_invoice_payload,p.stars_price,
    now()+interval '30 minutes',p.currency_amount) returning * into o;
  return jsonb_build_object('id',o.id,'invoice_payload',o.invoice_payload,
    'title',o.product_title,'stars_price',o.stars_price,'product_type',o.product_type,
    'item_key',o.item_key,'currency_amount',o.currency_amount);
end;
$$;

create or replace function public.get_stars_products()
returns jsonb language plpgsql stable security definer
set search_path = public, internal, pg_temp
as $$
declare u uuid := internal.me();
begin
  if u is null then raise exception 'not_authenticated'; end if;
  return jsonb_build_object('items',coalesce((
    select jsonb_agg(jsonb_build_object(
      'id',p.id,'title',p.title,'description',p.description,
      'product_type',p.product_type,'item_key',p.item_key,
      'currency_amount',p.currency_amount,'stars_price',p.stars_price,
      'owned',case when p.product_type in ('avatar','frame') then exists(
        select 1 from public.player_unlocks x where x.user_id=u
          and x.kind=p.product_type and x.ref=p.item_key and x.consumed_at is null
      ) else false end
    ) order by p.sort_order,p.id)
    from public.stars_products p where p.enabled
  ),'[]'::jsonb));
end;
$$;

create or replace function public.fulfill_stars_order(
  p_invoice_payload text, p_telegram_user_id bigint, p_currency text,
  p_total_amount integer, p_charge_id text
) returns jsonb
language plpgsql
security definer
set search_path = public, internal, pg_temp
as $$
declare o public.stars_orders; v_user uuid; v_balance bigint;
begin
  if p_charge_id is null or length(p_charge_id)<1 then raise exception 'bad_charge_id'; end if;
  select * into o from public.stars_orders where invoice_payload=p_invoice_payload for update;
  if not found then raise exception 'stars_order_not_found'; end if;
  select id into v_user from public.profiles where tg_id=p_telegram_user_id;
  if v_user is null or v_user<>o.user_id then raise exception 'stars_user_mismatch'; end if;
  if p_currency<>'XTR' or p_total_amount<>o.stars_price then raise exception 'stars_amount_mismatch'; end if;
  if o.status='paid' then
    if o.telegram_payment_charge_id=p_charge_id and o.fulfilled_at is not null then
      return jsonb_build_object('ok',true,'already_fulfilled',true);
    end if;
    raise exception 'stars_order_already_paid';
  end if;
  if o.status<>'pending' then raise exception 'stars_order_not_pending'; end if;
  if o.expires_at<=now() then raise exception 'stars_order_expired'; end if;

  update public.stars_orders set status='paid',telegram_payment_charge_id=p_charge_id,paid_at=now()
    where id=o.id;

  if o.product_type='currency' then
    if o.currency_amount is null or o.currency_amount<=0 then raise exception 'stars_currency_reward_invalid'; end if;
    perform internal.lock_player(o.user_id);
    update public.player_state set balance=balance+o.currency_amount,updated_at=now()
      where user_id=o.user_id returning balance into v_balance;
    if not found then raise exception 'player_state_not_found'; end if;
    insert into public.transactions(user_id,kind,amount,counts_as_earned,ref)
      values(o.user_id,'stars_currency',o.currency_amount,false,o.id::text);
  else
    if o.product_type='construction_boost' or not exists (
      select 1 from public.player_unlocks x where x.user_id=o.user_id
        and x.kind=o.product_type and x.ref=o.item_key and x.consumed_at is null
    ) then
      insert into public.player_unlocks(user_id,kind,ref,source)
        values(o.user_id,o.product_type,o.item_key,'telegram_stars');
    end if;
  end if;
  update public.stars_orders set fulfilled_at=now() where id=o.id;
  return jsonb_build_object('ok',true,'already_fulfilled',false,
    'product_type',o.product_type,'item_key',o.item_key,
    'currency_amount',o.currency_amount,'balance',v_balance);
end;
$$;

create or replace function public.admin_stars_currency_product_save(
  p_id text,p_title text,p_description text,p_currency_amount bigint,
  p_stars_price integer,p_enabled boolean,p_sort_order integer,
  p_reason text,p_request_id uuid
) returns jsonb language plpgsql security definer
set search_path = public, internal, pg_temp
as $$
declare v_item jsonb;
begin
  if internal.admin_actor_role() not in ('owner','admin') then raise exception 'admin_forbidden'; end if;
  if length(trim(coalesce(p_reason,'')))<3 or p_request_id is null then raise exception 'reason_required'; end if;
  if coalesce(trim(p_id),'')='' or coalesce(trim(p_title),'')='' or
    p_currency_amount is null or p_currency_amount<1 or p_stars_price is null or p_stars_price<1 then
    raise exception 'bad_request';
  end if;
  insert into public.stars_products(id,title,description,product_type,item_key,currency_amount,
    stars_price,enabled,sort_order,updated_at)
  values(trim(p_id),trim(p_title),coalesce(p_description,''),'currency','coins',
    p_currency_amount,p_stars_price,coalesce(p_enabled,false),coalesce(p_sort_order,0),now())
  on conflict(id) do update set title=excluded.title,description=excluded.description,
    product_type='currency',item_key='coins',currency_amount=excluded.currency_amount,
    stars_price=excluded.stars_price,enabled=excluded.enabled,sort_order=excluded.sort_order,updated_at=now()
  returning to_jsonb(stars_products.*) into v_item;
  insert into public.admin_audit_log(admin_user_id,action,reason,metadata)
    values(auth.uid(),'stars_currency_product_save',p_reason,
      jsonb_build_object('id',p_id,'request_id',p_request_id,'item',v_item));
  return jsonb_build_object('ok',true,'item',v_item);
end;
$$;

revoke all on function public.admin_stars_currency_product_save(text,text,text,bigint,integer,boolean,integer,text,uuid) from public,anon;
grant execute on function public.admin_stars_currency_product_save(text,text,text,bigint,integer,boolean,integer,text,uuid) to authenticated;
