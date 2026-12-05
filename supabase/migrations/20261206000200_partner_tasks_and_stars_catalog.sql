-- Partner tasks and Telegram Stars catalog (phase 1).
-- This migration only creates admin-managed catalog data. It does NOT process payments
-- or award paid items; Telegram payment verification is a separate server phase.

create table if not exists public.partner_tasks (
  id text primary key,
  partner_name text not null,
  title text not null,
  description text not null default '',
  instructions text not null default '',
  target_url text not null,
  reward_rub bigint not null default 0 check (reward_rub >= 0),
  enabled boolean not null default false,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.stars_products (
  id text primary key,
  title text not null,
  description text not null default '',
  product_type text not null check (product_type in ('frame','avatar','construction_boost')),
  item_key text not null,
  stars_price integer not null check (stars_price > 0),
  enabled boolean not null default false,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists partner_tasks_enabled_sort_idx
  on public.partner_tasks (enabled, sort_order, id);
create index if not exists stars_products_enabled_sort_idx
  on public.stars_products (enabled, sort_order, id);

alter table public.partner_tasks enable row level security;
alter table public.stars_products enable row level security;

revoke all on public.partner_tasks from anon, authenticated;
revoke all on public.stars_products from anon, authenticated;

create or replace function public.admin_partner_tasks_list()
returns jsonb language plpgsql stable security definer
set search_path = public, internal, pg_temp
as $$
begin
  if internal.admin_actor_role() not in ('owner','admin') then
    raise exception 'admin_forbidden';
  end if;
  return jsonb_build_object('items',
    coalesce((select jsonb_agg(to_jsonb(t) order by sort_order,id) from public.partner_tasks t),'[]'::jsonb));
end;
$$;

create or replace function public.admin_partner_task_save(
  p_id text, p_partner_name text, p_title text, p_description text,
  p_instructions text, p_target_url text, p_reward_rub bigint,
  p_enabled boolean, p_sort_order integer, p_reason text, p_request_id uuid
) returns jsonb language plpgsql security definer
set search_path = public, internal, pg_temp
as $$
declare v_item jsonb;
begin
  if internal.admin_actor_role() not in ('owner','admin') then raise exception 'admin_forbidden'; end if;
  if length(trim(coalesce(p_reason,''))) < 3 or p_request_id is null then raise exception 'reason_required'; end if;
  if coalesce(trim(p_id),'') = '' or coalesce(trim(p_partner_name),'') = ''
     or coalesce(trim(p_title),'') = '' or coalesce(trim(p_target_url),'') = ''
     or p_reward_rub < 0 then raise exception 'bad_request'; end if;
  if p_target_url !~ '^https://[^[:space:]]+$' then raise exception 'https_url_required'; end if;
  insert into public.partner_tasks(id,partner_name,title,description,instructions,target_url,reward_rub,enabled,sort_order,updated_at)
  values(trim(p_id),trim(p_partner_name),trim(p_title),coalesce(p_description,''),coalesce(p_instructions,''),
         trim(p_target_url),p_reward_rub,coalesce(p_enabled,false),coalesce(p_sort_order,0),now())
  on conflict(id) do update set partner_name=excluded.partner_name,title=excluded.title,
    description=excluded.description,instructions=excluded.instructions,target_url=excluded.target_url,
    reward_rub=excluded.reward_rub,enabled=excluded.enabled,sort_order=excluded.sort_order,updated_at=now()
  returning to_jsonb(partner_tasks.*) into v_item;
  insert into public.admin_audit_log(admin_user_id,action,reason,metadata)
  values(auth.uid(),'partner_task_save',p_reason,jsonb_build_object('id',p_id,'request_id',p_request_id,'item',v_item));
  return jsonb_build_object('ok',true,'item',v_item);
end;
$$;

create or replace function public.admin_partner_task_delete(
  p_id text, p_reason text, p_request_id uuid
) returns jsonb language plpgsql security definer
set search_path = public, internal, pg_temp
as $$
declare v_item jsonb;
begin
  if internal.admin_actor_role() not in ('owner','admin') then raise exception 'admin_forbidden'; end if;
  if length(trim(coalesce(p_reason,''))) < 3 or p_request_id is null then raise exception 'reason_required'; end if;
  delete from public.partner_tasks where id=p_id returning to_jsonb(partner_tasks.*) into v_item;
  if v_item is null then raise exception 'partner_task_not_found'; end if;
  insert into public.admin_audit_log(admin_user_id,action,reason,metadata)
  values(auth.uid(),'partner_task_delete',p_reason,jsonb_build_object('id',p_id,'request_id',p_request_id,'before',v_item));
  return jsonb_build_object('ok',true);
end;
$$;

create or replace function public.admin_stars_products_list()
returns jsonb language plpgsql stable security definer
set search_path = public, internal, pg_temp
as $$
begin
  if internal.admin_actor_role() not in ('owner','admin') then raise exception 'admin_forbidden'; end if;
  return jsonb_build_object('items',
    coalesce((select jsonb_agg(to_jsonb(t) order by sort_order,id) from public.stars_products t),'[]'::jsonb));
end;
$$;

create or replace function public.admin_stars_product_save(
  p_id text, p_title text, p_description text, p_product_type text,
  p_item_key text, p_stars_price integer, p_enabled boolean,
  p_sort_order integer, p_reason text, p_request_id uuid
) returns jsonb language plpgsql security definer
set search_path = public, internal, pg_temp
as $$
declare v_item jsonb;
begin
  if internal.admin_actor_role() not in ('owner','admin') then raise exception 'admin_forbidden'; end if;
  if length(trim(coalesce(p_reason,''))) < 3 or p_request_id is null then raise exception 'reason_required'; end if;
  if coalesce(trim(p_id),'')='' or coalesce(trim(p_title),'')='' or coalesce(trim(p_item_key),'')=''
     or p_product_type not in ('frame','avatar','construction_boost')
     or p_stars_price is null or p_stars_price < 1 then raise exception 'bad_request'; end if;
  insert into public.stars_products(id,title,description,product_type,item_key,stars_price,enabled,sort_order,updated_at)
  values(trim(p_id),trim(p_title),coalesce(p_description,''),p_product_type,trim(p_item_key),
         p_stars_price,coalesce(p_enabled,false),coalesce(p_sort_order,0),now())
  on conflict(id) do update set title=excluded.title,description=excluded.description,
    product_type=excluded.product_type,item_key=excluded.item_key,stars_price=excluded.stars_price,
    enabled=excluded.enabled,sort_order=excluded.sort_order,updated_at=now()
  returning to_jsonb(stars_products.*) into v_item;
  insert into public.admin_audit_log(admin_user_id,action,reason,metadata)
  values(auth.uid(),'stars_product_save',p_reason,jsonb_build_object('id',p_id,'request_id',p_request_id,'item',v_item));
  return jsonb_build_object('ok',true,'item',v_item);
end;
$$;

create or replace function public.admin_stars_product_delete(
  p_id text, p_reason text, p_request_id uuid
) returns jsonb language plpgsql security definer
set search_path = public, internal, pg_temp
as $$
declare v_item jsonb;
begin
  if internal.admin_actor_role() not in ('owner','admin') then raise exception 'admin_forbidden'; end if;
  if length(trim(coalesce(p_reason,''))) < 3 or p_request_id is null then raise exception 'reason_required'; end if;
  delete from public.stars_products where id=p_id returning to_jsonb(stars_products.*) into v_item;
  if v_item is null then raise exception 'stars_product_not_found'; end if;
  insert into public.admin_audit_log(admin_user_id,action,reason,metadata)
  values(auth.uid(),'stars_product_delete',p_reason,jsonb_build_object('id',p_id,'request_id',p_request_id,'before',v_item));
  return jsonb_build_object('ok',true);
end;
$$;

revoke all on function public.admin_partner_tasks_list() from public, anon;
revoke all on function public.admin_partner_task_save(text,text,text,text,text,text,bigint,boolean,integer,text,uuid) from public, anon;
revoke all on function public.admin_partner_task_delete(text,text,uuid) from public, anon;
revoke all on function public.admin_stars_products_list() from public, anon;
revoke all on function public.admin_stars_product_save(text,text,text,text,text,integer,boolean,integer,text,uuid) from public, anon;
revoke all on function public.admin_stars_product_delete(text,text,uuid) from public, anon;
grant execute on function public.admin_partner_tasks_list() to authenticated;
grant execute on function public.admin_partner_task_save(text,text,text,text,text,text,bigint,boolean,integer,text,uuid) to authenticated;
grant execute on function public.admin_partner_task_delete(text,text,uuid) to authenticated;
grant execute on function public.admin_stars_products_list() to authenticated;
grant execute on function public.admin_stars_product_save(text,text,text,text,text,integer,boolean,integer,text,uuid) to authenticated;
grant execute on function public.admin_stars_product_delete(text,text,uuid) to authenticated;
