-- Admin object builder: safe drafts, publishing and soft deactivation.
-- Existing player ownership and progress are preserved; catalog rows are never hard-deleted.

alter table public.cat_properties add column if not exists is_active boolean not null default true;
alter table public.cat_business add column if not exists is_active boolean not null default true;
alter table public.cat_business add column if not exists icon text not null default '🏬';
alter table public.cat_business add column if not exists description text not null default '';
alter table public.cat_cars add column if not exists is_active boolean not null default true;
alter table public.cat_cars add column if not exists color text not null default '#4b83ff';
alter table public.cat_cars add column if not exists body_style text not null default 's';

update public.cat_business set
 icon=case id when 'kiosk' then '🏪' when 'pick' then '📮' when 'work' then '🔧' when 'shop' then '🛒' when 'cafe' then '☕' else icon end,
 description=case id when 'kiosk' then 'Пресса, вода, семечки.' when 'pick' then 'Посылки со всего города.' when 'work' then 'Ремонт всего подряд.' when 'shop' then 'Хлеб, молоко, пельмени.' when 'cafe' then 'Пирожки и чай из самовара.' else description end;

update public.cat_cars set
 color=case id when 'c1' then '#e8c547' when 'c2' then '#c0392b' when 'c3' then '#3498db' when 'c4' then '#16a085' when 'c5' then '#2c3e50' when 'c6' then '#34495e' when 'c7' then '#6b8e23' when 'c8' then '#a0522d' when 'c9' then '#e74c3c' when 'c10' then '#f39c12' when 'c11' then '#ecf0f1' when 'c12' then '#8e44ad' else color end,
 body_style=case id when 'c1' then 'h' when 'c2' then 's' when 'c3' then 's' when 'c4' then 'v' when 'c5' then 's' when 'c6' then 'v' when 'c7' then 'v' when 'c8' then 'v' when 'c9' then 'c' when 'c10' then 'c' when 'c11' then 's' when 'c12' then 'v' else body_style end;

create table if not exists public.admin_object_drafts (
 id uuid primary key default gen_random_uuid(),
 object_type text not null check (object_type in ('house','garage','business','car')),
 object_id text not null,
 payload jsonb not null check (jsonb_typeof(payload)='object'),
 status text not null default 'draft' check (status in ('draft','published')),
 created_by uuid not null references auth.users(id),
 updated_by uuid not null references auth.users(id),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 published_at timestamptz,
 unique(object_type,object_id)
);

create or replace function internal.guard_garage_tier_change()
returns trigger language plpgsql
set search_path to 'public','pg_temp'
as $function$
begin
 if old.kind='garage' and new.kind='garage' and old.tier is distinct from new.tier then
  raise exception 'garage_tier_immutable';
 end if;
 return new;
end;
$function$;
revoke all on function internal.guard_garage_tier_change() from public,anon,authenticated;
drop trigger if exists cat_properties_guard_garage_tier on public.cat_properties;
create trigger cat_properties_guard_garage_tier
before update of kind,tier on public.cat_properties
for each row execute function internal.guard_garage_tier_change();

alter table public.admin_object_drafts enable row level security;
revoke all on table public.admin_object_drafts from public,anon,authenticated;

