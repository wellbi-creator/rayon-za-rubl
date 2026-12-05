-- Partner task review workflow and secure Telegram Stars fulfillment.
-- This migration is intentionally committed to the draft PR only; it is not applied to production.

create table if not exists public.partner_task_submissions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  task_id text not null references public.partner_tasks(id) on delete cascade,
  proof_text text not null default '',
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  submitted_at timestamptz not null default now(),
  reviewed_at timestamptz,
  reviewed_by uuid references auth.users(id),
  review_reason text,
  unique (user_id, task_id),
  check (length(proof_text) <= 1000)
);

create index if not exists partner_task_submissions_queue_idx
  on public.partner_task_submissions(status, submitted_at);

alter table public.partner_task_submissions enable row level security;
revoke all on public.partner_task_submissions from anon, authenticated;

create table if not exists public.stars_orders (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  product_id text not null references public.stars_products(id) on delete restrict,
  product_type text not null check (product_type in ('frame','avatar','construction_boost')),
  item_key text not null,
  product_title text not null,
  invoice_payload text not null unique,
  stars_price integer not null check (stars_price > 0),
  status text not null default 'pending' check (status in ('pending','paid','cancelled')),
  expires_at timestamptz not null default (now() + interval '30 minutes'),
  telegram_payment_charge_id text unique,
  created_at timestamptz not null default now(),
  paid_at timestamptz,
  fulfilled_at timestamptz
);

create index if not exists stars_orders_user_created_idx
  on public.stars_orders(user_id, created_at desc);

alter table public.stars_orders enable row level security;
revoke all on public.stars_orders from anon, authenticated;

-- Only these keys map to cosmetics/boosts that the game can actually equip or consume.
alter table public.stars_products
  add constraint stars_products_supported_item_key
  check (
    (product_type = 'frame' and item_key in ('f3','f4','f5','f6','f7'))
    or (product_type = 'avatar' and item_key in ('a4','a7','a9','a10','a11','a12','a13','a14','a15','a16'))
    or (product_type = 'construction_boost' and item_key in ('build_10','build_25','build_50'))
  );

create unique index if not exists player_unlocks_paid_cosmetic_once
  on public.player_unlocks(user_id, kind, ref)
  where source = 'telegram_stars' and consumed_at is null and kind in ('avatar','frame');

create or replace function public.get_partner_tasks()
returns jsonb
language plpgsql
stable
security definer
set search_path = public, internal, pg_temp
as $$
declare u uuid := internal.me();
begin
  if u is null then raise exception 'not_authenticated'; end if;
  return jsonb_build_object('items', coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', t.id, 'partner_name', t.partner_name, 'title', t.title,
      'description', t.description, 'instructions', t.instructions,
      'target_url', t.target_url, 'reward_rub', t.reward_rub,
      'submission_status', s.status, 'submitted_at', s.submitted_at,
      'review_reason', case when s.status = 'rejected' then s.review_reason else null end
    ) order by t.sort_order, t.id)
    from public.partner_tasks t
    left join public.partner_task_submissions s on s.task_id=t.id and s.user_id=u
    where t.enabled
  ), '[]'::jsonb));
end;
$$;

create or replace function public.submit_partner_task(p_task_id text, p_proof_text text default '')
returns jsonb
language plpgsql
security definer
set search_path = public, internal, pg_temp
as $$
declare u uuid := internal.me(); v_status text;
begin
  if u is null then raise exception 'not_authenticated'; end if;
  if length(coalesce(p_proof_text,'')) > 1000 then raise exception 'proof_too_long'; end if;
  perform internal.lock_player(u);
  if not exists (select 1 from public.partner_tasks where id=p_task_id and enabled) then
    raise exception 'partner_task_unavailable';
  end if;
  select status into v_status from public.partner_task_submissions
   where user_id=u and task_id=p_task_id for update;
  if v_status = 'approved' then raise exception 'partner_task_already_approved'; end if;
  if v_status = 'pending' then raise exception 'partner_task_already_pending'; end if;
  insert into public.partner_task_submissions(user_id,task_id,proof_text,status,submitted_at,reviewed_at,reviewed_by,review_reason)
  values(u,p_task_id,coalesce(p_proof_text,''),'pending',now(),null,null,null)
  on conflict(user_id,task_id) do update set
    proof_text=excluded.proof_text,status='pending',submitted_at=now(),
    reviewed_at=null,reviewed_by=null,review_reason=null;
  return jsonb_build_object('ok',true,'status','pending');
end;
$$;

create or replace function public.admin_partner_task_submissions_list(p_limit integer default 50)
returns jsonb
language plpgsql
stable
security definer
set search_path = public, internal, pg_temp
as $$
begin
  if internal.admin_actor_role() not in ('owner','admin') then raise exception 'admin_forbidden'; end if;
  return jsonb_build_object('items',coalesce((
    select jsonb_agg(x order by x.submitted_at)
    from (
      select s.id,s.task_id,s.proof_text,s.status,s.submitted_at,s.review_reason,
        t.partner_name,t.title as task_title,t.reward_rub,
        p.display_name,p.username,p.first_name,p.tg_id
      from public.partner_task_submissions s
      join public.partner_tasks t on t.id=s.task_id
      join public.profiles p on p.id=s.user_id
      where s.status='pending'
      order by s.submitted_at
      limit greatest(1,least(coalesce(p_limit,50),100))
    ) x
  ),'[]'::jsonb));
