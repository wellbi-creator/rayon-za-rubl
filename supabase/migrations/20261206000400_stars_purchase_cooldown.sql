-- Limit Telegram Stars purchase attempts to one per player per minute.
create or replace function public.create_stars_order(p_product_id text, p_invoice_payload text)
returns jsonb
language plpgsql
security definer
set search_path = public, internal, pg_temp
as $$
declare
  u uuid := internal.me();
  p public.stars_products;
  o public.stars_orders;
begin
  if u is null then raise exception 'not_authenticated'; end if;
  if p_invoice_payload is null or length(p_invoice_payload)<20 or length(p_invoice_payload)>128 then
    raise exception 'bad_invoice_payload';
  end if;
  perform internal.lock_player(u);

  update public.stars_orders
     set status='cancelled'
   where user_id=u and status='pending'
     and created_at <= now() - interval '1 minute';

  if exists (
    select 1 from public.stars_orders x
     where x.user_id=u and x.status='pending'
       and x.created_at > now() - interval '1 minute'
  ) then
    raise exception 'stars_order_cooldown';
  end if;

  select * into p from public.stars_products where id=p_product_id and enabled;
  if not found then raise exception 'stars_product_unavailable'; end if;
  if p.product_type in ('avatar','frame') and exists (
    select 1 from public.player_unlocks x
     where x.user_id=u and x.kind=p.product_type and x.ref=p.item_key
       and x.consumed_at is null
  ) then raise exception 'stars_product_already_owned'; end if;

  insert into public.stars_orders(
    user_id,product_id,product_type,item_key,product_title,invoice_payload,stars_price,expires_at
  )
  values(
    u,p.id,p.product_type,p.item_key,p.title,p_invoice_payload,p.stars_price,now()+interval '30 minutes'
  )
  returning * into o;

  return jsonb_build_object(
    'id',o.id,'invoice_payload',o.invoice_payload,'title',o.product_title,
    'stars_price',o.stars_price,'product_type',o.product_type,'item_key',o.item_key
  );
end;
$$;