create or replace function public.admin_object_list()
returns jsonb language plpgsql stable security definer
set search_path to 'public','internal','pg_temp'
as $function$
declare v_role text; v_items jsonb;
begin
 v_role:=internal.admin_actor_role();
 if v_role not in ('owner','admin') then raise exception 'admin_forbidden'; end if;
 select coalesce(jsonb_agg(to_jsonb(x) order by x.object_type,x.object_id,x.status),'[]'::jsonb)
 into v_items
 from (
  select 'house'::text as object_type,p.id as object_id,p.name,
   case when p.is_active then 'published' else 'disabled' end as status,
   to_jsonb(p)||jsonb_build_object('works',coalesce((
    select jsonb_agg(jsonb_build_object('id',w.id,'name',w.name,'description',w.description,'cost',w.cost,'minutes',w.minutes,'tool',w.tool,'xp',w.xp,'requires',w.requires,'sort',w.sort) order by w.sort,w.id)
    from public.cat_works w where w.property_id=p.id
   ),'[]'::jsonb)) as payload
  from public.cat_properties p where p.kind='house' and p.is_story=false
  union all
  select 'garage',p.id,p.name,case when p.is_active then 'published' else 'disabled' end,
   to_jsonb(p)||jsonb_build_object('works',coalesce((
    select jsonb_agg(jsonb_build_object('id',w.id,'name',w.name,'description',w.description,'cost',w.cost,'minutes',w.minutes,'tool',w.tool,'xp',w.xp,'requires',w.requires,'sort',w.sort) order by w.sort,w.id)
    from public.cat_works w where w.property_id=p.id
   ),'[]'::jsonb))
  from public.cat_properties p where p.kind='garage'
  union all
  select 'business',b.id,b.name,case when b.is_active then 'published' else 'disabled' end,to_jsonb(b) from public.cat_business b
  union all
  select 'car',c.id,c.name,case when c.is_active then 'published' else 'disabled' end,to_jsonb(c) from public.cat_cars c
  union all
  select d.object_type,d.object_id,coalesce(d.payload->>'name',d.object_id),'draft'::text,d.payload
  from public.admin_object_drafts d where d.status='draft'
 ) x;
 return jsonb_build_object('items',v_items);
end;
$function$;

create or replace function public.admin_object_save_draft(p_object_type text,p_payload jsonb,p_reason text,p_request_id uuid)
returns jsonb language plpgsql security definer
set search_path to 'public','internal','pg_temp'
as $function$
declare
 v_role text; v_id text; v_name text; v_work jsonb; v_work_id text;
 v_work_count integer:=0; v_existing_kind text;