end;
$$;

create or replace function public.admin_partner_task_submission_review(
  p_submission_id uuid, p_approve boolean, p_reason text, p_request_id uuid
) returns jsonb
language plpgsql
security definer
set search_path = public, internal, pg_temp
as $$
declare s public.partner_task_submissions; t public.partner_tasks; v_balance bigint;
begin
  if internal.admin_actor_role() not in ('owner','admin') then raise exception 'admin_forbidden'; end if;
  if length(trim(coalesce(p_reason,''))) < 3 or p_request_id is null then raise exception 'reason_required'; end if;
  select * into s from public.partner_task_submissions where id=p_submission_id for update;
  if not found then raise exception 'submission_not_found'; end if;
  if s.status <> 'pending' then raise exception 'submission_already_reviewed'; end if;
  select * into t from public.partner_tasks where id=s.task_id;
  if not found then raise exception 'partner_task_not_found'; end if;
  if p_approve then
    perform internal.lock_player(s.user_id);
    update public.player_state
      set balance=balance+t.reward_rub,
          lifetime_earned=lifetime_earned+t.reward_rub,
          updated_at=now()
      where user_id=s.user_id
      returning balance into v_balance;
    if not found then raise exception 'player_state_not_found'; end if;
    insert into public.transactions(user_id,kind,amount,counts_as_earned,ref)
      values(s.user_id,'partner_task',t.reward_rub,true,t.id);
  end if;
  update public.partner_task_submissions
    set status=case when p_approve then 'approved' else 'rejected' end,
        reviewed_at=now(),reviewed_by=auth.uid(),review_reason=trim(p_reason)
    where id=s.id;
  insert into public.admin_audit_log(admin_user_id,target_user_id,action,reason,metadata)
    values(auth.uid(),s.user_id,'partner_task_submission_review',trim(p_reason),
      jsonb_build_object('submission_id',s.id,'task_id',s.task_id,'approved',p_approve,
        'reward_rub',case when p_approve then t.reward_rub else 0 end,'request_id',p_request_id));
  return jsonb_build_object('ok',true,'status',case when p_approve then 'approved' else 'rejected' end,
    'reward_rub',case when p_approve then t.reward_rub else 0 end,'balance',v_balance);
end;
$$;

create or replace function public.get_stars_products()
returns jsonb
language plpgsql
stable
security definer
set search_path = public, internal, pg_temp
as $$
declare u uuid := internal.me();
begin
  if u is null then raise exception 'not_authenticated'; end if;
  return jsonb_build_object('items',coalesce((
    select jsonb_agg(jsonb_build_object(
      'id',p.id,'title',p.title,'description',p.description,
      'product_type',p.product_type,'item_key',p.item_key,
      'stars_price',p.stars_price,'owned',exists(
        select 1 from public.player_unlocks x
        where x.user_id=u and x.kind=p.product_type and x.ref=p.item_key and x.consumed_at is null
      )
    ) order by p.sort_order,p.id)
    from public.stars_products p where p.enabled
  ),'[]'::jsonb));
end;
$$;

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
  select * into p from public.stars_products where id=p_product_id and enabled;
  if not found then raise exception 'stars_product_unavailable'; end if;
  if p.product_type in ('avatar','frame') and exists (
    select 1 from public.player_unlocks x
    where x.user_id=u and x.kind=p.product_type and x.ref=p.item_key and x.consumed_at is null
  ) then raise exception 'stars_product_already_owned'; end if;
  if exists (
    select 1 from public.stars_orders x
    where x.user_id=u and x.product_type=p.product_type and x.item_key=p.item_key
      and x.status='pending' and x.expires_at>now()
  ) then raise exception 'stars_order_pending'; end if;
  insert into public.stars_orders(user_id,product_id,product_type,item_key,product_title,invoice_payload,stars_price)
  values(u,p.id,p.product_type,p.item_key,p.title,p_invoice_payload,p.stars_price)
  returning * into o;
  return jsonb_build_object('id',o.id,'invoice_payload',o.invoice_payload,
    'title',o.product_title,'stars_price',o.stars_price,'product_type',o.product_type,'item_key',o.item_key);
end;
$$;