begin
 v_role:=internal.admin_actor_role();
 if v_role not in ('owner','admin') then raise exception 'admin_forbidden'; end if;
 if length(trim(coalesce(p_reason,'')))<3 then raise exception 'reason_required'; end if;
 if p_request_id is null or p_payload is null or jsonb_typeof(p_payload)<>'object' then raise exception 'bad_request'; end if;
 if p_object_type not in ('house','garage','business','car') then raise exception 'bad_object_type'; end if;
 v_id:=lower(trim(coalesce(p_payload->>'id','')));
 v_name:=trim(coalesce(p_payload->>'name',''));
 if v_id !~ '^[a-z][a-z0-9_]{1,39}$' then raise exception 'bad_object_id'; end if;
 if length(v_name)<2 or length(v_name)>80 then raise exception 'bad_object_name'; end if;
 if (p_payload->>'id') is distinct from v_id then raise exception 'bad_object_id'; end if;

 if p_object_type in ('house','garage') then
  select kind into v_existing_kind from public.cat_properties where id=v_id;
  if found and v_existing_kind is distinct from p_object_type then raise exception 'object_type_immutable'; end if;
  if p_object_type='house' then
   if coalesce(p_payload->>'tier','') not in ('old','std','adv') then raise exception 'bad_house_tier'; end if;
   if coalesce((p_payload->>'price')::bigint,-1)<0 or (p_payload->>'price')::bigint>1000000000000 then raise exception 'bad_price'; end if;
   if coalesce((p_payload->>'flats')::integer,0)<1 or (p_payload->>'flats')::integer>1000 then raise exception 'bad_flats'; end if;
   if coalesce((p_payload->>'rent_per_hour')::bigint,0)<0 or (p_payload->>'rent_per_hour')::bigint>1000000000 then raise exception 'bad_rent'; end if;
   if jsonb_typeof(p_payload->'works')<>'array' or jsonb_array_length(p_payload->'works')<1 or jsonb_array_length(p_payload->'works')>50 then raise exception 'house_requires_works'; end if;
   for v_work in select value from jsonb_array_elements(p_payload->'works') loop
    v_work_count:=v_work_count+1; v_work_id:=lower(trim(coalesce(v_work->>'id','')));
    if v_work_id !~ '^[a-z][a-z0-9_]{1,39}$' then raise exception 'bad_work_id'; end if;
    if length(trim(coalesce(v_work->>'name','')))<2 or length(coalesce(v_work->>'name',''))>100 then raise exception 'bad_work_name'; end if;
    if coalesce((v_work->>'cost')::bigint,0)<1 or (v_work->>'cost')::bigint>1000000000 then raise exception 'bad_work_cost'; end if;
    if coalesce((v_work->>'minutes')::integer,0)<1 or (v_work->>'minutes')::integer>10080 then raise exception 'bad_work_minutes'; end if;
    if coalesce((v_work->>'xp')::integer,0)<0 or (v_work->>'xp')::integer>100000 then raise exception 'bad_work_xp'; end if;
    if not exists(select 1 from public.cat_tools t where t.id=v_work->>'tool') then raise exception 'bad_work_tool'; end if;
    if exists(select 1 from public.cat_works w where w.id=v_work_id and w.property_id<>v_id) then raise exception 'work_id_in_use'; end if;
   end loop;
   if v_work_count=0 then raise exception 'house_requires_works'; end if;
  else
   if length(v_id)>30 then raise exception 'garage_id_too_long'; end if;
   if coalesce(p_payload->>'tier','') not in ('n','u','a') then raise exception 'bad_garage_tier'; end if;
   if coalesce((p_payload->>'slots')::integer,0)<>(case p_payload->>'tier' when 'n' then 1 when 'u' then 2 when 'a' then 3 else 0 end) then raise exception 'bad_garage_slots'; end if;
   if coalesce((p_payload->>'price')::bigint,0)<1 or (p_payload->>'price')::bigint>1000000000000 then raise exception 'bad_price'; end if;
  end if;
 elsif p_object_type='business' then
  if coalesce((p_payload->>'cost')::bigint,0)<1 or (p_payload->>'cost')::bigint>1000000000000 then raise exception 'bad_price'; end if;
  if coalesce((p_payload->>'income_per_hour')::bigint,0)<1 or (p_payload->>'income_per_hour')::bigint>1000000000 then raise exception 'bad_income'; end if;
  if coalesce((p_payload->>'min_level')::integer,1)<1 or (p_payload->>'min_level')::integer>1000 then raise exception 'bad_min_level'; end if;
  if length(coalesce(p_payload->>'icon','🏬'))>12 or length(coalesce(p_payload->>'description',''))>300 then raise exception 'bad_business_display'; end if;
 else
  if coalesce(p_payload->>'class','') not in ('economy','comfort','business','suv','sport','premium') then raise exception 'bad_car_class'; end if;
  if coalesce((p_payload->>'price')::bigint,0)<1 or (p_payload->>'price')::bigint>1000000000000 then raise exception 'bad_price'; end if;
  if coalesce((p_payload->>'hp')::integer,0)<1 or (p_payload->>'hp')::integer>5000 then raise exception 'bad_car_hp'; end if;
  if coalesce(p_payload->>'color','#4b83ff') !~ '^#[0-9A-Fa-f]{6}$' then raise exception 'bad_car_color'; end if;
  if coalesce(p_payload->>'body_style','s') not in ('h','s','v','c') then raise exception 'bad_car_body'; end if;
 end if;

 if p_object_type not in ('house','garage') and exists(select 1 from public.cat_properties where id=v_id) then raise exception 'object_id_in_use'; end if;
 if p_object_type not in ('business') and exists(select 1 from public.cat_business where id=v_id) then raise exception 'object_id_in_use'; end if;
 if p_object_type not in ('car') and exists(select 1 from public.cat_cars where id=v_id) then raise exception 'object_id_in_use'; end if;

 insert into public.admin_object_drafts(object_type,object_id,payload,status,created_by,updated_by,updated_at)
 values(p_object_type,v_id,p_payload,'draft',auth.uid(),auth.uid(),now())
 on conflict(object_type,object_id) do update set payload=excluded.payload,status='draft',updated_by=auth.uid(),updated_at=now(),published_at=null;
 insert into public.admin_audit_log(admin_user_id,action,reason,metadata)
 values(auth.uid(),'object_draft_save',trim(p_reason),jsonb_build_object('object_type',p_object_type,'object_id',v_id,'request_id',p_request_id));
 return jsonb_build_object('ok',true,'object_type',p_object_type,'object_id',v_id,'status','draft');
end;
$function$;

create or replace function public.admin_object_publish(p_object_type text,p_object_id text,p_reason text,p_request_id uuid)
returns jsonb language plpgsql security definer
set search_path to 'public','internal','pg_temp'
as $function$
declare v_role text; v_payload jsonb; v_work jsonb; v_id text; v_requires text; v_template text; v_suffix text;
begin
 v_role:=internal.admin_actor_role();
 if v_role not in ('owner','admin') then raise exception 'admin_forbidden'; end if;
 if length(trim(coalesce(p_reason,'')))<3 then raise exception 'reason_required'; end if;
 if p_request_id is null then raise exception 'bad_request'; end if;
 select payload into v_payload from public.admin_object_drafts where object_type=p_object_type and object_id=p_object_id and status='draft' for update;
 if not found then raise exception 'draft_not_found'; end if;

 if p_object_type='house' then
  insert into public.cat_properties(id,kind,tier,name,price,is_story,flats,rent_per_hour,slots,is_active)
  values(p_object_id,'house',v_payload->>'tier',v_payload->>'name',(v_payload->>'price')::bigint,false,(v_payload->>'flats')::integer,(v_payload->>'rent_per_hour')::integer,0,true)
  on conflict(id) do update set tier=excluded.tier,name=excluded.name,price=excluded.price,flats=excluded.flats,rent_per_hour=excluded.rent_per_hour,is_active=true where public.cat_properties.kind='house';
  if not exists(select 1 from public.cat_properties where id=p_object_id and kind='house') then raise exception 'object_type_immutable'; end if;
  for v_work in select value from jsonb_array_elements(v_payload->'works') loop
   v_id:=v_work->>'id';
   insert into public.cat_works(id,property_id,name,description,cost,minutes,tool,xp,requires,sort)
   values(v_id,p_object_id,v_work->>'name',coalesce(v_work->>'description',''),(v_work->>'cost')::bigint,(v_work->>'minutes')::integer,v_work->>'tool',coalesce((v_work->>'xp')::integer,0),null,coalesce((v_work->>'sort')::integer,0))
   on conflict(id) do update set name=excluded.name,description=excluded.description,cost=excluded.cost,minutes=excluded.minutes,tool=excluded.tool,xp=excluded.xp,sort=excluded.sort where public.cat_works.property_id=excluded.property_id;
  end loop;
  for v_work in select value from jsonb_array_elements(v_payload->'works') loop
   v_requires:=nullif(v_work->>'requires','');
   if v_requires is not null and not exists(select 1 from public.cat_works where id=v_requires and property_id=p_object_id) then raise exception 'bad_work_requires'; end if;
   update public.cat_works set requires=v_requires where id=v_work->>'id' and property_id=p_object_id;
  end loop;
 elsif p_object_type='garage' then
  insert into public.cat_properties(id,kind,tier,name,price,is_story,flats,rent_per_hour,slots,is_active)
  values(p_object_id,'garage',v_payload->>'tier',v_payload->>'name',(v_payload->>'price')::bigint,false,0,0,(v_payload->>'slots')::integer,true)
  on conflict(id) do update set tier=excluded.tier,name=excluded.name,price=excluded.price,slots=excluded.slots,is_active=true where public.cat_properties.kind='garage';
  if not exists(select 1 from public.cat_properties where id=p_object_id and kind='garage') then raise exception 'object_type_immutable'; end if;
  v_template:=case v_payload->>'tier' when 'n' then 'g1' when 'u' then 'g3' when 'a' then 'g4' end;
  for v_work in select jsonb_build_object('id',w.id,'name',w.name,'description',w.description,'cost',w.cost,'minutes',w.minutes,'tool',w.tool,'xp',w.xp,'requires',w.requires,'sort',w.sort) from public.cat_works w where w.property_id=v_template order by w.sort,w.id loop
   v_suffix:=substring(v_work->>'id' from length(v_template)+2); v_id:=p_object_id||'_'||v_suffix;
   if exists(select 1 from public.cat_works where id=v_id and property_id<>p_object_id) then raise exception 'work_id_in_use'; end if;
   insert into public.cat_works(id,property_id,name,description,cost,minutes,tool,xp,requires,sort)
   values(v_id,p_object_id,v_work->>'name',coalesce(v_work->>'description',''),(v_work->>'cost')::bigint,(v_work->>'minutes')::integer,v_work->>'tool',coalesce((v_work->>'xp')::integer,0),null,coalesce((v_work->>'sort')::integer,0))
   on conflict(id) do update set name=excluded.name,description=excluded.description,cost=excluded.cost,minutes=excluded.minutes,tool=excluded.tool,xp=excluded.xp,sort=excluded.sort where public.cat_works.property_id=excluded.property_id;
  end loop;
  for v_work in select jsonb_build_object('id',w.id,'requires',w.requires) from public.cat_works w where w.property_id=v_template order by w.sort,w.id loop
   v_suffix:=substring(v_work->>'id' from length(v_template)+2); v_requires:=nullif(v_work->>'requires','');
   if v_requires is not null then v_requires:=p_object_id||'_'||substring(v_requires from length(v_template)+2); end if;
   update public.cat_works set requires=v_requires where id=p_object_id||'_'||v_suffix and property_id=p_object_id;
  end loop;
 elsif p_object_type='business' then
  insert into public.cat_business(id,name,cost,income_per_hour,min_level,icon,description,is_active)
  values(p_object_id,v_payload->>'name',(v_payload->>'cost')::bigint,(v_payload->>'income_per_hour')::bigint,(v_payload->>'min_level')::integer,coalesce(v_payload->>'icon','🏬'),coalesce(v_payload->>'description',''),true)
  on conflict(id) do update set name=excluded.name,cost=excluded.cost,income_per_hour=excluded.income_per_hour,min_level=excluded.min_level,icon=excluded.icon,description=excluded.description,is_active=true;
 elsif p_object_type='car' then
  insert into public.cat_cars(id,name,class,price,hp,color,body_style,is_active)
  values(p_object_id,v_payload->>'name',v_payload->>'class',(v_payload->>'price')::bigint,(v_payload->>'hp')::integer,coalesce(v_payload->>'color','#4b83ff'),coalesce(v_payload->>'body_style','s'),true)
  on conflict(id) do update set name=excluded.name,class=excluded.class,price=excluded.price,hp=excluded.hp,color=excluded.color,body_style=excluded.body_style,is_active=true;
 else raise exception 'bad_object_type'; end if;

 update public.admin_object_drafts set status='published',updated_by=auth.uid(),updated_at=now(),published_at=now() where object_type=p_object_type and object_id=p_object_id;
 insert into public.admin_audit_log(admin_user_id,action,reason,metadata)
 values(auth.uid(),'object_publish',trim(p_reason),jsonb_build_object('object_type',p_object_type,'object_id',p_object_id,'request_id',p_request_id));
 return jsonb_build_object('ok',true,'object_type',p_object_type,'object_id',p_object_id,'status','published');