create or replace function public.get_my_stars_orders()
returns jsonb
language plpgsql
stable
security definer
set search_path = public, internal, pg_temp
as $$
declare u uuid := internal.me();
begin
  if u is null then raise exception 'not_authenticated'; end if;
  return jsonb_build_object('items',coalesce((
    select jsonb_agg(jsonb_build_object(
      'id',id,'product_id',product_id,'product_type',product_type,'item_key',item_key,
      'product_title',product_title,'stars_price',stars_price,'status',status,'created_at',created_at,'paid_at',paid_at
    ) order by created_at desc)
    from public.stars_orders where user_id=u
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
declare o public.stars_orders; v_user uuid;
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
  if o.expires_at <= now() then raise exception 'stars_order_expired'; end if;
  update public.stars_orders set status='paid',telegram_payment_charge_id=p_charge_id,paid_at=now()
    where id=o.id;
  if o.product_type='construction_boost' or not exists (
    select 1 from public.player_unlocks x
    where x.user_id=o.user_id and x.kind=o.product_type and x.ref=o.item_key and x.consumed_at is null
  ) then
    insert into public.player_unlocks(user_id,kind,ref,source)
      values(o.user_id,o.product_type,o.item_key,'telegram_stars');
  end if;
  update public.stars_orders set fulfilled_at=now() where id=o.id;
  return jsonb_build_object('ok',true,'already_fulfilled',false,'product_type',o.product_type,'item_key',o.item_key);
end;
$$;

-- A paid construction booster is consumed once, on the next repair started.
create or replace function public.start_work(p_work text)
returns jsonb
language plpgsql
security definer
set search_path to 'public','internal'
as $function$
declare
  u uuid := internal.me();
  w public.cat_works;
  lvl integer;
  secs integer;
  base_secs integer;
  ends timestamptz;
  boost public.player_unlocks;
  boost_pct integer := 0;
begin
  perform internal.lock_player(u);
  perform internal.finish_due(u);
  select * into w from public.cat_works where id=p_work;
  if not found then raise exception 'unknown_work'; end if;
  if not exists(select 1 from public.player_properties where user_id=u and property_id=w.property_id) then raise exception 'not_owner'; end if;
  if exists(select 1 from public.player_works where user_id=u and work_id=p_work) then raise exception 'already_started'; end if;
  if w.requires is not null and not exists(select 1 from public.player_works where user_id=u and work_id=w.requires and status='done') then raise exception 'locked'; end if;
  select level into lvl from public.player_tools where user_id=u and tool_id=w.tool;
  if lvl is null then raise exception 'no_tool'; end if;
  perform internal.spend(u,w.cost,'repair',p_work,true);
  base_secs := round(w.minutes*60*(1-(array[0,0.15,0.30,0.45,0.60])[lvl]));
  select * into boost from public.player_unlocks
    where user_id=u and kind='construction_boost' and consumed_at is null
    order by case ref when 'build_50' then 3 when 'build_25' then 2 when 'build_10' then 1 else 0 end desc, created_at
    limit 1 for update skip locked;
  if found then
    boost_pct := case boost.ref when 'build_50' then 50 when 'build_25' then 25 when 'build_10' then 10 else 0 end;
  end if;
  secs := greatest(1,ceil(base_secs*(100-boost_pct)/100.0)::integer);
  ends := now()+make_interval(secs=>secs);
  insert into public.player_works(user_id,work_id,status,started_at,ends_at,cost_paid)
    values(u,p_work,'running',now(),ends,w.cost);
  if boost.id is not null then
    update public.player_unlocks set consumed_at=now() where id=boost.id and consumed_at is null;
  end if;
  return jsonb_build_object('ends_at',ends,'base_seconds',base_secs,'seconds',secs,'boost_percent',boost_pct);
end
$function$;

revoke all on function public.get_partner_tasks() from public, anon;
revoke all on function public.submit_partner_task(text,text) from public, anon;
revoke all on function public.admin_partner_task_submissions_list(integer) from public, anon;
revoke all on function public.admin_partner_task_submission_review(uuid,boolean,text,uuid) from public, anon;
revoke all on function public.get_stars_products() from public, anon;
revoke all on function public.create_stars_order(text,text) from public, anon;
revoke all on function public.get_my_stars_orders() from public, anon;
revoke all on function public.fulfill_stars_order(text,bigint,text,integer,text) from public, anon, authenticated;

grant execute on function public.get_partner_tasks() to authenticated;
grant execute on function public.submit_partner_task(text,text) to authenticated;
grant execute on function public.admin_partner_task_submissions_list(integer) to authenticated;
grant execute on function public.admin_partner_task_submission_review(uuid,boolean,text,uuid) to authenticated;
grant execute on function public.get_stars_products() to authenticated;
grant execute on function public.create_stars_order(text,text) to authenticated;
grant execute on function public.get_my_stars_orders() to authenticated;
grant execute on function public.fulfill_stars_order(text,bigint,text,integer,text) to service_role;

revoke all on function public.start_work(text) from public, anon;
grant execute on function public.start_work(text) to authenticated;


create or replace function public.cancel_stars_order(p_invoice_payload text)
returns boolean
language plpgsql
security definer
set search_path = public, internal, pg_temp
as $$
declare u uuid := internal.me();
begin
  if u is null then raise exception 'not_authenticated'; end if;
  update public.stars_orders set status='cancelled'
    where invoice_payload=p_invoice_payload and user_id=u and status='pending';
  return found;
end;
$$;

revoke all on function public.cancel_stars_order(text) from public, anon;
grant execute on function public.cancel_stars_order(text) to authenticated;