end;
$function$;

create or replace function public.admin_object_set_active(p_object_type text,p_object_id text,p_active boolean,p_reason text,p_request_id uuid)
returns jsonb language plpgsql security definer
set search_path to 'public','internal','pg_temp'
as $function$
declare v_role text; v_count integer;
begin
 v_role:=internal.admin_actor_role();
 if v_role not in ('owner','admin') then raise exception 'admin_forbidden'; end if;
 if p_active is null or p_request_id is null or length(trim(coalesce(p_reason,'')))<3 then raise exception 'bad_request'; end if;
 if p_object_type in ('house','garage') then update public.cat_properties set is_active=p_active where id=p_object_id and kind=p_object_type;
 elsif p_object_type='business' then update public.cat_business set is_active=p_active where id=p_object_id;
 elsif p_object_type='car' then update public.cat_cars set is_active=p_active where id=p_object_id;
 else raise exception 'bad_object_type'; end if;
 get diagnostics v_count=row_count;
 if v_count=0 then raise exception 'catalog_item_not_found'; end if;
 insert into public.admin_audit_log(admin_user_id,action,reason,metadata)
 values(auth.uid(),'object_set_active',trim(p_reason),jsonb_build_object('object_type',p_object_type,'object_id',p_object_id,'active',p_active,'request_id',p_request_id));
 return jsonb_build_object('ok',true,'active',p_active);
end;
$function$;

create or replace function public.buy_property(p_id text)
returns jsonb language plpgsql security definer set search_path to 'public','internal'
as $function$
declare u uuid:=internal.me(); c cat_properties;
begin
 perform internal.lock_player(u);
 select * into c from cat_properties where id=p_id;
 if not found then raise exception 'unknown_property'; end if;
 if not c.is_active then raise exception 'object_unavailable'; end if;
 if c.is_story then raise exception 'story_property'; end if;
 insert into player_properties(user_id,property_id) values(u,p_id) on conflict do nothing;
 if not found then raise exception 'already_owned'; end if;
 perform internal.spend(u,c.price,'buy_property',p_id,false);
 return jsonb_build_object('ok',true);
end;
$function$;

create or replace function public.buy_business(p_business text)
returns jsonb language plpgsql security definer set search_path to 'public','internal'
as $function$
declare u uuid:=internal.me(); b cat_business; lvl int; cost bigint; new_level int;
begin
 perform internal.lock_player(u);
 select * into b from cat_business where id=p_business;
 if not found then raise exception 'unknown_business'; end if;
 if not b.is_active then raise exception 'object_unavailable'; end if;
 select level into lvl from player_business where user_id=u and biz_id=p_business;
 lvl:=coalesce(lvl,0);
 if lvl>=3 then raise exception 'max_level'; end if;
 if lvl=0 and internal.rep_level(u)<b.min_level then raise exception 'level_too_low'; end if;
 new_level:=lvl+1;
 cost:=case when lvl=0 then b.cost else round(b.cost*0.8*lvl) end;
 perform internal.spend(u,cost,'business',p_business||':'||new_level,true);
 insert into player_business(user_id,biz_id,level) values(u,p_business,new_level)
 on conflict(user_id,biz_id) do update set level=excluded.level;
 return jsonb_build_object('level',new_level,'price',cost);
end;
$function$;

create or replace function public.buy_car(p_model text)
returns jsonb language plpgsql security definer set search_path to 'public','internal'
as $function$
declare u uuid:=internal.me(); c cat_cars; v_cap int; v_have int; g text; price bigint;
begin
 perform internal.lock_player(u);
 select * into c from cat_cars where id=p_model;
 if not found then raise exception 'unknown_car'; end if;
 if not c.is_active then raise exception 'object_unavailable'; end if;
 select coalesce(sum(cp.slots),0) into v_cap from player_properties pp join cat_properties cp on cp.id=pp.property_id where pp.user_id=u and cp.kind='garage';
 select count(*) into v_have from player_cars where owner_id=u;
 if v_have>=v_cap then raise exception 'no_slots'; end if;
 select cp.id into g from player_properties pp join cat_properties cp on cp.id=pp.property_id
 where pp.user_id=u and cp.kind='garage' and (select count(*) from player_cars x where x.owner_id=u and x.garage_id=cp.id)<cp.slots order by cp.id limit 1;
 if g is null then raise exception 'no_slots'; end if;
 price:=c.price;
 if p_model in (select id from cat_cars order by md5(id||((now() at time zone 'utc')::date)::text) limit 2) then price:=round(c.price*0.85/100)*100; end if;
 perform internal.spend(u,price,'buy_car',p_model,false);
 insert into player_cars(owner_id,model_id,garage_id) values(u,p_model,g);
 return jsonb_build_object('garage',g,'price',price);
end;
$function$;

revoke all on function public.admin_object_list() from public,anon;
revoke all on function public.admin_object_save_draft(text,jsonb,text,uuid) from public,anon;
revoke all on function public.admin_object_publish(text,text,text,uuid) from public,anon;
revoke all on function public.admin_object_set_active(text,text,boolean,text,uuid) from public,anon;
grant execute on function public.admin_object_list() to authenticated;
grant execute on function public.admin_object_save_draft(text,jsonb,text,uuid) to authenticated;
grant execute on function public.admin_object_publish(text,text,text,uuid) to authenticated;
grant execute on function public.admin_object_set_active(text,text,boolean,text,uuid) to authenticated;
