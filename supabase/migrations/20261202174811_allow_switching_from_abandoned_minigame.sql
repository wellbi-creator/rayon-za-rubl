


SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;


CREATE SCHEMA IF NOT EXISTS "internal";


ALTER SCHEMA "internal" OWNER TO "postgres";


COMMENT ON SCHEMA "public" IS 'standard public schema';



CREATE EXTENSION IF NOT EXISTS "pg_stat_statements" WITH SCHEMA "extensions";






CREATE EXTENSION IF NOT EXISTS "pgcrypto" WITH SCHEMA "extensions";






CREATE EXTENSION IF NOT EXISTS "supabase_vault" WITH SCHEMA "vault";






CREATE EXTENSION IF NOT EXISTS "uuid-ossp" WITH SCHEMA "extensions";






CREATE OR REPLACE FUNCTION "internal"."accrue_rent"("p_user" "uuid") RETURNS "void"
    LANGUAGE "plpgsql"
    SET "search_path" TO 'public', 'internal'
    AS $$
declare cur timestamptz; k int; i int; rc int; added int := 0; cap_h int; cap_p int; mult numeric;
begin
  select rent_cursor into cur from public.player_state where user_id = p_user;
  k := floor(extract(epoch from (now() - cur)) / 3600)::int;
  if k < 1 then return; end if;
  select (value #>> '{}')::int into cap_h from public.game_config where key = 'rent_cap_hours';
  select (value #>> '{}')::int into cap_p from public.game_config where key = 'rent_cap_payments';
  mult := (1 + coalesce((select sum(d.rep) from public.player_district pd join public.cat_district d on d.id = pd.obj_id
                          where pd.user_id = p_user and pd.status = 'done'), 0) * 0.01)
          * (1 + (internal.rep_level(p_user) - 1) * 0.01);
  for i in 1 .. least(k, cap_h) loop
    insert into public.rent_payments(user_id, source, amount, created_at)
    select p_user, p.name || ' (' || o.n || ' кв.)', round(o.n * p.rent_per_hour * mult)::bigint, cur + i * interval '1 hour'
      from public.cat_properties p
      cross join lateral (select internal.occ(p_user, p.id) as n) o
     where p.kind = 'house' and o.n > 0;
    get diagnostics rc = row_count;
    added := added + rc;
    insert into public.rent_payments(user_id, source, amount, created_at)
    select p_user, b.name, b.income_per_hour * pb.level, cur + i * interval '1 hour'
      from public.player_business pb join public.cat_business b on b.id = pb.biz_id
     where pb.user_id = p_user;
    get diagnostics rc = row_count;
    added := added + rc;
  end loop;
  update public.player_state set rent_cursor = cur + k * interval '1 hour' where user_id = p_user;
  delete from public.rent_payments
   where id in (select id from public.rent_payments
                 where user_id = p_user and claimed_at is null order by created_at desc offset cap_p);
  if added > 0 then
    perform internal.notify(p_user, 'rent', 'Управляющая компания',
      'Поступила оплата аренды. Заберите деньги в приложении «Аренда».');
  end if;
end $$;


ALTER FUNCTION "internal"."accrue_rent"("p_user" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "internal"."admin_actor_role"() RETURNS "text"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public', 'pg_temp'
    AS $$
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
$$;


ALTER FUNCTION "internal"."admin_actor_role"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "internal"."admin_event_large_transaction"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'internal', 'pg_temp'
    AS $$
begin
  if new.amount >= 500000 or new.amount <= -500000 then
    perform internal.emit_admin_event(
      'large_transaction',
      'Крупная денежная операция',
      'Операция ' || new.kind || ': ' || new.amount::text || ' ₽.',
      new.user_id
    );
  end if;

  return new;
end;
$$;


ALTER FUNCTION "internal"."admin_event_large_transaction"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "internal"."admin_event_new_listing"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'internal', 'pg_temp'
    AS $$
begin
  perform internal.emit_admin_event(
    'new_listing',
    'Новое объявление на авторынке',
    'Создано объявление на сумму ' || new.price::text || ' ₽.',
    new.seller_id
  );

  return new;
end;
$$;


ALTER FUNCTION "internal"."admin_event_new_listing"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "internal"."admin_event_new_profile"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'internal', 'pg_temp'
    AS $$
begin
  perform internal.emit_admin_event(
    'new_player',
    'Новый игрок',
    coalesce(new.username, new.first_name, 'Новый пользователь')
      || ' зарегистрировался в игре.',
    new.id
  );

  return new;
end;
$$;


ALTER FUNCTION "internal"."admin_event_new_profile"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "internal"."check_rep"("p_user" "uuid") RETURNS "void"
    LANGUAGE "plpgsql"
    SET "search_path" TO 'public', 'internal'
    AS $$
declare r public.cat_rep_levels; n int; pts bigint := internal.rep_points(p_user);
begin
  for r in select * from public.cat_rep_levels where level > 1 and need <= pts order by level loop
    insert into public.player_rep_claims(user_id, level) values (p_user, r.level) on conflict do nothing;
    get diagnostics n = row_count;
    if n > 0 then
      if r.money > 0 then perform internal.credit(p_user, r.money, 'rep_level', r.level::text, true); end if;
      if r.unlock is not null then
        insert into public.player_unlocks(user_id, kind, ref, source)
        values (p_user, r.unlock ->> 't', coalesce(r.unlock ->> 'rar', r.unlock ->> 'id'), 'rep' || r.level);
      end if;
      perform internal.notify(p_user, 'rep', 'Репутация', 'Новое звание: «' || r.name || '». Награда: +' || r.money || ' ₽.');
    end if;
  end loop;
end $$;


ALTER FUNCTION "internal"."check_rep"("p_user" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "internal"."credit"("p_user" "uuid", "p_amt" bigint, "p_kind" "text", "p_ref" "text", "p_earned" boolean) RETURNS "void"
    LANGUAGE "plpgsql"
    SET "search_path" TO 'public', 'internal'
    AS $$
begin
  if p_amt <= 0 then raise exception 'bad_amount'; end if;
  update public.player_state
     set balance = balance + p_amt,
         lifetime_earned = lifetime_earned + case when p_earned then p_amt else 0 end,
         updated_at = now()
   where user_id = p_user;
  insert into public.transactions(user_id, kind, amount, counts_as_earned, ref)
  values (p_user, p_kind, p_amt, p_earned, p_ref);
end $$;


ALTER FUNCTION "internal"."credit"("p_user" "uuid", "p_amt" bigint, "p_kind" "text", "p_ref" "text", "p_earned" boolean) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "internal"."daily_base"("p_user" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql"
    SET "search_path" TO ''
    AS $$
declare
  d date := (now() at time zone 'utc')::date;
  b jsonb;
  extra jsonb;
begin
  select base into b from public.player_daily where user_id=p_user and day=d;
  if b is null then
    b:=jsonb_build_object(
      'done',internal.metric(p_user,'done'),'sp',internal.metric(p_user,'sp'),
      'tb',internal.metric(p_user,'tb'),'tk',internal.metric(p_user,'tk'),'mg',internal.metric(p_user,'mg'),
      'race_distance',internal.metric(p_user,'race_distance'),'race_coins',internal.metric(p_user,'race_coins'),
      'race_runs',internal.metric(p_user,'race_runs'),'race_time',internal.metric(p_user,'race_time'),
      'race_clean',internal.metric(p_user,'race_clean')
    );
    insert into public.player_daily(user_id,day,base) values(p_user,d,b) on conflict do nothing;
    select base into b from public.player_daily where user_id=p_user and day=d;
  else
    extra:=jsonb_build_object(
      'race_distance',case when b ? 'race_distance' then b->'race_distance' else to_jsonb(internal.metric(p_user,'race_distance')) end,
      'race_coins',case when b ? 'race_coins' then b->'race_coins' else to_jsonb(internal.metric(p_user,'race_coins')) end,
      'race_runs',case when b ? 'race_runs' then b->'race_runs' else to_jsonb(internal.metric(p_user,'race_runs')) end,
      'race_time',case when b ? 'race_time' then b->'race_time' else to_jsonb(internal.metric(p_user,'race_time')) end,
      'race_clean',case when b ? 'race_clean' then b->'race_clean' else to_jsonb(internal.metric(p_user,'race_clean')) end
    );
    b:=b||extra;
    update public.player_daily set base=b where user_id=p_user and day=d;
  end if;
  return b;
end;
$$;


ALTER FUNCTION "internal"."daily_base"("p_user" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "internal"."emit_admin_event"("p_kind" "text", "p_title" "text", "p_body" "text", "p_target" "uuid" DEFAULT NULL::"uuid") RETURNS "void"
    LANGUAGE "sql" SECURITY DEFINER
    SET "search_path" TO 'public', 'internal', 'pg_temp'
    AS $$
  insert into public.admin_notifications(
    kind, title, body, target_user_id
  )
  values (
    p_kind, p_title, p_body, p_target
  )
$$;


ALTER FUNCTION "internal"."emit_admin_event"("p_kind" "text", "p_title" "text", "p_body" "text", "p_target" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "internal"."finish_due"("p_user" "uuid") RETURNS "void"
    LANGUAGE "plpgsql"
    SET "search_path" TO 'public', 'internal'
    AS $$
begin
  with d as (
    update public.player_works set status = 'done', finished_at = ends_at
     where user_id = p_user and status = 'running' and ends_at <= now() returning work_id
  ), n as (
    insert into public.notifications(user_id, kind, from_name, body)
    select p_user, 'work_done', 'Рабочий', 'Мы закончили: ' || w.name || '. Можешь проверить результат.'
      from d join public.cat_works w on w.id = d.work_id
  ), d2 as (
    update public.player_district set status = 'done', finished_at = ends_at
     where user_id = p_user and status = 'running' and ends_at <= now() returning obj_id
  ), n2 as (
    insert into public.notifications(user_id, kind, from_name, body)
    select p_user, 'district', 'Район', 'Готово: ' || x.name || '.'
      from d2 join public.cat_district x on x.id = d2.obj_id
  )
  update public.player_state s
     set xp = s.xp
            + coalesce((select sum(w.xp) from d join public.cat_works w on w.id = d.work_id), 0)
            + coalesce((select sum(x.xp) from d2 join public.cat_district x on x.id = d2.obj_id), 0),
         updated_at = now()
   where s.user_id = p_user;
end $$;


ALTER FUNCTION "internal"."finish_due"("p_user" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "internal"."guard_garage_tier_change"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO 'public', 'pg_temp'
    AS $$
begin
 if old.kind='garage' and new.kind='garage' and old.tier is distinct from new.tier then
  raise exception 'garage_tier_immutable';
 end if;
 return new;
end;
$$;


ALTER FUNCTION "internal"."guard_garage_tier_change"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "internal"."lock_player"("p_user" "uuid") RETURNS "void"
    LANGUAGE "plpgsql"
    SET "search_path" TO 'public', 'internal'
    AS $$
begin
  perform 1 from public.player_state where user_id = p_user for update;
  if not found then raise exception 'no_player'; end if;
end $$;


ALTER FUNCTION "internal"."lock_player"("p_user" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "internal"."me"() RETURNS "uuid"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public', 'internal', 'pg_temp'
    AS $$
declare
  u uuid := auth.uid();
begin
  if u is null then
    raise exception 'not_authenticated';
  end if;

  if exists (
    select 1
    from public.player_bans b
    where b.user_id = u
      and b.revoked_at is null
      and (b.banned_until is null or b.banned_until > now())
  ) then
    raise exception 'account_banned';
  end if;

  return u;
end;
$$;


ALTER FUNCTION "internal"."me"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "internal"."metric"("p_user" "uuid", "k" "text") RETURNS bigint
    LANGUAGE "plpgsql" STABLE
    SET "search_path" TO ''
    AS $$
begin
  if k like 'w:%' then
    return (select count(*) from public.player_works where user_id=p_user and status='done' and work_id=substr(k,3));
  end if;
  return case k
    when 'done' then (select count(*) from public.player_works where user_id=p_user and status='done')::bigint
    when 'sp' then (select materials_spent from public.player_state where user_id=p_user)
    when 'tb' then (select tool_purchases from public.player_state where user_id=p_user)::bigint
    when 'tk' then (select talks from public.player_state where user_id=p_user)::bigint
    when 'lvl' then (select xp/100+1 from public.player_state where user_id=p_user)
    when 'houses' then (select count(*) from public.player_properties pp join public.cat_properties c on c.id=pp.property_id where pp.user_id=p_user and c.kind='house' and not c.is_story)::bigint
    when 'gar' then (select count(*) from public.player_properties pp join public.cat_properties c on c.id=pp.property_id where pp.user_id=p_user and c.kind='garage')::bigint
    when 'rest' then (select count(*) from public.player_properties pp join public.cat_properties c on c.id=pp.property_id where pp.user_id=p_user and c.kind='house' and internal.prog(p_user,c.id)>=100)::bigint
    when 'mg' then (select count(*) from public.player_minigame_runs where user_id=p_user and completed_at is not null)::bigint
    when 'evc' then (select events_solved from public.player_state where user_id=p_user)::bigint
    when 'race_runs' then (select count(*) from public.player_racing_results where user_id=p_user)::bigint
    when 'race_distance' then (select coalesce(sum(distance_m),0) from public.player_racing_results where user_id=p_user)::bigint
    when 'race_coins' then (select coalesce(sum(coins_count),0) from public.player_racing_results where user_id=p_user)::bigint
    when 'race_time' then (select count(*) from public.player_racing_results where user_id=p_user and mode='time' and successful)::bigint
    when 'race_clean' then (select count(*) from public.player_racing_results where user_id=p_user and collisions=0 and successful)::bigint
    else null
  end;
end;
$$;


ALTER FUNCTION "internal"."metric"("p_user" "uuid", "k" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "internal"."notify"("p_user" "uuid", "p_kind" "text", "p_from" "text", "p_body" "text") RETURNS "void"
    LANGUAGE "sql"
    SET "search_path" TO 'public', 'internal'
    AS $$
  insert into public.notifications(user_id, kind, from_name, body) values (p_user, p_kind, p_from, p_body)
$$;


ALTER FUNCTION "internal"."notify"("p_user" "uuid", "p_kind" "text", "p_from" "text", "p_body" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "internal"."occ"("p_user" "uuid", "p_pid" "text") RETURNS integer
    LANGUAGE "sql" STABLE
    SET "search_path" TO 'public', 'internal'
    AS $$
  select case when p.kind = 'house'
               and exists (select 1 from public.player_properties o where o.user_id = p_user and o.property_id = p.id)
               and internal.prog(p_user, p.id) >= 50
              then floor(p.flats * internal.prog(p_user, p.id) / 100)::int
              else 0 end
    from public.cat_properties p where p.id = p_pid
$$;


ALTER FUNCTION "internal"."occ"("p_user" "uuid", "p_pid" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "internal"."prog"("p_user" "uuid", "p_pid" "text") RETURNS numeric
    LANGUAGE "sql" STABLE
    SET "search_path" TO 'public', 'internal'
    AS $$
  select coalesce(100.0 * count(pw.work_id) filter (where pw.status = 'done') / nullif(count(*), 0), 0)
    from public.cat_works w
    left join public.player_works pw on pw.work_id = w.id and pw.user_id = p_user
   where w.property_id = p_pid
$$;


ALTER FUNCTION "internal"."prog"("p_user" "uuid", "p_pid" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "internal"."race_build_world"("p_seed" integer, "p_max_distance" integer) RETURNS "jsonb"
    LANGUAGE "plpgsql" IMMUTABLE
    SET "search_path" TO ''
    AS $$
declare v_world jsonb;
begin
  with rows as (
    select g.i,
      mod((p_seed::bigint*48271 + g.i::bigint*69621),4)::integer as obstacle_lane,
      mod((p_seed::bigint*69621 + g.i::bigint*31337),3)::integer as obstacle_kind,
      mod((p_seed::bigint*31337 + g.i::bigint*7919),3)::integer as coin_offset,
      mod((p_seed::bigint*7919 + g.i::bigint*104729),12)::integer as coin_kind
    from generate_series(1,greatest(1,ceil(greatest(80,p_max_distance)::numeric/80)::integer)) g(i)
  ), objects as (
    select jsonb_build_object(
      'distance_m',(i+1)*80,'lane',obstacle_lane,
      'kind',case obstacle_kind when 0 then 'car' when 1 then 'truck' else 'bus' end,
      'value',0
    ) as obj, (i+1)*80 as dist, 0 as ord from rows
    union all
    select jsonb_build_object(
      'distance_m',(i+1)*80,'lane',mod(obstacle_lane+1+coin_offset,4),
      'kind',case when coin_kind=0 then 'gold' when coin_kind between 1 and 3 then 'silver' else 'coin' end,
      'value',case when coin_kind=0 then 1000 when coin_kind between 1 and 3 then 500 else 100 end
    ), (i+1)*80, 1 from rows
  )
  select coalesce(jsonb_agg(obj order by dist,ord),'[]'::jsonb) into v_world from objects;
  return v_world;
end;
$$;


ALTER FUNCTION "internal"."race_build_world"("p_seed" integer, "p_max_distance" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "internal"."race_distance_m"("p_elapsed_ms" integer, "p_mode" "text", "p_difficulty" "text", "p_car_hp" integer, "p_condition" integer) RETURNS numeric
    LANGUAGE "plpgsql" IMMUTABLE
    SET "search_path" TO ''
    AS $$
declare
  v_sec numeric := greatest(0,p_elapsed_ms)::numeric/1000.0;
  v_hp_factor numeric := 0.9 + least(500,greatest(50,p_car_hp))::numeric/1000.0;
  v_condition_factor numeric := 0.75 + least(100,greatest(0,p_condition))::numeric*0.0025;
  v_speed numeric;
begin
  if p_mode='time' then
    v_speed := case p_difficulty
      when 'easy' then 30 when 'medium' then 34 when 'hard' then 38 when 'expert' then 42 else 30 end;
    return v_sec*v_speed*v_hp_factor*v_condition_factor;
  end if;
  return (
    v_sec*(22.0 + least(500,greatest(50,p_car_hp))::numeric/100.0)
    + 0.09*power(least(v_sec,60),2)
    + greatest(v_sec-60,0)*10.8
  )*v_condition_factor;
end;
$$;


ALTER FUNCTION "internal"."race_distance_m"("p_elapsed_ms" integer, "p_mode" "text", "p_difficulty" "text", "p_car_hp" integer, "p_condition" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "internal"."rep_level"("p_user" "uuid") RETURNS integer
    LANGUAGE "sql" STABLE
    SET "search_path" TO 'public', 'internal'
    AS $$
  select coalesce(max(level), 1) from public.cat_rep_levels where need <= internal.rep_points(p_user)
$$;


ALTER FUNCTION "internal"."rep_level"("p_user" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "internal"."rep_points"("p_user" "uuid") RETURNS bigint
    LANGUAGE "sql" STABLE
    SET "search_path" TO 'public', 'internal'
    AS $$
  select
    (select count(*) from public.player_properties pp
      where pp.user_id = p_user and internal.prog(p_user, pp.property_id) >= 100) * 10
  + coalesce((select sum(d.rep) from public.player_district pd join public.cat_district d on d.id = pd.obj_id
               where pd.user_id = p_user and pd.status = 'done'), 0)
  + (select count(*) from public.player_task_claims c join public.cat_tasks t on t.id = c.task_id
      where c.user_id = p_user and t.category = 'story') * 6
  + (select count(*) from public.player_business b where b.user_id = p_user) * 15
  + coalesce((select least(events_solved, 30) + rep_bonus from public.player_state where user_id = p_user), 0)
$$;


ALTER FUNCTION "internal"."rep_points"("p_user" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "internal"."spend"("p_user" "uuid", "p_amt" bigint, "p_kind" "text", "p_ref" "text", "p_materials" boolean) RETURNS "void"
    LANGUAGE "plpgsql"
    SET "search_path" TO 'public', 'internal'
    AS $$
begin
  if p_amt < 0 then raise exception 'bad_amount'; end if;
  update public.player_state
     set balance = balance - p_amt,
         materials_spent = materials_spent + case when p_materials then p_amt else 0 end,
         updated_at = now()
   where user_id = p_user and balance >= p_amt;
  if not found then raise exception 'insufficient_funds'; end if;
  insert into public.transactions(user_id, kind, amount, ref) values (p_user, p_kind, -p_amt, p_ref);
end $$;


ALTER FUNCTION "internal"."spend"("p_user" "uuid", "p_amt" bigint, "p_kind" "text", "p_ref" "text", "p_materials" boolean) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."abandon_race"("p_session_id" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare u uuid:=auth.uid(); s public.player_racing_sessions%rowtype;
begin
  if u is null then raise exception 'not_authenticated'; end if;
  perform internal.lock_player(u);
  select * into s from public.player_racing_sessions where id=p_session_id and user_id=u for update;
  if not found then raise exception 'racing_session_not_found'; end if;
  if s.status in ('active','paused') then
    update public.player_racing_sessions set status='expired',finished_at=now(),paused_at=null,
      result=jsonb_build_object('status','abandoned','reward',0) where id=s.id;
  end if;
  return jsonb_build_object('abandoned',true,'reward',0);
end;
$$;


ALTER FUNCTION "public"."abandon_race"("p_session_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_adjust_balance"("p_admin_user" "uuid", "p_target_user" "uuid", "p_amount" bigint, "p_reason" "text", "p_request_id" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'pg_temp'
    AS $$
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
$$;


ALTER FUNCTION "public"."admin_adjust_balance"("p_admin_user" "uuid", "p_target_user" "uuid", "p_amount" bigint, "p_reason" "text", "p_request_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_adjust_xp"("p_target_user" "uuid", "p_xp" bigint, "p_reason" "text", "p_request_id" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'pg_temp'
    AS $$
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


ALTER FUNCTION "public"."admin_adjust_xp"("p_target_user" "uuid", "p_xp" bigint, "p_reason" "text", "p_request_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_anticheat_snapshot"("p_hours" integer DEFAULT 24, "p_limit" integer DEFAULT 100) RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public', 'internal', 'pg_temp'
    AS $$
declare
  v_role text;
  v_alerts jsonb;
  v_runs jsonb;
  v_earnings jsonb;
  v_summary jsonb;
  v_hours integer := greatest(1, least(coalesce(p_hours,24), 720));
  v_limit integer := greatest(10, least(coalesce(p_limit,100), 200));
begin
  v_role := internal.admin_actor_role();
  if v_role not in ('owner','admin','moderator') then
    raise exception 'admin_forbidden';
  end if;

  select coalesce(jsonb_agg(to_jsonb(a) order by
      case a.severity when 'high' then 1 when 'medium' then 2 else 3 end,
      a.last_at desc), '[]'::jsonb)
  into v_alerts
  from (
    select
      'minigame_perfect_burst'::text as code,
      'high'::text as severity,
      r.user_id,
      coalesce(p.display_name,p.username,p.first_name,'Игрок') as player_name,
      'Много идеальных результатов'::text as title,
      format('Идеальных результатов (100/100): %s за последние 30 минут', count(*) filter (where r.score=100)) as details,
      count(*) filter (where r.score=100)::bigint as event_count,
      coalesce(sum(r.reward) filter (where r.score=100),0)::bigint as amount,
      max(r.completed_at) as last_at
    from public.player_minigame_runs r
    join public.profiles p on p.id=r.user_id
    where r.completed_at >= now()-interval '30 minutes'
    group by r.user_id,p.display_name,p.username,p.first_name
    having count(*) filter (where r.score=100) >= 4

    union all

    select
      'minigame_rapid_sessions','high',r.user_id,
      coalesce(p.display_name,p.username,p.first_name,'Игрок'),
      'Слишком частые мини-игры',
      format('Завершено %s мини-игр за последние 10 минут',count(*)),
      count(*)::bigint,
      coalesce(sum(r.reward),0)::bigint,
      max(r.completed_at)
    from public.player_minigame_runs r
    join public.profiles p on p.id=r.user_id
    where r.completed_at >= now()-interval '10 minutes'
    group by r.user_id,p.display_name,p.username,p.first_name
    having count(*) >= 6

    union all

    select
      'minigame_reward_mismatch','high',r.user_id,
      coalesce(p.display_name,p.username,p.first_name,'Игрок'),
      'Несоответствие награды результату',
      format('Игра %s: результат %s/100, выплата %s ₽',r.game_id,r.score,r.reward),
      1::bigint,
      r.reward::bigint,
      r.completed_at
    from public.player_minigame_runs r
    join public.profiles p on p.id=r.user_id
    where r.completed_at >= now()-make_interval(hours => v_hours)
      and r.reward is distinct from
        (case when r.score=100 then 3000 when r.score>=50 then 2000 when r.score>=25 then 1000 else 0 end)::bigint

    union all

    select
      'minigame_over_cap','high',r.user_id,
      coalesce(p.display_name,p.username,p.first_name,'Игрок'),
      'Награда выше лимита',
      format('Выплата за мини-игру: %s ₽',r.reward),
      1::bigint,
      r.reward::bigint,
      r.completed_at
    from public.player_minigame_runs r
    join public.profiles p on p.id=r.user_id
    where r.completed_at >= now()-make_interval(hours => v_hours)
      and r.reward > 3000

    union all

    select
      'earning_burst','medium',t.user_id,
      coalesce(p.display_name,p.username,p.first_name,'Игрок'),
      'Резкий рост начислений',
      format('%s начислений на сумму %s ₽ за последние 10 минут',count(*),sum(t.amount)),
      count(*)::bigint,
      sum(t.amount)::bigint,
      max(t.created_at)
    from public.transactions t
    join public.profiles p on p.id=t.user_id
    where t.created_at >= now()-interval '10 minutes'
      and t.amount > 0 and t.counts_as_earned is true
    group by t.user_id,p.display_name,p.username,p.first_name
    having sum(t.amount) >= 150000 or count(*) >= 8
  ) a;

  select coalesce(jsonb_agg(to_jsonb(x) order by x.completed_at desc),'[]'::jsonb)
  into v_runs
  from (
    select r.id,r.user_id,r.game_id,r.score,r.reward,r.started_at,r.completed_at,
      greatest(0,round(extract(epoch from (r.completed_at-r.started_at))))::integer as duration_seconds,
      coalesce(p.display_name,p.username,p.first_name,'Игрок') as player_name
    from public.player_minigame_runs r
    join public.profiles p on p.id=r.user_id
    where r.completed_at >= now()-make_interval(hours => v_hours)
    order by r.completed_at desc
    limit v_limit
  ) x;

  select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc),'[]'::jsonb)
  into v_earnings
  from (
    select t.id,t.user_id,t.kind,t.amount,t.ref,t.created_at,
      coalesce(p.display_name,p.username,p.first_name,'Игрок') as player_name
    from public.transactions t
    join public.profiles p on p.id=t.user_id
    where t.created_at >= now()-make_interval(hours => v_hours)
      and t.amount > 0 and t.counts_as_earned is true
    order by t.created_at desc
    limit v_limit
  ) x;

  select jsonb_build_object(
    'hours',v_hours,
    'minigame_runs',(select count(*) from public.player_minigame_runs where completed_at >= now()-make_interval(hours => v_hours)),
    'perfect_runs',(select count(*) from public.player_minigame_runs where completed_at >= now()-make_interval(hours => v_hours) and score=100),
    'earned_total',(select coalesce(sum(amount),0) from public.transactions where created_at >= now()-make_interval(hours => v_hours) and amount>0 and counts_as_earned is true),
    'earning_transactions',(select count(*) from public.transactions where created_at >= now()-make_interval(hours => v_hours) and amount>0 and counts_as_earned is true),
    'alerts',jsonb_array_length(v_alerts)
  ) into v_summary;

  return jsonb_build_object(
    'summary',v_summary,
    'alerts',v_alerts,
    'minigame_runs',v_runs,
    'earnings',v_earnings,
    'generated_at',now()
  );
end;
$$;


ALTER FUNCTION "public"."admin_anticheat_snapshot"("p_hours" integer, "p_limit" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_close_listing"("p_listing_id" "uuid", "p_reason" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'pg_temp'
    AS $$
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
$$;


ALTER FUNCTION "public"."admin_close_listing"("p_listing_id" "uuid", "p_reason" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_dashboard_snapshot_v2"() RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'pg_temp'
    AS $$
begin
  perform internal.admin_actor_role();
  return public.admin_dashboard_stats(auth.uid());
end;
$$;


ALTER FUNCTION "public"."admin_dashboard_snapshot_v2"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_dashboard_stats"() RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'pg_temp'
    AS $$
begin
  perform internal.admin_actor_role();
  return public.admin_dashboard_stats(auth.uid());
end;
$$;


ALTER FUNCTION "public"."admin_dashboard_stats"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_dashboard_stats"("p_admin_user" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'pg_temp'
    AS $$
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
    'new_24h', (select count(*) from public.profiles where created_at >= now() - interval '24 hours'),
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
$$;


ALTER FUNCTION "public"."admin_dashboard_stats"("p_admin_user" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_get_catalog"("p_catalog" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public', 'pg_temp'
    AS $$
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
$$;


ALTER FUNCTION "public"."admin_get_catalog"("p_catalog" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_get_config"() RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public', 'pg_temp'
    AS $$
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


ALTER FUNCTION "public"."admin_get_config"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_list_audit"("p_limit" integer DEFAULT 100, "p_offset" integer DEFAULT 0) RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public', 'pg_temp'
    AS $$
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
$$;


ALTER FUNCTION "public"."admin_list_audit"("p_limit" integer, "p_offset" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_list_players"("p_query" "text" DEFAULT NULL::"text", "p_limit" integer DEFAULT 50, "p_offset" integer DEFAULT 0) RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public', 'pg_temp'
    AS $$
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
$$;


ALTER FUNCTION "public"."admin_list_players"("p_query" "text", "p_limit" integer, "p_offset" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_market_overview"("p_limit" integer DEFAULT 50) RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public', 'pg_temp'
    AS $$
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
$$;


ALTER FUNCTION "public"."admin_market_overview"("p_limit" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_object_list"() RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public', 'internal', 'pg_temp'
    AS $$
declare v_role text; v_items jsonb;
begin
  v_role := internal.admin_actor_role();
  if v_role not in ('owner','admin') then raise exception 'admin_forbidden'; end if;
  select coalesce(jsonb_agg(to_jsonb(x) order by x.object_type,x.object_id,x.status),'[]'::jsonb)
  into v_items
  from (
    select 'house'::text as object_type,p.id as object_id,p.name,
      case when p.is_active then 'published' else 'disabled' end as status,
      to_jsonb(p) || jsonb_build_object('works',coalesce((
        select jsonb_agg(jsonb_build_object('id',w.id,'name',w.name,'description',w.description,'cost',w.cost,
          'minutes',w.minutes,'tool',w.tool,'xp',w.xp,'requires',w.requires,'sort',w.sort) order by w.sort,w.id)
        from public.cat_works w where w.property_id=p.id
      ),'[]'::jsonb)) as payload
    from public.cat_properties p where p.kind='house' and p.is_story=false
    union all
    select 'garage',p.id,p.name,case when p.is_active then 'published' else 'disabled' end,
      to_jsonb(p) || jsonb_build_object('works',coalesce((
        select jsonb_agg(jsonb_build_object('id',w.id,'name',w.name,'description',w.description,'cost',w.cost,
          'minutes',w.minutes,'tool',w.tool,'xp',w.xp,'requires',w.requires,'sort',w.sort) order by w.sort,w.id)
        from public.cat_works w where w.property_id=p.id
      ),'[]'::jsonb))
    from public.cat_properties p where p.kind='garage'
    union all
    select 'business',b.id,b.name,case when b.is_active then 'published' else 'disabled' end,to_jsonb(b)
    from public.cat_business b
    union all
    select 'car',c.id,c.name,case when c.is_active then 'published' else 'disabled' end,to_jsonb(c)
    from public.cat_cars c
    union all
    select d.object_type,d.object_id,coalesce(d.payload->>'name',d.object_id),'draft'::text,d.payload
    from public.admin_object_drafts d where d.status='draft'
  ) x;
  return jsonb_build_object('items',v_items);
end;
$$;


ALTER FUNCTION "public"."admin_object_list"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_object_publish"("p_object_type" "text", "p_object_id" "text", "p_reason" "text", "p_request_id" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'internal', 'pg_temp'
    AS $$
declare
  v_role text; v_payload jsonb; v_work jsonb; v_id text; v_requires text;
  v_template text; v_suffix text;
begin
  v_role:=internal.admin_actor_role();
  if v_role not in ('owner','admin') then raise exception 'admin_forbidden'; end if;
  if length(trim(coalesce(p_reason,'')))<3 then raise exception 'reason_required'; end if;
  if p_request_id is null then raise exception 'bad_request'; end if;
  select payload into v_payload from public.admin_object_drafts
    where object_type=p_object_type and object_id=p_object_id and status='draft' for update;
  if not found then raise exception 'draft_not_found'; end if;

  if p_object_type='house' then
    insert into public.cat_properties(id,kind,tier,name,price,is_story,flats,rent_per_hour,slots,is_active)
    values(p_object_id,'house',v_payload->>'tier',v_payload->>'name',(v_payload->>'price')::bigint,false,
      (v_payload->>'flats')::integer,(v_payload->>'rent_per_hour')::integer,0,true)
    on conflict(id) do update set tier=excluded.tier,name=excluded.name,price=excluded.price,
      flats=excluded.flats,rent_per_hour=excluded.rent_per_hour,is_active=true where public.cat_properties.kind='house';
    if not exists(select 1 from public.cat_properties where id=p_object_id and kind='house') then raise exception 'object_type_immutable'; end if;
    for v_work in select value from jsonb_array_elements(v_payload->'works') loop
      v_id:=v_work->>'id';
      insert into public.cat_works(id,property_id,name,description,cost,minutes,tool,xp,requires,sort)
      values(v_id,p_object_id,v_work->>'name',coalesce(v_work->>'description',''),
        (v_work->>'cost')::bigint,(v_work->>'minutes')::integer,v_work->>'tool',
        coalesce((v_work->>'xp')::integer,0),null,coalesce((v_work->>'sort')::integer,0))
      on conflict(id) do update set name=excluded.name,description=excluded.description,cost=excluded.cost,
        minutes=excluded.minutes,tool=excluded.tool,xp=excluded.xp,sort=excluded.sort
        where public.cat_works.property_id=excluded.property_id;
    end loop;
    for v_work in select value from jsonb_array_elements(v_payload->'works') loop
      v_requires:=nullif(v_work->>'requires','');
      if v_requires is not null and not exists(select 1 from public.cat_works where id=v_requires and property_id=p_object_id) then raise exception 'bad_work_requires'; end if;
      update public.cat_works set requires=v_requires where id=v_work->>'id' and property_id=p_object_id;
    end loop;
  elsif p_object_type='garage' then
    insert into public.cat_properties(id,kind,tier,name,price,is_story,flats,rent_per_hour,slots,is_active)
    values(p_object_id,'garage',v_payload->>'tier',v_payload->>'name',(v_payload->>'price')::bigint,false,0,0,(v_payload->>'slots')::integer,true)
    on conflict(id) do update set tier=excluded.tier,name=excluded.name,price=excluded.price,slots=excluded.slots,is_active=true
      where public.cat_properties.kind='garage';
    if not exists(select 1 from public.cat_properties where id=p_object_id and kind='garage') then raise exception 'object_type_immutable'; end if;
    v_template:=case v_payload->>'tier' when 'n' then 'g1' when 'u' then 'g3' when 'a' then 'g4' end;
    for v_work in
      select jsonb_build_object('id',w.id,'name',w.name,'description',w.description,'cost',w.cost,
        'minutes',w.minutes,'tool',w.tool,'xp',w.xp,'requires',w.requires,'sort',w.sort)
      from public.cat_works w where w.property_id=v_template order by w.sort,w.id
    loop
      v_suffix:=substring(v_work->>'id' from length(v_template)+2);
      v_id:=p_object_id||'_'||v_suffix;
      if exists(select 1 from public.cat_works where id=v_id and property_id<>p_object_id) then raise exception 'work_id_in_use'; end if;
      insert into public.cat_works(id,property_id,name,description,cost,minutes,tool,xp,requires,sort)
      values(v_id,p_object_id,v_work->>'name',coalesce(v_work->>'description',''),
        (v_work->>'cost')::bigint,(v_work->>'minutes')::integer,v_work->>'tool',
        coalesce((v_work->>'xp')::integer,0),null,coalesce((v_work->>'sort')::integer,0))
      on conflict(id) do update set name=excluded.name,description=excluded.description,cost=excluded.cost,
        minutes=excluded.minutes,tool=excluded.tool,xp=excluded.xp,sort=excluded.sort
        where public.cat_works.property_id=excluded.property_id;
    end loop;
    for v_work in
      select jsonb_build_object('id',w.id,'requires',w.requires)
      from public.cat_works w where w.property_id=v_template order by w.sort,w.id
    loop
      v_suffix:=substring(v_work->>'id' from length(v_template)+2);
      v_requires:=nullif(v_work->>'requires','');
      if v_requires is not null then v_requires:=p_object_id||'_'||substring(v_requires from length(v_template)+2); end if;
      update public.cat_works set requires=v_requires where id=p_object_id||'_'||v_suffix and property_id=p_object_id;
    end loop;
  elsif p_object_type='business' then
    insert into public.cat_business(id,name,cost,income_per_hour,min_level,icon,description,is_active)
    values(p_object_id,v_payload->>'name',(v_payload->>'cost')::bigint,(v_payload->>'income_per_hour')::bigint,
      (v_payload->>'min_level')::integer,coalesce(v_payload->>'icon','🏬'),coalesce(v_payload->>'description',''),true)
    on conflict(id) do update set name=excluded.name,cost=excluded.cost,income_per_hour=excluded.income_per_hour,
      min_level=excluded.min_level,icon=excluded.icon,description=excluded.description,is_active=true;
  elsif p_object_type='car' then
    insert into public.cat_cars(id,name,class,price,hp,color,body_style,is_active)
    values(p_object_id,v_payload->>'name',v_payload->>'class',(v_payload->>'price')::bigint,
      (v_payload->>'hp')::integer,coalesce(v_payload->>'color','#4b83ff'),coalesce(v_payload->>'body_style','s'),true)
    on conflict(id) do update set name=excluded.name,class=excluded.class,price=excluded.price,hp=excluded.hp,
      color=excluded.color,body_style=excluded.body_style,is_active=true;
  else raise exception 'bad_object_type'; end if;

  update public.admin_object_drafts set status='published',updated_by=auth.uid(),updated_at=now(),published_at=now()
    where object_type=p_object_type and object_id=p_object_id;
  insert into public.admin_audit_log(admin_user_id,action,reason,metadata)
  values(auth.uid(),'object_publish',trim(p_reason),jsonb_build_object('object_type',p_object_type,'object_id',p_object_id,'request_id',p_request_id));
  return jsonb_build_object('ok',true,'object_type',p_object_type,'object_id',p_object_id,'status','published');
end;
$$;


ALTER FUNCTION "public"."admin_object_publish"("p_object_type" "text", "p_object_id" "text", "p_reason" "text", "p_request_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_object_save_draft"("p_object_type" "text", "p_payload" "jsonb", "p_reason" "text", "p_request_id" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'internal', 'pg_temp'
    AS $_$
declare
  v_role text; v_id text; v_name text; v_work jsonb; v_work_id text;
  v_work_count integer := 0; v_existing_kind text;
begin
  v_role := internal.admin_actor_role();
  if v_role not in ('owner','admin') then raise exception 'admin_forbidden'; end if;
  if length(trim(coalesce(p_reason,''))) < 3 then raise exception 'reason_required'; end if;
  if p_request_id is null or p_payload is null or jsonb_typeof(p_payload)<>'object' then raise exception 'bad_request'; end if;
  if p_object_type not in ('house','garage','business','car') then raise exception 'bad_object_type'; end if;
  v_id := lower(trim(coalesce(p_payload->>'id','')));
  v_name := trim(coalesce(p_payload->>'name',''));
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
        v_work_count:=v_work_count+1;
        v_work_id:=lower(trim(coalesce(v_work->>'id','')));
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
      if coalesce((p_payload->>'slots')::integer,0) <> (case p_payload->>'tier' when 'n' then 1 when 'u' then 2 when 'a' then 3 else 0 end) then raise exception 'bad_garage_slots'; end if;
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
  on conflict(object_type,object_id) do update
    set payload=excluded.payload,status='draft',updated_by=auth.uid(),updated_at=now(),published_at=null;
  insert into public.admin_audit_log(admin_user_id,action,reason,metadata)
  values(auth.uid(),'object_draft_save',trim(p_reason),jsonb_build_object('object_type',p_object_type,'object_id',v_id,'request_id',p_request_id));
  return jsonb_build_object('ok',true,'object_type',p_object_type,'object_id',v_id,'status','draft');
end;
$_$;


ALTER FUNCTION "public"."admin_object_save_draft"("p_object_type" "text", "p_payload" "jsonb", "p_reason" "text", "p_request_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_object_set_active"("p_object_type" "text", "p_object_id" "text", "p_active" boolean, "p_reason" "text", "p_request_id" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'internal', 'pg_temp'
    AS $$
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
$$;


ALTER FUNCTION "public"."admin_object_set_active"("p_object_type" "text", "p_object_id" "text", "p_active" boolean, "p_reason" "text", "p_request_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_player_detail"("p_target_user" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public', 'pg_temp'
    AS $$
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
$$;


ALTER FUNCTION "public"."admin_player_detail"("p_target_user" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_racing_monitoring_snapshot"("p_hours" integer DEFAULT 24, "p_limit" integer DEFAULT 100) RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public', 'internal', 'pg_temp'
    AS $$
declare
  v_role text;
  v_hours integer := greatest(1, least(coalesce(p_hours,24), 720));
  v_limit integer := greatest(10, least(coalesce(p_limit,100), 200));
  v_cutoff timestamptz;
  v_summary jsonb;
  v_modes jsonb;
  v_alerts jsonb;
  v_results jsonb;
begin
  v_role := internal.admin_actor_role();
  if coalesce(v_role,'') not in ('owner','admin','moderator') then
    raise exception 'admin_forbidden';
  end if;
  v_cutoff := now() - make_interval(hours => v_hours);

  select jsonb_build_object(
    'races_total', count(*)::bigint,
    'players_total', count(distinct r.user_id)::bigint,
    'rewards_total', coalesce(sum(r.reward),0)::bigint,
    'distance_total_m', coalesce(sum(r.distance_m),0)::bigint,
    'collisions_total', coalesce(sum(r.collisions),0)::bigint,
    'coins_total', coalesce(sum(r.coins_count),0)::bigint,
    'coin_value_total', coalesce(sum(r.coins_value),0)::bigint,
    'successful_time_trials', count(*) filter (where r.mode='time' and r.successful)::bigint,
    'gold_medals', count(*) filter (where r.medal='gold')::bigint,
    'silver_medals', count(*) filter (where r.medal='silver')::bigint,
    'bronze_medals', count(*) filter (where r.medal='bronze')::bigint,
    'active_sessions', (select count(*) from public.player_racing_sessions s where s.started_at >= v_cutoff and s.status in ('active','paused'))::bigint,
    'expired_sessions', (select count(*) from public.player_racing_sessions s where s.started_at >= v_cutoff and s.status='expired')::bigint
  )
  into v_summary
  from public.player_racing_results r
  where r.created_at >= v_cutoff;

  select jsonb_build_object(
    'endless', jsonb_build_object(
      'runs', count(*) filter (where r.mode='endless')::bigint,
      'distance_m', coalesce(sum(r.distance_m) filter (where r.mode='endless'),0)::bigint,
      'rewards', coalesce(sum(r.reward) filter (where r.mode='endless'),0)::bigint
    ),
    'time', jsonb_build_object(
      'runs', count(*) filter (where r.mode='time')::bigint,
      'successful', count(*) filter (where r.mode='time' and r.successful)::bigint,
      'best_elapsed_ms', min(r.elapsed_ms) filter (where r.mode='time' and r.successful),
      'rewards', coalesce(sum(r.reward) filter (where r.mode='time'),0)::bigint
    ),
    'coins', jsonb_build_object(
      'runs', count(*) filter (where r.mode='coins')::bigint,
      'coins', coalesce(sum(r.coins_count) filter (where r.mode='coins'),0)::bigint,
      'coin_value', coalesce(sum(r.coins_value) filter (where r.mode='coins'),0)::bigint,
      'rewards', coalesce(sum(r.reward) filter (where r.mode='coins'),0)::bigint
    )
  )
  into v_modes
  from public.player_racing_results r
  where r.created_at >= v_cutoff;

  select coalesce(jsonb_agg(to_jsonb(a) order by
      case a.severity when 'high' then 1 else 2 end, a.last_at desc), '[]'::jsonb)
  into v_alerts
  from (
    select
      'racing_rapid_completions'::text as code,
      'high'::text as severity,
      r.user_id,
      coalesce(p.display_name,p.username,p.first_name,'Игрок') as player_name,
      'Слишком частые завершения гонок'::text as title,
      format('%s гонок завершено за последние 30 минут',count(*)) as details,
      count(*)::bigint as event_count,
      coalesce(sum(r.reward),0)::bigint as amount,
      max(r.created_at) as last_at
    from public.player_racing_results r
    join public.profiles p on p.id=r.user_id
    where r.created_at >= greatest(v_cutoff,now()-interval '30 minutes')
    group by r.user_id,p.display_name,p.username,p.first_name
    having count(*) >= 8

    union all

    select
      'racing_reward_over_cap','high',r.user_id,
      coalesce(p.display_name,p.username,p.first_name,'Игрок'),
      'Награда выше серверного лимита',
      format('Режим %s: начислено %s ₽',r.mode,r.reward),
      1::bigint,
      r.reward::bigint,
      r.created_at
    from public.player_racing_results r
    join public.profiles p on p.id=r.user_id
    where r.created_at >= v_cutoff
      and ((r.mode='endless' and r.reward>3000)
        or (r.mode='time' and r.reward>7000)
        or (r.mode='coins' and r.reward>5000))

    union all

    select
      'racing_elapsed_too_short','high',r.user_id,
      coalesce(p.display_name,p.username,p.first_name,'Игрок'),
      'Подозрительно короткая гонка',
      format('Режим %s: длительность %s мс (серверный минимум 5000 мс)',r.mode,r.elapsed_ms),
      1::bigint,
      r.reward::bigint,
      r.created_at
    from public.player_racing_results r
    join public.profiles p on p.id=r.user_id
    where r.created_at >= v_cutoff and r.elapsed_ms<5000
  ) a;

  select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc),'[]'::jsonb)
  into v_results
  from (
    select r.id,r.user_id,r.mode,r.difficulty,r.distance_m,r.elapsed_ms,
      r.coins_count,r.coins_value,r.collisions,r.bonuses_count,
      r.successful,r.medal,r.reward,r.created_at,
      coalesce(p.display_name,p.username,p.first_name,'Игрок') as player_name,
      s.car_model_id
    from public.player_racing_results r
    join public.profiles p on p.id=r.user_id
    left join public.player_racing_sessions s on s.id=r.session_id
    where r.created_at >= v_cutoff
    order by r.created_at desc
    limit v_limit
  ) x;

  return jsonb_build_object(
    'summary',coalesce(v_summary,'{}'::jsonb),
    'modes',coalesce(v_modes,'{}'::jsonb),
    'alerts',v_alerts,
    'results',v_results,
    'hours',v_hours,
    'generated_at',now()
  );
end;
$$;


ALTER FUNCTION "public"."admin_racing_monitoring_snapshot"("p_hours" integer, "p_limit" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_revoke_ban"("p_target_user" "uuid", "p_reason" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'pg_temp'
    AS $$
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
$$;


ALTER FUNCTION "public"."admin_revoke_ban"("p_target_user" "uuid", "p_reason" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_send_notification"("p_kind" "text", "p_title" "text", "p_body" "text", "p_target_user" "uuid" DEFAULT NULL::"uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'pg_temp'
    AS $$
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


ALTER FUNCTION "public"."admin_send_notification"("p_kind" "text", "p_title" "text", "p_body" "text", "p_target_user" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_set_ban"("p_target_user" "uuid", "p_reason" "text", "p_banned_until" timestamp with time zone DEFAULT NULL::timestamp with time zone) RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'pg_temp'
    AS $$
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
$$;


ALTER FUNCTION "public"."admin_set_ban"("p_target_user" "uuid", "p_reason" "text", "p_banned_until" timestamp with time zone) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_update_catalog"("p_catalog" "text", "p_id" "text", "p_values" "jsonb", "p_reason" "text", "p_request_id" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'pg_temp'
    AS $_$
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
$_$;


ALTER FUNCTION "public"."admin_update_catalog"("p_catalog" "text", "p_id" "text", "p_values" "jsonb", "p_reason" "text", "p_request_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_update_config"("p_key" "text", "p_value" "jsonb", "p_reason" "text", "p_request_id" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'pg_temp'
    AS $$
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


ALTER FUNCTION "public"."admin_update_config"("p_key" "text", "p_value" "jsonb", "p_reason" "text", "p_request_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."bump_talk"() RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'internal'
    AS $$
declare u uuid := internal.me();
begin
  update player_state set talks = talks + 1 where user_id = u;
end $$;


ALTER FUNCTION "public"."bump_talk"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."buy_business"("p_business" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'internal'
    AS $$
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
$$;


ALTER FUNCTION "public"."buy_business"("p_business" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."buy_car"("p_model" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'internal'
    AS $$
declare u uuid:=internal.me(); c cat_cars; v_cap int; v_have int; g text; price bigint;
begin
  perform internal.lock_player(u);
  select * into c from cat_cars where id=p_model;
  if not found then raise exception 'unknown_car'; end if;
  if not c.is_active then raise exception 'object_unavailable'; end if;
  select coalesce(sum(cp.slots),0) into v_cap from player_properties pp
    join cat_properties cp on cp.id=pp.property_id where pp.user_id=u and cp.kind='garage';
  select count(*) into v_have from player_cars where owner_id=u;
  if v_have>=v_cap then raise exception 'no_slots'; end if;
  select cp.id into g from player_properties pp join cat_properties cp on cp.id=pp.property_id
   where pp.user_id=u and cp.kind='garage'
     and (select count(*) from player_cars x where x.owner_id=u and x.garage_id=cp.id)<cp.slots
   order by cp.id limit 1;
  if g is null then raise exception 'no_slots'; end if;
  price:=c.price;
  if p_model in (select id from cat_cars order by md5(id||((now() at time zone 'utc')::date)::text) limit 2) then
    price:=round(c.price*0.85/100)*100;
  end if;
  perform internal.spend(u,price,'buy_car',p_model,false);
  insert into player_cars(owner_id,model_id,garage_id) values(u,p_model,g);
  return jsonb_build_object('garage',g,'price',price);
end;
$$;


ALTER FUNCTION "public"."buy_car"("p_model" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."buy_property"("p_id" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'internal'
    AS $$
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
$$;


ALTER FUNCTION "public"."buy_property"("p_id" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."buy_tool"("p_tool" "text", "p_to" integer) RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'internal'
    AS $$
declare u uuid := internal.me(); t cat_tools; lvl int; cost bigint;
        mult numeric[] := array[1, 1.5, 2.5, 4, 6];
begin
  perform internal.lock_player(u);
  select * into t from cat_tools where id = p_tool;
  if not found then raise exception 'unknown_tool'; end if;
  select level into lvl from player_tools where user_id = u and tool_id = p_tool;
  lvl := coalesce(lvl, 0);
  if p_to <> lvl + 1 or p_to > 5 then raise exception 'bad_level'; end if;
  cost := round(t.base_price * mult[p_to]);
  perform internal.spend(u, cost, 'buy_tool', p_tool || ':' || p_to, true);
  insert into player_tools(user_id, tool_id, level) values (u, p_tool, p_to)
  on conflict (user_id, tool_id) do update set level = excluded.level;
  update player_state set tool_purchases = tool_purchases + 1 where user_id = u;
  return jsonb_build_object('level', p_to, 'price', cost);
end $$;


ALTER FUNCTION "public"."buy_tool"("p_tool" "text", "p_to" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."car_deals"() RETURNS "jsonb"
    LANGUAGE "sql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select coalesce(jsonb_agg(id), '[]'::jsonb)
    from (select id from cat_cars order by md5(id || ((now() at time zone 'utc')::date)::text) limit 2) q
$$;


ALTER FUNCTION "public"."car_deals"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."check_my_achievements"("p_timezone_offset" integer DEFAULT 0) RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'internal'
    AS $$
declare
  u uuid := internal.me();
  v record;
  earned jsonb := '[]'::jsonb;
  metrics jsonb;
  rewards int[] := array[3000,10000,30000,100000];
  xps int[] := array[10,25,60,150];
  reps int[] := array[1,3,6,12];
  i int;
  aid text;
  amount bigint := 0;
  xp_add bigint := 0;
  rep_add bigint := 0;
  n int;
  v_local_time timestamp without time zone;
begin
  if u is null then raise exception 'not_authenticated'; end if;
  if p_timezone_offset is null or p_timezone_offset < -840 or p_timezone_offset > 720 then
    raise exception 'invalid_timezone_offset';
  end if;

  perform internal.lock_player(u);
  perform internal.finish_due(u);

  -- JavaScript getTimezoneOffset() is UTC minus local time.
  v_local_time := (now() at time zone 'UTC') - make_interval(mins => p_timezone_offset);
  if extract(hour from v_local_time)::integer between 2 and 4 then
    update player_state set night_visit_at=coalesce(night_visit_at,now()),updated_at=now()
     where user_id=u;
  end if;

  select jsonb_build_object(
    'done',(select count(*) from player_works where user_id=u and status='done'),
    'rest',(select count(*) from player_properties pp where pp.user_id=u and internal.prog(u,pp.property_id)>=100),
    'cars',(select count(*) from player_cars where owner_id=u),
    'earned',(select lifetime_earned from player_state where user_id=u),
    'spent',(select materials_spent from player_state where user_id=u),
    'tasks',(select count(*) from player_task_claims where user_id=u),
    'rep',internal.rep_level(u),
    'streak',(select coalesce(best,streak,0) from player_streak where user_id=u),
    'occ',(select coalesce(sum(case when internal.prog(u,pp.property_id)>=50 then floor(cp.flats*internal.prog(u,pp.property_id)/100.0) else 0 end),0)
           from player_properties pp join cat_properties cp on cp.id=pp.property_id where pp.user_id=u and cp.kind='house'),
    'biz',(select count(*) from player_business where user_id=u),
    'games',(select count(*) from player_minigame_runs where user_id=u and completed_at is not null),
    'events',(select events_solved from player_state where user_id=u),
    'tool',(select coalesce(max(level),0) from player_tools where user_id=u),
    'talk',(select talks from player_state where user_id=u),
    'gar',(select count(*) from player_properties pp join cat_properties cp on cp.id=pp.property_id where pp.user_id=u and cp.kind='garage'),
    'night',(select case when night_visit_at is null then 0 else 1 end from player_state where user_id=u)
  ) into metrics;

  for v in select * from (values
    ('build','done',array[1,10,50,150]),
    ('rest','rest',array[1,3,5,8]),
    ('cars','cars',array[1,3,5,7]),
    ('earn','earned',array[100000,1000000,10000000,50000000]),
    ('spent','spent',array[50000,500000,2000000,10000000]),
    ('task','tasks',array[5,15,30,60]),
    ('rep','rep',array[3,5,8,12]),
    ('strk','streak',array[3,7,14,30]),
    ('occ','occ',array[4,15,40,80]),
    ('biz','biz',array[1,2,3,5]),
    ('game','games',array[1,10,30,100]),
    ('evt','events',array[1,5,15,30]),
    ('tool','tool',array[2,3,4,5])
  ) as t(prefix,metric,targets)
  loop
    for i in 1..4 loop
      aid := v.prefix || (i-1)::text;
      if coalesce((metrics->>v.metric)::bigint,0) >= v.targets[i] then
        insert into player_achievements(user_id,achievement_id)
        values(u,aid) on conflict do nothing;
        get diagnostics n = row_count;
        if n > 0 then
          amount := amount + rewards[i];
          xp_add := xp_add + xps[i];
          rep_add := rep_add + reps[i];
          earned := earned || jsonb_build_array(jsonb_build_object('id',aid,'reward',rewards[i],'xp',xps[i],'rep',reps[i]));
        end if;
      end if;
    end loop;
  end loop;

  for aid in select unnest(array['sec1','sec2','sec3']) loop
    if (aid='sec1' and coalesce((metrics->>'talk')::int,0)>=100)
       or (aid='sec2' and coalesce((metrics->>'night')::int,0)>=1)
       or (aid='sec3' and coalesce((metrics->>'gar')::int,0)>=4) then
      insert into player_achievements(user_id,achievement_id) values(u,aid) on conflict do nothing;
      get diagnostics n = row_count;
      if n>0 then
        amount:=amount+25000; xp_add:=xp_add+100; rep_add:=rep_add+8;
        earned:=earned||jsonb_build_array(jsonb_build_object('id',aid,'reward',25000,'xp',100,'rep',8));
      end if;
    end if;
  end loop;

  if amount>0 then perform internal.credit(u,amount,'achievement','batch',true); end if;
  if xp_add>0 or rep_add>0 then
    update player_state set xp=xp+xp_add, rep_bonus=rep_bonus+rep_add, updated_at=now() where user_id=u;
  end if;
  return jsonb_build_object('new',earned,'metrics',metrics);
end;
$$;


ALTER FUNCTION "public"."check_my_achievements"("p_timezone_offset" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."claim_daily"() RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'internal'
    AS $$
declare u uuid := internal.me(); d date := (now() at time zone 'utc')::date;
        st player_streak; eff int; v_day int; cyc int; mult numeric; r cat_daily; sb cat_streak_bonus;
        m bigint; bm bigint := 0; n int; v_tool text;
begin
  perform internal.lock_player(u);
  insert into player_streak(user_id) values (u) on conflict do nothing;
  select * into st from player_streak where user_id = u for update;
  if st.last_day = d then raise exception 'already_claimed'; end if;
  eff := case when st.last_day = d - 1 then st.streak else 0 end;
  v_day := eff % 10 + 1;
  cyc := eff / 10;
  mult := (1 + least(cyc, 3) * 0.25) * (1 + (internal.rep_level(u) - 1) * 0.02);
  select * into r from cat_daily where day = v_day;
  insert into player_reward_history(user_id, kind, day, detail)
  values (u, 'daily', d, jsonb_build_object('day', v_day, 'streak', eff + 1)) on conflict do nothing;
  get diagnostics n = row_count;
  if n = 0 then raise exception 'already_claimed'; end if;
  update player_streak set last_day = d, streak = eff + 1, best = greatest(best, eff + 1) where user_id = u;
  m := round(r.money * mult / 100) * 100;
  if m > 0 then perform internal.credit(u, m, 'daily', v_day::text, true); end if;
  if r.xp > 0 then update player_state set xp = xp + r.xp where user_id = u; end if;
  if r.tool_up then
    select tool_id into v_tool from player_tools where user_id = u and level < 5 order by level, tool_id limit 1;
    if v_tool is not null then update player_tools set level = level + 1 where user_id = u and tool_id = v_tool; end if;
  end if;
  if r.unlock is not null then
    insert into player_unlocks(user_id, kind, ref, source)
    values (u, r.unlock ->> 't', coalesce(r.unlock ->> 'rar', r.unlock ->> 'id'), 'daily' || v_day);
  end if;
  select * into sb from cat_streak_bonus where streak = eff + 1;
  if found then
    bm := sb.money;
    if bm > 0 then perform internal.credit(u, bm, 'daily_streak', (eff + 1)::text, true); end if;
    if sb.unlock is not null then
      insert into player_unlocks(user_id, kind, ref, source)
      values (u, sb.unlock ->> 't', coalesce(sb.unlock ->> 'rar', sb.unlock ->> 'id'), 'streak' || (eff + 1));
    end if;
  end if;
  perform internal.check_rep(u);
  return jsonb_build_object('day', v_day, 'streak', eff + 1, 'money', m + bm);
end $$;


ALTER FUNCTION "public"."claim_daily"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."claim_rent"("p_id" "uuid" DEFAULT NULL::"uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'internal'
    AS $$
declare u uuid := internal.me(); total bigint;
begin
  perform internal.lock_player(u);
  perform internal.accrue_rent(u);
  with c as (
    update rent_payments set claimed_at = now()
     where user_id = u and claimed_at is null and (p_id is null or id = p_id)
    returning amount
  )
  select coalesce(sum(amount), 0) into total from c;
  if total > 0 then perform internal.credit(u, total, 'rent', null, true); end if;
  return jsonb_build_object('claimed', total);
end $$;


ALTER FUNCTION "public"."claim_rent"("p_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."claim_task"("p_task" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'internal'
    AS $$
declare u uuid := internal.me(); t cat_tasks; per date; val bigint; n int;
begin
  perform internal.lock_player(u);
  perform internal.finish_due(u);
  select * into t from cat_tasks where id = p_task and enabled;
  if not found then raise exception 'unknown_task'; end if;
  val := internal.metric(u, t.metric);
  if val is null then raise exception 'unsupported_metric'; end if;
  if t.category = 'daily' then
    per := (now() at time zone 'utc')::date;
    val := val - coalesce((internal.daily_base(u) ->> t.metric)::bigint, 0);
  else
    per := date '1970-01-01';
  end if;
  if val < t.target then raise exception 'not_complete'; end if;
  insert into player_task_claims(user_id, task_id, period) values (u, p_task, per) on conflict do nothing;
  get diagnostics n = row_count;
  if n = 0 then raise exception 'already_claimed'; end if;
  if t.reward > 0 then perform internal.credit(u, t.reward, 'task', p_task, true); end if;
  update player_state set xp = xp + t.xp, updated_at = now() where user_id = u;
  return jsonb_build_object('reward', t.reward, 'xp', t.xp);
end $$;


ALTER FUNCTION "public"."claim_task"("p_task" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."finish_minigame"("p_session_id" "uuid", "p_score" integer) RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'internal', 'pg_temp'
    AS $$
declare u uuid:=internal.me(); r public.player_minigame_runs%rowtype; v_reward bigint; v_count bigint; v_min interval;
begin
  if p_score is null or p_score<0 or p_score>100 then raise exception 'bad_minigame_score'; end if;
  perform internal.lock_player(u);
  select * into r from public.player_minigame_runs where id=p_session_id and user_id=u for update;
  if not found then raise exception 'minigame_session_not_found'; end if;
  if r.completed_at is not null then raise exception 'minigame_already_finished'; end if;
  if r.started_at<now()-interval '10 minutes' then raise exception 'minigame_session_expired'; end if;
  v_min:=case r.game_id when 'wire' then interval '8 seconds' when 'leak' then interval '18 seconds' when 'trash' then interval '4 seconds' when 'del' then interval '18 seconds' end;
  if now()-r.started_at<v_min then raise exception 'minigame_too_fast'; end if;
  v_reward:=case when p_score=100 then 3000 when p_score>=50 then 2000 when p_score>=25 then 1000 else 0 end;
  update public.player_minigame_runs set score=p_score,reward=v_reward,completed_at=now() where id=p_session_id;
  if v_reward>0 then perform internal.credit(u,v_reward,'minigame',r.game_id,true); end if;
  select count(*) into v_count from public.player_minigame_runs where user_id=u and completed_at is not null;
  return jsonb_build_object('score',p_score,'reward',v_reward,'game_id',r.game_id,'completed_at',now(),'games_played',v_count);
end; $$;


ALTER FUNCTION "public"."finish_minigame"("p_session_id" "uuid", "p_score" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."finish_race"("p_session_id" "uuid", "p_actions" "jsonb") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare
  v_user uuid := auth.uid();
  v_session public.player_racing_sessions%rowtype;
  v_track public.racing_tracks%rowtype;
  v_elapsed integer;
  v_total_distance integer;
  v_lane_at integer;
  v_last_lane integer := 1;
  v_last_t integer := 0;
  v_min_shift integer;
  v_action jsonb;
  v_obj jsonb;
  v_normalized jsonb := '[]'::jsonb;
  v_t integer;
  v_new_lane integer;
  v_action_distance integer;
  v_coin_count integer := 0;
  v_coin_value bigint := 0;
  v_collision integer := 0;
  v_bonus_count integer := 0;
  v_reward bigint := 0;
  v_success boolean := false;
  v_medal text;
  v_result jsonb;
  v_old_distance integer;
  v_old_elapsed integer;
  v_old_coins bigint;
  v_new_record boolean := false;
begin
  if v_user is null then raise exception 'not_authenticated'; end if;
  if p_session_id is null then raise exception 'bad_racing_session'; end if;
  if coalesce(jsonb_typeof(p_actions),'')<>'array' or jsonb_array_length(p_actions)>1000 then
    raise exception 'bad_racing_actions';
  end if;
  perform internal.lock_player(v_user);
  select * into v_session from public.player_racing_sessions
    where id=p_session_id and user_id=v_user for update;
  if not found then raise exception 'racing_session_not_found'; end if;
  if v_session.status='finished' then
    return v_session.result || jsonb_build_object('already_finished',true);
  end if;
  if v_session.status<>'active' then raise exception 'racing_session_expired'; end if;
  if now()>v_session.expires_at then
    update public.player_racing_sessions set status='expired',finished_at=now() where id=v_session.id;
    raise exception 'racing_session_expired';
  end if;
  select * into v_track from public.racing_tracks where id=v_session.track_id;
  v_elapsed:=greatest(0,floor(extract(epoch from (now()-v_session.started_at))*1000)::integer);
  if v_elapsed<5000 then raise exception 'racing_too_fast'; end if;
  if v_session.mode='time' then
    v_total_distance:=least(v_track.distance_m,
      floor(internal.race_distance_m(least(v_elapsed,v_track.time_limit_ms),v_session.mode,
      v_session.difficulty,v_session.car_hp,v_session.car_condition))::integer);
  else
    v_total_distance:=floor(internal.race_distance_m(least(v_elapsed,v_track.duration_ms),v_session.mode,
      v_session.difficulty,v_session.car_hp,v_session.car_condition))::integer;
  end if;
  v_min_shift:=case v_session.car_class
    when 'economy' then 220 when 'comfort' then 190 when 'suv' then 210
    when 'business' then 180 when 'sport' then 140 when 'premium' then 165 else 200 end;
  for v_action in
    select value from jsonb_array_elements(p_actions) with ordinality as a(value,ord) order by ord
  loop
    if jsonb_typeof(v_action)<>'object' or not (v_action ? 't') or not (v_action ? 'lane') then
      raise exception 'bad_racing_action';
    end if;
    begin
      v_t:=(v_action->>'t')::integer;
      v_new_lane:=(v_action->>'lane')::integer;
    exception when others then raise exception 'bad_racing_action'; end;
    if v_t<0 or v_t>v_elapsed or v_t<v_last_t or v_new_lane<0 or v_new_lane>3 then
      raise exception 'bad_racing_action';
    end if;
    if abs(v_new_lane-v_last_lane)<>1 or v_t-v_last_t<v_min_shift then
      raise exception 'impossible_racing_control';
    end if;
    v_action_distance:=floor(internal.race_distance_m(v_t,v_session.mode,v_session.difficulty,
      v_session.car_hp,v_session.car_condition))::integer;
    v_normalized:=v_normalized||jsonb_build_array(jsonb_build_object(
      't',v_t,'lane',v_new_lane,'distance_m',v_action_distance
    ));
    v_last_t:=v_t;
    v_last_lane:=v_new_lane;
  end loop;
  for v_obj in
    select value from jsonb_array_elements(v_session.world) as x(value)
    order by (value->>'distance_m')::integer,
      case when value->>'kind' in ('car','truck','bus') then 0 else 1 end
  loop
    if (v_obj->>'distance_m')::integer>v_total_distance then exit; end if;
    v_lane_at:=1;
    for v_action in
      select value from jsonb_array_elements(v_normalized) as a(value)
      order by (value->>'distance_m')::integer,(value->>'t')::integer
    loop
      if (v_action->>'distance_m')::integer<=(v_obj->>'distance_m')::integer then
        v_lane_at:=(v_action->>'lane')::integer;
      else exit;
      end if;
    end loop;
    if v_lane_at=(v_obj->>'lane')::integer then
      if v_obj->>'kind' in ('car','truck','bus') then
        v_collision:=1;
        v_total_distance:=(v_obj->>'distance_m')::integer;
        exit;
      elsif v_obj->>'kind' in ('coin','silver','gold') then
        v_coin_count:=v_coin_count+1;
        v_coin_value:=v_coin_value+coalesce((v_obj->>'value')::bigint,0);
      else
        v_bonus_count:=v_bonus_count+1;
      end if;
    end if;
  end loop;
  if v_session.mode='time' then
    v_success:=v_collision=0 and v_elapsed<=v_track.time_limit_ms and v_total_distance>=v_track.distance_m;
    if v_collision=0 and v_elapsed<v_track.time_limit_ms and v_total_distance<v_track.distance_m then
      raise exception 'racing_not_finished';
    end if;
    if v_success then
      v_medal:=case
        when v_elapsed<=floor(v_track.time_limit_ms*0.72) then 'gold'
        when v_elapsed<=floor(v_track.time_limit_ms*0.88) then 'silver'
        else 'bronze' end;
      v_reward:=least(7000,v_track.base_reward+least(v_coin_value,1000));
    end if;
  elsif v_session.mode='endless' then
    if v_collision=0 and v_elapsed<v_track.duration_ms then raise exception 'racing_not_finished'; end if;
    v_success:=v_total_distance>0;
    v_reward:=least(3000,(floor(v_total_distance/100.0)::bigint*20)+least(v_coin_value,2000));
  else
    if v_collision=0 and v_elapsed<v_track.duration_ms then raise exception 'racing_not_finished'; end if;
    v_success:=true;
    v_reward:=least(5000,v_coin_value);
  end if;
  select best_distance_m,best_elapsed_ms,best_coins_value
    into v_old_distance,v_old_elapsed,v_old_coins
    from public.player_racing_records
    where user_id=v_user and mode=v_session.mode and difficulty=v_session.difficulty;
  if not found then
    v_new_record:=true;
  elsif v_session.mode='endless' then
    v_new_record:=v_total_distance>coalesce(v_old_distance,0);
  elsif v_session.mode='coins' then
    v_new_record:=v_coin_value>coalesce(v_old_coins,0);
  elsif v_session.mode='time' and v_success then
    v_new_record:=v_old_elapsed is null or v_elapsed<v_old_elapsed;
  end if;
  if v_reward>0 then perform internal.credit(v_user,v_reward,'racing',v_session.id::text,true); end if;
  insert into public.player_racing_results(
    session_id,user_id,mode,difficulty,distance_m,elapsed_ms,coins_count,coins_value,
    collisions,bonuses_count,successful,medal,reward
  ) values (
    v_session.id,v_user,v_session.mode,v_session.difficulty,greatest(0,v_total_distance),v_elapsed,
    v_coin_count,v_coin_value,v_collision,v_bonus_count,v_success,v_medal,v_reward
  );
  insert into public.player_racing_records(
    user_id,mode,difficulty,best_distance_m,best_elapsed_ms,best_coins_count,best_coins_value,best_reward,best_medal,updated_at
  ) values (
    v_user,v_session.mode,v_session.difficulty,greatest(0,v_total_distance),
    case when v_session.mode='time' and v_success then v_elapsed else null end,
    v_coin_count,v_coin_value,v_reward,v_medal,now()
  )
  on conflict(user_id,mode,difficulty) do update set
    best_distance_m=greatest(public.player_racing_records.best_distance_m,excluded.best_distance_m),
    best_elapsed_ms=case
      when excluded.best_elapsed_ms is null then public.player_racing_records.best_elapsed_ms
      when public.player_racing_records.best_elapsed_ms is null then excluded.best_elapsed_ms
      else least(public.player_racing_records.best_elapsed_ms,excluded.best_elapsed_ms) end,
    best_coins_count=greatest(public.player_racing_records.best_coins_count,excluded.best_coins_count),
    best_coins_value=greatest(public.player_racing_records.best_coins_value,excluded.best_coins_value),
    best_reward=greatest(public.player_racing_records.best_reward,excluded.best_reward),
    best_medal=case
      when excluded.best_medal='gold' then 'gold'
      when excluded.best_medal='silver' and public.player_racing_records.best_medal is distinct from 'gold' then 'silver'
      when public.player_racing_records.best_medal is null then excluded.best_medal
      else public.player_racing_records.best_medal end,
    updated_at=now();
  insert into public.player_racing_statistics(user_id) values(v_user) on conflict(user_id) do nothing;
  update public.player_racing_statistics set
    endless_best_distance=case when v_session.mode='endless' then greatest(endless_best_distance,v_total_distance) else endless_best_distance end,
    endless_best_coin_value=case when v_session.mode='endless' then greatest(endless_best_coin_value,v_coin_value) else endless_best_coin_value end,
    coins_best_value=case when v_session.mode='coins' then greatest(coins_best_value,v_coin_value) else coins_best_value end,
    time_best_ms=case when v_session.mode='time' and v_success then least(coalesce(time_best_ms,v_elapsed),v_elapsed) else time_best_ms end,
    time_trials_completed=time_trials_completed+case when v_session.mode='time' and v_success then 1 else 0 end,
    total_runs=total_runs+1,total_distance_m=total_distance_m+greatest(0,v_total_distance),
    total_collisions=total_collisions+v_collision,total_coins=total_coins+v_coin_count,
    total_coin_value=total_coin_value+v_coin_value,total_rewards=total_rewards+v_reward,updated_at=now()
  where user_id=v_user;
  v_result:=jsonb_build_object(
    'session_id',v_session.id,'mode',v_session.mode,'difficulty',v_session.difficulty,
    'distance_m',greatest(0,v_total_distance),'elapsed_ms',v_elapsed,
    'coins_count',v_coin_count,'coins_value',v_coin_value,'collisions',v_collision,
    'bonuses_count',v_bonus_count,'successful',v_success,'medal',v_medal,
    'reward',v_reward,'new_record',v_new_record,'finished_at',now()
  );
  update public.player_racing_sessions
    set status='finished',finished_at=now(),reward=v_reward,result=v_result
    where id=v_session.id;
  return v_result;
end;
$$;


ALTER FUNCTION "public"."finish_race"("p_session_id" "uuid", "p_actions" "jsonb") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."game_bootstrap"() RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'internal'
    AS $$
declare u uuid := internal.me(); sb bigint;
begin
  select (value #>> '{}')::bigint into sb from game_config where key = 'start_balance';
  insert into player_state(user_id, balance) values (u, sb) on conflict (user_id) do nothing;
  if found then
    insert into transactions(user_id, kind, amount, counts_as_earned, ref)
      values (u, 'start_balance', sb, false, null);
    perform internal.notify(u, 'message', 'Баба Зина', 'Сосед, у меня опять батарея холодная! Посмотри, пожалуйста.');
  end if;
  insert into player_properties(user_id, property_id) values (u, 'zina') on conflict do nothing;
  insert into player_tools(user_id, tool_id, level)
    values (u, 'hammer', 1), (u, 'screw', 1), (u, 'clean', 1)
    on conflict (user_id, tool_id) do nothing;
  insert into player_streak(user_id) values (u) on conflict do nothing;
  perform internal.lock_player(u);
  perform internal.finish_due(u);
  perform internal.accrue_rent(u);
  perform internal.daily_base(u);
  perform internal.check_rep(u);
  update profiles set last_seen = now() where id = u;
  return jsonb_build_object(
    'server_time', now(),
    'state', (select to_jsonb(s) from player_state s where s.user_id = u),
    'properties', coalesce((select jsonb_agg(property_id) from player_properties where user_id = u), '[]'::jsonb),
    'works', coalesce((select jsonb_agg(jsonb_build_object('work_id', work_id, 'status', status, 'started_at', started_at, 'ends_at', ends_at)) from player_works where user_id = u), '[]'::jsonb),
    'tools', coalesce((select jsonb_object_agg(tool_id, level) from player_tools where user_id = u), '{}'::jsonb),
    'claims', coalesce((select jsonb_agg(jsonb_build_object('task_id', task_id, 'period', period)) from player_task_claims where user_id = u), '[]'::jsonb),
    'rent', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'source', source, 'amount', amount, 'created_at', created_at) order by created_at) from rent_payments where user_id = u and claimed_at is null), '[]'::jsonb),
    'notifications', coalesce((select jsonb_agg(x) from (select id, kind, from_name, body, created_at, read_at from notifications where user_id = u order by created_at desc limit 30) x), '[]'::jsonb),
    'district', coalesce((select jsonb_agg(jsonb_build_object('obj_id', obj_id, 'status', status, 'ends_at', ends_at)) from player_district where user_id = u), '[]'::jsonb),
    'business', coalesce((select jsonb_object_agg(biz_id, level) from player_business where user_id = u), '{}'::jsonb),
    'streak', (select to_jsonb(s) from player_streak s where s.user_id = u),
    'cars', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'model_id', model_id, 'garage_id', garage_id, 'condition', condition, 'status', status)) from player_cars where owner_id = u), '[]'::jsonb),
    'rep', jsonb_build_object('points', internal.rep_points(u), 'level', internal.rep_level(u)),
    'unlocks', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'kind', kind, 'ref', ref, 'source', source)) from player_unlocks where user_id = u and consumed_at is null), '[]'::jsonb),
    'equipped_title', (select equipped_title from profiles where id = u),
    'deals', public.car_deals()
  );
end
$$;


ALTER FUNCTION "public"."game_bootstrap"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."get_minigame_status"() RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'internal', 'pg_temp'
    AS $$
declare u uuid := internal.me(); b jsonb;
begin
  b:=internal.daily_base(u);
  return jsonb_build_object(
    'games',coalesce((select jsonb_object_agg(game_id,last_played) from (
      select game_id,max(completed_at) as last_played from public.player_minigame_runs
      where user_id=u and completed_at is not null group by game_id
    ) s),'{}'::jsonb),
    'games_played',(select count(*) from public.player_minigame_runs where user_id=u and completed_at is not null),
    'daily_base',coalesce((b->>'mg')::bigint,0)
  );
end; $$;


ALTER FUNCTION "public"."get_minigame_status"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."get_my_achievement_shelf"() RETURNS "text"[]
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'internal'
    AS $$
declare u uuid := internal.me();
begin
  if u is null then raise exception 'not_authenticated'; end if;
  return coalesce(
    (select array_agg(achievement_id order by slot)
       from public.player_achievement_shelf
      where user_id = u),
    array[]::text[]
  );
end;
$$;


ALTER FUNCTION "public"."get_my_achievement_shelf"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."get_my_profile_visitors"("p_limit" integer DEFAULT 30) RETURNS TABLE("visitor_id" "uuid", "username" "text", "first_name" "text", "photo_url" "text", "display_name" "text", "avatar_kind" "text", "avatar_data" "text", "avatar_frame" "text", "last_seen_at" timestamp with time zone, "total_visits" bigint)
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public', 'pg_temp'
    AS $$
  select
    p.id,
    p.username,
    p.first_name,
    p.photo_url,
    coalesce(
      nullif(btrim(p.display_name), ''),
      nullif(btrim(p.username), ''),
      nullif(btrim(p.first_name), ''),
      'Игрок'
    ),
    p.avatar_kind,
    p.avatar_data,
    p.avatar_frame,
    max(pv.last_seen_at),
    sum(pv.visit_count)::bigint
  from public.profile_visits pv
  join public.profiles p on p.id=pv.visitor_id
  where pv.profile_id=auth.uid()
  group by p.id,p.username,p.first_name,p.photo_url,p.display_name,p.avatar_kind,p.avatar_data,p.avatar_frame
  order by max(pv.last_seen_at) desc
  limit greatest(1,least(coalesce(p_limit,30),100))
$$;


ALTER FUNCTION "public"."get_my_profile_visitors"("p_limit" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."get_my_racing_stats"() RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare
  v_user uuid:=auth.uid();
  v_stats jsonb;
  v_records jsonb;
  v_recent jsonb;
  v_daily_base jsonb;
  v_daily_metrics jsonb;
begin
  if v_user is null then raise exception 'not_authenticated'; end if;
  v_daily_base:=internal.daily_base(v_user);
  v_daily_metrics:=jsonb_build_object(
    'race_distance',internal.metric(v_user,'race_distance'),
    'race_coins',internal.metric(v_user,'race_coins'),
    'race_runs',internal.metric(v_user,'race_runs'),
    'race_time',internal.metric(v_user,'race_time'),
    'race_clean',internal.metric(v_user,'race_clean')
  );
  select to_jsonb(s) into v_stats from public.player_racing_statistics s where s.user_id=v_user;
  select coalesce(jsonb_agg(to_jsonb(r) order by r.mode,r.difficulty),'[]'::jsonb)
    into v_records from public.player_racing_records r where r.user_id=v_user;
  select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc),'[]'::jsonb)
    into v_recent from (
      select mode,difficulty,distance_m,elapsed_ms,coins_count,coins_value,collisions,
        successful,medal,reward,created_at
      from public.player_racing_results where user_id=v_user order by created_at desc limit 20
    ) x;
  return jsonb_build_object(
    'statistics',coalesce(v_stats,'{}'::jsonb),
    'records',v_records,'recent',v_recent,
    'daily_base',coalesce(v_daily_base,'{}'::jsonb),
    'daily_metrics',v_daily_metrics
  );
end;
$$;


ALTER FUNCTION "public"."get_my_racing_stats"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."get_player_leaderboard"("p_metric" "text" DEFAULT 'earned'::"text", "p_limit" integer DEFAULT 50) RETURNS TABLE("place" bigint, "profile_id" "uuid", "username" "text", "first_name" "text", "photo_url" "text", "display_name" "text", "avatar_kind" "text", "avatar_data" "text", "avatar_frame" "text", "metric_value" bigint)
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public', 'pg_temp'
    AS $$
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  if p_metric not in ('earned','balance','xp') then raise exception 'invalid_metric'; end if;
  return query
  with ranked as (
    select
      p.id,
      p.username,
      p.first_name,
      p.photo_url,
      coalesce(
        nullif(btrim(p.display_name), ''),
        nullif(btrim(p.username), ''),
        nullif(btrim(p.first_name), ''),
        'Игрок'
      ) as resolved_display_name,
      p.avatar_kind,
      p.avatar_data,
      p.avatar_frame,
      case p_metric
        when 'earned' then coalesce(ps.lifetime_earned,0)
        when 'balance' then coalesce(ps.balance,0)
        when 'xp' then coalesce(ps.xp,0)
      end::bigint as score
    from public.profiles p
    left join public.player_state ps on ps.user_id=p.id
  )
  select
    row_number() over(order by r.score desc,r.id),
    r.id,
    r.username,
    r.first_name,
    r.photo_url,
    r.resolved_display_name,
    r.avatar_kind,
    r.avatar_data,
    r.avatar_frame,
    r.score
  from ranked r
  order by r.score desc,r.id
  limit greatest(1,least(coalesce(p_limit,50),100));
end
$$;


ALTER FUNCTION "public"."get_player_leaderboard"("p_metric" "text", "p_limit" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."get_profile_rating_summary"("p_profile_id" "uuid" DEFAULT NULL::"uuid") RETURNS TABLE("likes" bigint, "dislikes" bigint, "my_vote" smallint)
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public', 'pg_temp'
    AS $$
 select count(*) filter(where value=1)::bigint,
        count(*) filter(where value=-1)::bigint,
        (select pr.value from public.profile_ratings pr where pr.profile_id=coalesce(p_profile_id,auth.uid()) and pr.voter_id=auth.uid())
 from public.profile_ratings where profile_id=coalesce(p_profile_id,auth.uid())
$$;


ALTER FUNCTION "public"."get_profile_rating_summary"("p_profile_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."get_public_player_profile"("p_profile_id" "uuid") RETURNS TABLE("profile_id" "uuid", "display_name" "text", "bio" "text", "photo_url" "text", "avatar_kind" "text", "avatar_data" "text", "avatar_frame" "text", "lifetime_earned" bigint, "balance" bigint, "xp" bigint, "completed_repairs" bigint, "completed_tasks" bigint, "minigames_played" bigint, "events_solved" bigint, "cars_owned" bigint, "businesses_owned" bigint, "achievements_count" bigint, "houses_owned" bigint)
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public', 'pg_temp'
    AS $$
  select
    p.id,
    coalesce(
      nullif(btrim(p.display_name), ''),
      nullif(btrim(p.username), ''),
      nullif(btrim(p.first_name), ''),
      'Игрок'
    ),
    coalesce(p.bio,''),
    p.photo_url,
    coalesce(p.avatar_kind,'tg'),
    p.avatar_data,
    p.avatar_frame,
    coalesce(ps.lifetime_earned,0),
    coalesce(ps.balance,0),
    coalesce(ps.xp,0),
    (select count(*) from public.player_works w where w.user_id=p.id and w.status='done'),
    (select count(*) from public.player_task_claims t where t.user_id=p.id),
    (select count(*) from public.player_minigame_runs mg where mg.user_id=p.id and mg.completed_at is not null),
    coalesce(ps.events_solved,0),
    (select count(*) from public.player_cars c where c.owner_id=p.id),
    (select count(*) from public.player_business b where b.user_id=p.id),
    (select count(*) from public.player_achievements a where a.user_id=p.id),
    (select count(*) from public.player_properties pp join public.cat_properties cp on cp.id=pp.property_id where pp.user_id=p.id and cp.kind='house')
  from public.profiles p
  left join public.player_state ps on ps.user_id=p.id
  where p.id=p_profile_id
  limit 1
$$;


ALTER FUNCTION "public"."get_public_player_profile"("p_profile_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."get_public_player_racing_stats"("p_profile_id" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare
  v_user uuid:=auth.uid();
  v_result jsonb;
begin
  if v_user is null then raise exception 'not_authenticated'; end if;
  if p_profile_id is null then raise exception 'profile_not_found'; end if;
  select jsonb_build_object(
    'total_runs',coalesce(s.total_runs,0),
    'total_distance_m',coalesce(s.total_distance_m,0),
    'total_collisions',coalesce(s.total_collisions,0),
    'total_coins',coalesce(s.total_coins,0),
    'total_coin_value',coalesce(s.total_coin_value,0),
    'total_rewards',coalesce(s.total_rewards,0),
    'endless_best_distance',coalesce(s.endless_best_distance,0),
    'coins_best_value',coalesce(s.coins_best_value,0),
    'time_best_ms',s.time_best_ms,
    'time_trials_completed',coalesce(s.time_trials_completed,0)
  ) into v_result
  from public.profiles p
  left join public.player_racing_statistics s on s.user_id=p.id
  where p.id=p_profile_id;
  if v_result is null then raise exception 'profile_not_found'; end if;
  return v_result;
end;
$$;


ALTER FUNCTION "public"."get_public_player_racing_stats"("p_profile_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."get_racing_leaderboard"("p_metric" "text", "p_limit" integer DEFAULT 20) RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare v_user uuid:=auth.uid(); v_rows jsonb;
begin
  if v_user is null then raise exception 'not_authenticated'; end if;
  if p_metric not in ('distance','time','coins') then raise exception 'bad_racing_metric'; end if;
  if p_metric='distance' then
    select coalesce(jsonb_agg(jsonb_build_object(
      'rank',q.rn,'user_id',q.user_id,'display_name',q.display_name,'value',q.value
    ) order by q.rn),'[]'::jsonb) into v_rows
    from (
      select row_number() over(order by r.best_distance_m desc,r.updated_at asc) rn,
        r.user_id,coalesce(nullif(p.display_name,''),nullif(p.username,''),nullif(p.first_name,''),'Игрок') display_name,
        r.best_distance_m value
      from public.player_racing_records r join public.profiles p on p.id=r.user_id
      where r.mode='endless' and r.best_distance_m>0
      order by r.best_distance_m desc,r.updated_at asc limit greatest(1,least(100,coalesce(p_limit,20)))
    ) q;
  elsif p_metric='coins' then
    select coalesce(jsonb_agg(jsonb_build_object(
      'rank',q.rn,'user_id',q.user_id,'display_name',q.display_name,'value',q.value
    ) order by q.rn),'[]'::jsonb) into v_rows
    from (
      select row_number() over(order by r.best_coins_value desc,r.updated_at asc) rn,
        r.user_id,coalesce(nullif(p.display_name,''),nullif(p.username,''),nullif(p.first_name,''),'Игрок') display_name,
        r.best_coins_value value
      from public.player_racing_records r join public.profiles p on p.id=r.user_id
      where r.mode='coins' and r.best_coins_value>0
      order by r.best_coins_value desc,r.updated_at asc limit greatest(1,least(100,coalesce(p_limit,20)))
    ) q;
  else
    select coalesce(jsonb_agg(jsonb_build_object(
      'rank',q.rn,'user_id',q.user_id,'display_name',q.display_name,'value',q.value
    ) order by q.rn),'[]'::jsonb) into v_rows
    from (
      select row_number() over(order by r.best_elapsed_ms asc,r.updated_at asc) rn,
        r.user_id,coalesce(nullif(p.display_name,''),nullif(p.username,''),nullif(p.first_name,''),'Игрок') display_name,
        r.best_elapsed_ms value
      from public.player_racing_records r join public.profiles p on p.id=r.user_id
      where r.mode='time' and r.best_elapsed_ms is not null
      order by r.best_elapsed_ms asc,r.updated_at asc limit greatest(1,least(100,coalesce(p_limit,20)))
    ) q;
  end if;
  return jsonb_build_object('metric',p_metric,'entries',v_rows);
end;
$$;


ALTER FUNCTION "public"."get_racing_leaderboard"("p_metric" "text", "p_limit" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."get_random_event"("p_weather" "text" DEFAULT NULL::"text", "p_winter" boolean DEFAULT false) RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'internal', 'pg_temp'
    AS $$
declare u uuid:=internal.me(); st public.player_event_state; ev public.player_random_events; weather_event smallint;
begin
 perform internal.lock_player(u);
 insert into public.player_event_state(user_id) values(u) on conflict(user_id) do nothing;
 select * into st from public.player_event_state where user_id=u for update;
 if st.active_event_id is not null then
  select * into ev from public.player_random_events where id=st.active_event_id and user_id=u and resolved_at is null;
  if found then return jsonb_build_object('event_id',ev.id,'event_key',ev.event_key,'created_at',ev.created_at,'available',true); end if;
  update public.player_event_state set active_event_id=null where user_id=u;
 end if;
 if now()<st.next_event_at then return jsonb_build_object('available',false,'next_event_at',st.next_event_at); end if;
 weather_event:=case p_weather when 'storm' then 6 when 'heavy' then 7 when 'snow' then 8 when 'blizzard' then 8 when 'wind' then 9 when 'sunny' then 10 else null end;
 if random()<0.6 and weather_event is not null then
  insert into public.player_random_events(user_id,event_key) values(u,weather_event) returning * into ev;
 elsif p_winter and random()<0.3 then
  insert into public.player_random_events(user_id,event_key) values(u,11) returning * into ev;
 else
  insert into public.player_random_events(user_id,event_key) values(u,floor(random()*6)::smallint) returning * into ev;
 end if;
 update public.player_event_state set active_event_id=ev.id,updated_at=now() where user_id=u;
 return jsonb_build_object('event_id',ev.id,'event_key',ev.event_key,'created_at',ev.created_at,'available',true);
end; $$;


ALTER FUNCTION "public"."get_random_event"("p_weather" "text", "p_winter" boolean) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."mark_notifications_read"() RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'internal'
    AS $$
begin
  update notifications set read_at = now() where user_id = internal.me() and read_at is null;
end $$;


ALTER FUNCTION "public"."mark_notifications_read"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."market_buy_listing"("p_listing_id" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'internal', 'pg_temp'
    AS $$
declare
 u uuid := internal.me(); l public.car_listings; pc public.player_cars;
 g text; cap integer; have integer; commission bigint; seller_profit bigint;
begin
 select * into l from public.car_listings where id=p_listing_id for update;
 if not found or l.status<>'active' then raise exception 'listing_closed'; end if;
 if l.seller_id=u then raise exception 'self_purchase'; end if;
 if u::text<l.seller_id::text then
  perform internal.lock_player(u); perform internal.lock_player(l.seller_id);
 else
  perform internal.lock_player(l.seller_id); perform internal.lock_player(u);
 end if;
 select * into l from public.car_listings where id=p_listing_id for update;
 if l.status<>'active' then raise exception 'listing_closed'; end if;
 select * into pc from public.player_cars where id=l.car_id for update;
 if not found or pc.owner_id<>l.seller_id or pc.status<>'listed' then raise exception 'car_unavailable'; end if;
 select coalesce(sum(cp.slots),0) into cap from public.player_properties pp
 join public.cat_properties cp on cp.id=pp.property_id where pp.user_id=u and cp.kind='garage';
 select count(*) into have from public.player_cars where owner_id=u;
 if have>=cap then raise exception 'no_slots'; end if;
 select cp.id into g from public.player_properties pp join public.cat_properties cp on cp.id=pp.property_id
 where pp.user_id=u and cp.kind='garage'
 and (select count(*) from public.player_cars x where x.owner_id=u and x.garage_id=cp.id)<cp.slots
 order by cp.id limit 1;
 if g is null then raise exception 'no_slots'; end if;
 perform internal.spend(u,l.price,'market_buy',l.id::text,false);
 commission:=floor(l.price*0.05); seller_profit:=l.price-commission;
 perform internal.credit(l.seller_id,seller_profit,'market_sale',l.id::text,false);
 update public.player_cars set owner_id=u,garage_id=g,status='parked' where id=pc.id;
 update public.car_listings set status='sold',closed_at=now() where id=l.id;
 insert into public.car_trades(listing_id,car_id,seller_id,buyer_id,price,commission,seller_profit)
 values(l.id,pc.id,l.seller_id,u,l.price,commission,seller_profit);
 return jsonb_build_object('ok',true,'car_id',pc.id,'garage',g,'price',l.price,'commission',commission);
end $$;


ALTER FUNCTION "public"."market_buy_listing"("p_listing_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."market_cancel_listing"("p_listing_id" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'internal', 'pg_temp'
    AS $$
declare u uuid := internal.me(); l public.car_listings; pc public.player_cars;
begin
 perform internal.lock_player(u);
 select * into l from public.car_listings where id=p_listing_id and seller_id=u for update;
 if not found then raise exception 'listing_not_found'; end if;
 if l.status <> 'active' then raise exception 'listing_closed'; end if;
 select * into pc from public.player_cars where id=l.car_id and owner_id=u for update;
 if not found or pc.status <> 'listed' then raise exception 'car_unavailable'; end if;
 update public.car_listings set status='cancelled',closed_at=now() where id=l.id;
 update public.player_cars set status='parked' where id=pc.id;
 return jsonb_build_object('ok',true);
end $$;


ALTER FUNCTION "public"."market_cancel_listing"("p_listing_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."market_create_listing"("p_car_id" "uuid", "p_price" bigint) RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'internal', 'pg_temp'
    AS $$
declare u uuid := internal.me(); pc public.player_cars;
begin
 if p_price is null or p_price < 1 or p_price > 1000000000 then raise exception 'bad_price'; end if;
 perform internal.lock_player(u);
 select * into pc from public.player_cars where id=p_car_id and owner_id=u for update;
 if not found then raise exception 'not_owner'; end if;
 if pc.status <> 'parked' then raise exception 'car_unavailable'; end if;
 if exists(select 1 from public.car_listings where car_id=p_car_id and status='active') then
   raise exception 'already_listed';
 end if;
 update public.player_cars set status='listed' where id=p_car_id;
 insert into public.car_listings(car_id,seller_id,price,status)
 values(p_car_id,u,p_price,'active');
 return jsonb_build_object('ok',true);
end $$;


ALTER FUNCTION "public"."market_create_listing"("p_car_id" "uuid", "p_price" bigint) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."market_listings"() RETURNS TABLE("listing_id" "uuid", "car_id" "uuid", "model_id" "text", "car_name" "text", "car_class" "text", "hp" integer, "condition" integer, "price" bigint, "seller_id" "uuid", "seller_name" "text", "seller_avatar_kind" "text", "seller_avatar_data" "text", "created_at" timestamp with time zone)
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'internal', 'pg_temp'
    AS $$
declare u uuid := internal.me();
begin
 return query
 select l.id, pc.id, pc.model_id, cc.name, cc.class, cc.hp, pc.condition,
        l.price, l.seller_id,
        coalesce(nullif(p.display_name,''), nullif(p.first_name,''), nullif(p.username,''), 'Игрок'),
        p.avatar_kind, p.avatar_data, l.created_at
 from public.car_listings l
 join public.player_cars pc on pc.id=l.car_id
 join public.cat_cars cc on cc.id=pc.model_id
 join public.profiles p on p.id=l.seller_id
 where l.status='active'
 order by l.created_at desc;
end $$;


ALTER FUNCTION "public"."market_listings"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."market_my_cars"() RETURNS TABLE("car_id" "uuid", "model_id" "text", "car_name" "text", "car_class" "text", "hp" integer, "condition" integer, "garage_id" "text", "status" "text")
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'internal', 'pg_temp'
    AS $$
declare u uuid := internal.me();
begin
 return query
 select pc.id,pc.model_id,cc.name,cc.class,cc.hp,pc.condition,pc.garage_id,pc.status
 from public.player_cars pc join public.cat_cars cc on cc.id=pc.model_id
 where pc.owner_id=u order by pc.created_at desc;
end $$;


ALTER FUNCTION "public"."market_my_cars"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."market_my_listings"() RETURNS TABLE("listing_id" "uuid", "car_id" "uuid", "model_id" "text", "car_name" "text", "car_class" "text", "hp" integer, "condition" integer, "price" bigint, "status" "text", "created_at" timestamp with time zone)
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'internal', 'pg_temp'
    AS $$
declare u uuid := internal.me();
begin
 return query
 select l.id, pc.id, pc.model_id, cc.name, cc.class, cc.hp, pc.condition,
        l.price, l.status, l.created_at
 from public.car_listings l
 join public.player_cars pc on pc.id=l.car_id
 join public.cat_cars cc on cc.id=pc.model_id
 where l.seller_id=u
 order by l.created_at desc;
end $$;


ALTER FUNCTION "public"."market_my_listings"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."market_my_trades"() RETURNS TABLE("trade_id" "uuid", "listing_id" "uuid", "car_id" "uuid", "model_id" "text", "car_name" "text", "seller_id" "uuid", "buyer_id" "uuid", "price" bigint, "commission" bigint, "seller_profit" bigint, "created_at" timestamp with time zone, "role" "text")
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'internal', 'pg_temp'
    AS $$
declare u uuid := internal.me();
begin
 return query
 select t.id,t.listing_id,t.car_id,pc.model_id,cc.name,t.seller_id,t.buyer_id,t.price,t.commission,t.seller_profit,t.created_at,
 case when t.buyer_id=u then 'buy' else 'sell' end
 from public.car_trades t join public.player_cars pc on pc.id=t.car_id
 join public.cat_cars cc on cc.id=pc.model_id
 where t.buyer_id=u or t.seller_id=u
 order by t.created_at desc;
end $$;


ALTER FUNCTION "public"."market_my_trades"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."move_car"("p_car" "uuid", "p_garage" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'internal'
    AS $$
declare u uuid := internal.me(); pc player_cars; cp cat_properties;
begin
  perform internal.lock_player(u);
  select * into pc from player_cars where id = p_car and owner_id = u for update;
  if not found then raise exception 'not_owner'; end if;
  if pc.status <> 'parked' then raise exception 'not_parked'; end if;
  select * into cp from cat_properties where id = p_garage and kind = 'garage';
  if not found then raise exception 'unknown_garage'; end if;
  if not exists (select 1 from player_properties where user_id = u and property_id = p_garage) then raise exception 'not_owner'; end if;
  if (select count(*) from player_cars where owner_id = u and garage_id = p_garage) >= cp.slots then raise exception 'no_slots'; end if;
  update player_cars set garage_id = p_garage where id = p_car;
  return jsonb_build_object('garage', p_garage);
end $$;


ALTER FUNCTION "public"."move_car"("p_car" "uuid", "p_garage" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."open_business"("p_biz" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'internal'
    AS $$
declare u uuid := internal.me(); b cat_business; lv bigint;
begin
  perform internal.lock_player(u);
  select * into b from cat_business where id = p_biz;
  if not found then raise exception 'unknown_business'; end if;
  select xp / 100 + 1 into lv from player_state where user_id = u;
  if lv < b.min_level then raise exception 'level_too_low'; end if;
  insert into player_business(user_id, biz_id, level) values (u, p_biz, 1) on conflict do nothing;
  if not found then raise exception 'already_owned'; end if;
  perform internal.spend(u, b.cost, 'business_open', p_biz, true);
  perform internal.check_rep(u);
  return jsonb_build_object('level', 1);
end $$;


ALTER FUNCTION "public"."open_business"("p_biz" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."pause_race"("p_session_id" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare u uuid:=auth.uid(); s public.player_racing_sessions%rowtype;
begin
  if u is null then raise exception 'not_authenticated'; end if;
  perform internal.lock_player(u);
  select * into s from public.player_racing_sessions where id=p_session_id and user_id=u for update;
  if not found then raise exception 'racing_session_not_found'; end if;
  if s.status='paused' then return jsonb_build_object('paused',true,'paused_at',s.paused_at); end if;
  if s.status<>'active' then raise exception 'racing_session_expired'; end if;
  update public.player_racing_sessions set status='paused',paused_at=now() where id=s.id;
  return jsonb_build_object('paused',true,'paused_at',now(),'paused_total_ms',s.paused_total_ms);
end;
$$;


ALTER FUNCTION "public"."pause_race"("p_session_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."record_profile_visit"("p_profile_id" "uuid") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'pg_temp'
    AS $$
declare
  v_visitor_id uuid := auth.uid();
begin
  if v_visitor_id is null then
    raise exception 'not_authenticated';
  end if;

  if p_profile_id is null then
    raise exception 'invalid_profile';
  end if;

  if p_profile_id = v_visitor_id then
    return;
  end if;

  if not exists (select 1 from public.profiles p where p.id = p_profile_id) then
    raise exception 'profile_not_found';
  end if;

  insert into public.profile_visits (
    visitor_id, profile_id, visit_day, first_seen_at, last_seen_at, visit_count
  )
  values (
    v_visitor_id, p_profile_id, (now() at time zone 'utc')::date, now(), now(), 1
  )
  on conflict (visitor_id, profile_id, visit_day)
  do update set
    last_seen_at = excluded.last_seen_at,
    visit_count = public.profile_visits.visit_count + 1;
end;
$$;


ALTER FUNCTION "public"."record_profile_visit"("p_profile_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."reset_my_game"() RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'internal'
    AS $$
declare u uuid := internal.me();
begin
  if u is null then raise exception 'not_authenticated'; end if;
  delete from car_trades where seller_id=u or buyer_id=u;
  delete from car_listings where seller_id=u;
  delete from player_cars where owner_id=u;
  delete from player_achievements where user_id=u;
  delete from player_unlocks where user_id=u;
  delete from player_reward_history where user_id=u;
  delete from player_rep_claims where user_id=u;
  delete from player_task_claims where user_id=u;
  delete from player_daily where user_id=u;
  delete from player_streak where user_id=u;
  delete from player_works where user_id=u;
  delete from player_district where user_id=u;
  delete from player_business where user_id=u;
  delete from player_tools where user_id=u;
  delete from player_properties where user_id=u;
  delete from player_minigame_runs where user_id=u;
  delete from player_random_events where user_id=u;
  delete from player_event_state where user_id=u;
  delete from rent_payments where user_id=u;
  delete from transactions where user_id=u;
  delete from notifications where user_id=u;
  delete from admin_notifications where target_user_id=u;
  delete from player_state where user_id=u;
  delete from profile_visits where visitor_id=u or profile_id=u;
  delete from profile_ratings where voter_id=u or profile_id=u;
  update profiles set display_name=null,bio='',avatar_kind='tg',avatar_data=null,avatar_frame=null,updated_at=now() where id=u;
  return jsonb_build_object('ok',true,'reset_at',now());
end;
$$;


ALTER FUNCTION "public"."reset_my_game"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."resolve_random_event"("p_event_id" "uuid", "p_choice" integer) RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'internal', 'pg_temp'
    AS $$
declare
  u uuid := internal.me();
  ev public.player_random_events;
  opts jsonb;
  opt jsonb;
  c bigint;
  r bigint;
  x integer;
  msg text;
  repairs integer;
begin
  if p_choice not between 0 and 1 then raise exception 'bad_event_choice'; end if;
  perform internal.lock_player(u);
  select * into ev from public.player_random_events
   where id=p_event_id and user_id=u and resolved_at is null for update;
  if not found then raise exception 'event_not_active'; end if;
  opts := case ev.event_key
    when 0 then '[["Вызвать аварийку",8000,0,15,"Аварийка всё починила."],["Перекрыть вентиль самому",1000,0,8,"Кое-как справился, течь остановилась."]]'::jsonb
    when 1 then '[["Взять генератор напрокат",5000,0,10,"Свет вернулся."],["Подождать до утра",0,0,0,"Посидели при свечах."]]'::jsonb
    when 2 then '[["Заменить лампу",3000,0,8,"Во дворе снова светло."],["Не обращать внимания",0,0,0,"Пока обойдётся."]]'::jsonb
    when 3 then '[["Показать отчёт о работах",0,0,0,""],["Сослаться на занятость",2000,0,0,"Пришлось заплатить штраф."]]'::jsonb
    when 4 then '[["Помочь",0,2000,15,"Спасибо, сосед! Держи на чай."],["Отказать",0,0,0,"Ну ладно, сам как-нибудь."]]'::jsonb
    when 5 then '[["Взять заказ",0,12000,20,"Заказ выполнен, деньги получены."],["Отказаться",0,0,0,"Может, в другой раз."]]'::jsonb
    when 6 then '[["Заменить фонарь",4000,0,12,"Фонарь снова горит."],["Оставить до утра",0,0,0,"Во дворе тёмно, зато спокойно."]]'::jsonb
    when 7 then '[["Вызвать кровельщиков",7000,0,15,"Крышу залатали."],["Подставить вёдра",500,0,5,"Пока капает в вёдра…"]]'::jsonb
    when 8 then '[["Нанять уборщиков",3000,5000,20,"Двор расчистили, жильцы скинулись на чай."],["Расчистить самому",0,1500,10,"Размялся! Жильцы поблагодарили."]]'::jsonb
    when 9 then '[["Починить забор",4000,0,10,"Забор как новый."],["Подпереть доской",300,0,3,"Постоит ещё."]]'::jsonb
    when 10 then '[["Устроить двор-праздник",2000,7000,20,"Праздник удался! Жильцы скинулись на благоустройство."],["Просто погулять",0,0,5,"Хорошо живётся в хорошем районе."]]'::jsonb
    else '[["Вызвать мастера",6000,0,15,"Отопление налажено."],["Греть чайником",0,0,0,"Баба Зина ворчит, но терпит."]]'::jsonb
  end;
  opt := opts -> p_choice;
  c := (opt->>1)::bigint; r := (opt->>2)::bigint;
  x := (opt->>3)::integer; msg := opt->>4;
  if ev.event_key=3 and p_choice=0 then
    select count(*) into repairs from public.player_works where user_id=u and status='done';
    if repairs >= 3 then r:=10000; x:=20; msg:='Инспекция довольна: премия за порядок!';
    else r:=0; x:=0; msg:='Пока работ мало, инспектор пожал плечами.'; end if;
  end if;
  if c > 0 then perform internal.spend(u,c,'random_event',ev.id::text,false); end if;
  if r > 0 then perform internal.credit(u,r,'random_event',ev.id::text,true); end if;
  update public.player_state set xp=xp+x,events_solved=events_solved+1,updated_at=now() where user_id=u;
  update public.player_random_events set resolved_at=now(),choice_index=p_choice,cost=c,reward=r,xp=x,rep=0 where id=ev.id;
  update public.player_event_state set active_event_id=null,next_event_at=now()+interval '10 minutes',updated_at=now() where user_id=u;
  perform internal.check_rep(u);
  perform internal.notify(u,'event','Служба района',coalesce(msg,'Событие решено.'));
  return jsonb_build_object('ok',true,'cost',c,'reward',r,'xp',x,'message',msg,'events_solved',(select events_solved from public.player_state where user_id=u));
end;
$$;


ALTER FUNCTION "public"."resolve_random_event"("p_event_id" "uuid", "p_choice" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."resume_race"("p_session_id" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare u uuid:=auth.uid(); s public.player_racing_sessions%rowtype; delta_ms integer;
begin
  if u is null then raise exception 'not_authenticated'; end if;
  perform internal.lock_player(u);
  select * into s from public.player_racing_sessions where id=p_session_id and user_id=u for update;
  if not found then raise exception 'racing_session_not_found'; end if;
  if s.status='active' then return jsonb_build_object('resumed',true,'paused_ms',0); end if;
  if s.status<>'paused' or s.paused_at is null then raise exception 'racing_session_expired'; end if;
  delta_ms:=greatest(0,floor(extract(epoch from (now()-s.paused_at))*1000)::integer);
  if s.paused_total_ms+delta_ms>120000 then
    update public.player_racing_sessions set status='expired',finished_at=now(),paused_at=null,
      result=jsonb_build_object('status','expired','reward',0) where id=s.id;
    return jsonb_build_object('resumed',false,'expired',true);
  end if;
  update public.player_racing_sessions set
    started_at=started_at+make_interval(secs=>delta_ms::numeric/1000.0),
    expires_at=expires_at+make_interval(secs=>delta_ms::numeric/1000.0),
    paused_total_ms=paused_total_ms+delta_ms,paused_at=null,status='active'
    where id=s.id;
  return jsonb_build_object('resumed',true,'paused_ms',delta_ms);
end;
$$;


ALTER FUNCTION "public"."resume_race"("p_session_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."set_my_achievement_shelf"("p_ids" "text"[]) RETURNS "text"[]
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'internal'
    AS $$
declare
  u uuid := internal.me();
  ids text[] := coalesce(p_ids, array[]::text[]);
  n integer;
begin
  if u is null then raise exception 'not_authenticated'; end if;
  if cardinality(ids) > 6 then raise exception 'shelf_limit'; end if;
  if exists (select 1 from unnest(ids) x where x is null or btrim(x) = '') then
    raise exception 'invalid_achievement';
  end if;
  if (select count(distinct x) from unnest(ids) x) <> cardinality(ids) then
    raise exception 'duplicate_achievement';
  end if;
  if exists (
    select 1
      from unnest(ids) x
      left join public.player_achievements a
        on a.user_id = u and a.achievement_id = x
     where a.achievement_id is null
  ) then
    raise exception 'achievement_not_earned';
  end if;

  perform internal.lock_player(u);
  delete from public.player_achievement_shelf where user_id = u;
  insert into public.player_achievement_shelf(user_id, slot, achievement_id)
  select u, ordinality::smallint, value
    from unnest(ids) with ordinality as x(value, ordinality);
  return ids;
end;
$$;


ALTER FUNCTION "public"."set_my_achievement_shelf"("p_ids" "text"[]) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."set_my_title"("p_title" "text") RETURNS "text"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'internal', 'pg_temp'
    AS $$
declare u uuid := internal.me();
begin
  perform internal.lock_player(u);
  if p_title is null or btrim(p_title) = '' then
    update public.profiles set equipped_title = null, updated_at = now() where id = u;
    return null;
  end if;
  if p_title not in ('regular','veteran','head') then
    raise exception 'invalid_title';
  end if;
  if not exists (
    select 1 from public.player_unlocks
    where user_id = u and kind = 'title' and ref = p_title and consumed_at is null
  ) then
    raise exception 'title_not_owned';
  end if;
  update public.profiles set equipped_title = p_title, updated_at = now() where id = u;
  return p_title;
end;
$$;


ALTER FUNCTION "public"."set_my_title"("p_title" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."set_profile_rating"("p_profile_id" "uuid", "p_value" smallint) RETURNS TABLE("likes" bigint, "dislikes" bigint, "my_vote" smallint)
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'pg_temp'
    AS $$
declare v_id uuid:=auth.uid();
begin
 if v_id is null then raise exception 'not_authenticated'; end if;
 if p_value not in (-1,1) then raise exception 'invalid_rating'; end if;
 if p_profile_id=v_id then raise exception 'cannot_rate_self'; end if;
 if not exists(select 1 from public.profiles where id=p_profile_id) then raise exception 'profile_not_found'; end if;
 insert into public.profile_ratings(profile_id,voter_id,value)
 values(p_profile_id,v_id,p_value)
 on conflict(profile_id,voter_id) do update set value=excluded.value,updated_at=now();
 return query select
  count(*) filter(where value=1)::bigint,
  count(*) filter(where value=-1)::bigint,
  (select pr.value from public.profile_ratings pr where pr.profile_id=p_profile_id and pr.voter_id=v_id)
 from public.profile_ratings where profile_id=p_profile_id;
end $$;


ALTER FUNCTION "public"."set_profile_rating"("p_profile_id" "uuid", "p_value" smallint) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."start_district"("p_obj" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'internal'
    AS $$
declare u uuid:=internal.me(); d cat_district; ends timestamptz;
begin
 perform internal.lock_player(u);
 perform internal.finish_due(u);
 select * into d from cat_district where id=p_obj;
 if not found then raise exception 'unknown_object'; end if;
 if exists(select 1 from player_district where user_id=u and obj_id=p_obj) then raise exception 'already_started'; end if;
 if internal.rep_level(u)<d.min_level then raise exception 'level_too_low'; end if;
 perform internal.spend(u,d.cost,'district',p_obj,true);
 ends:=now()+make_interval(mins=>d.minutes);
 insert into player_district(user_id,obj_id,status,started_at,ends_at) values(u,p_obj,'running',now(),ends);
 return jsonb_build_object('ends_at',ends);
end $$;


ALTER FUNCTION "public"."start_district"("p_obj" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."start_minigame"("p_game_id" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'internal', 'pg_temp'
    AS $$
declare
  u uuid := internal.me();
  v_last timestamptz;
  v_id uuid;
  v_started timestamptz;
begin
  if p_game_id not in ('wire','leak','trash','del') then
    raise exception 'bad_minigame';
  end if;
  perform internal.lock_player(u);

  -- Any unfinished run is abandoned when the player starts another game.
  -- It is deleted (not completed), so it cannot grant a reward or count as played.
  delete from public.player_minigame_runs
   where user_id = u and completed_at is null;

  select max(completed_at) into v_last
    from public.player_minigame_runs
   where user_id = u and game_id = p_game_id and completed_at is not null;
  if v_last is not null and v_last > now() - interval '3 minutes' then
    raise exception 'minigame_cooldown';
  end if;

  insert into public.player_minigame_runs(user_id,game_id)
  values(u,p_game_id) returning id,started_at into v_id,v_started;

  return jsonb_build_object('session_id',v_id,'game_id',p_game_id,'started_at',v_started);
end;
$$;


ALTER FUNCTION "public"."start_minigame"("p_game_id" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."start_race"("p_mode" "text", "p_difficulty" "text", "p_car_id" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare
  v_user uuid:=auth.uid();
  v_difficulty text:=coalesce(nullif(p_difficulty,''),'normal');
  v_track public.racing_tracks%rowtype;
  v_car record;
  v_active uuid;
  v_last timestamptz;
  v_id uuid;
  v_world jsonb;
  v_max_distance integer;
  v_expiry timestamptz;
begin
  if v_user is null then raise exception 'not_authenticated'; end if;
  if p_mode not in ('endless','time','coins') then raise exception 'bad_racing_mode'; end if;
  if p_mode<>'time' then v_difficulty:='normal';
  elsif v_difficulty not in ('easy','medium','hard','expert') then raise exception 'bad_racing_difficulty'; end if;
  perform internal.lock_player(v_user);
  update public.player_racing_sessions
    set status='expired',finished_at=now(),paused_at=null,result=jsonb_build_object('status','expired','reward',0)
    where user_id=v_user and status in ('active','paused') and expires_at<=now();
  select id into v_active from public.player_racing_sessions
    where user_id=v_user and status in ('active','paused') limit 1 for update;
  if v_active is not null then raise exception 'racing_in_progress'; end if;
  select max(finished_at) into v_last from public.player_racing_sessions
    where user_id=v_user and mode=p_mode and status='finished';
  if v_last is not null and v_last>now()-interval '120 seconds' then raise exception 'racing_cooldown'; end if;
  select * into v_track from public.racing_tracks where mode=p_mode and difficulty=v_difficulty and is_active;
  if not found then raise exception 'racing_track_unavailable'; end if;
  select pc.id,pc.model_id,pc.condition,pc.status,cc.class,cc.hp,cc.name
    into v_car from public.player_cars pc join public.cat_cars cc on cc.id=pc.model_id
    where pc.id=p_car_id and pc.owner_id=v_user and pc.status='parked';
  if not found then raise exception 'racing_car_not_owned'; end if;
  if v_car.condition<=0 then raise exception 'racing_car_broken'; end if;
  v_max_distance:=case when p_mode='endless' then 8000 when p_mode='coins' then 5000 else v_track.distance_m+400 end;
  v_world:=internal.race_build_world(floor(random()*2147483646)::integer+1,v_max_distance);
  v_expiry:=now()+make_interval(secs=>ceil(v_track.duration_ms::numeric/1000)::integer+30);
  insert into public.player_racing_sessions(
    user_id,mode,difficulty,track_id,car_id,car_model_id,car_class,car_hp,car_condition,world,expires_at
  ) values (v_user,p_mode,v_difficulty,v_track.id,v_car.id,v_car.model_id,v_car.class,v_car.hp,v_car.condition,v_world,v_expiry)
  returning id into v_id;
  return jsonb_build_object(
    'session_id',v_id,'mode',p_mode,'difficulty',v_difficulty,'started_at',now(),'server_time',now(),
    'duration_ms',v_track.duration_ms,'time_limit_ms',v_track.time_limit_ms,'distance_m',v_track.distance_m,
    'base_reward',v_track.base_reward,'initial_lane',1,
    'car',jsonb_build_object('id',v_car.id,'model_id',v_car.model_id,'name',v_car.name,
      'class',v_car.class,'hp',v_car.hp,'condition',v_car.condition),'objects',v_world
  );
end;
$$;


ALTER FUNCTION "public"."start_race"("p_mode" "text", "p_difficulty" "text", "p_car_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."start_work"("p_work" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'internal'
    AS $$
declare u uuid := internal.me(); w cat_works; lvl int; secs int; ends timestamptz;
begin
  perform internal.lock_player(u);
  perform internal.finish_due(u);
  select * into w from cat_works where id = p_work;
  if not found then raise exception 'unknown_work'; end if;
  if not exists (select 1 from player_properties where user_id = u and property_id = w.property_id) then
    raise exception 'not_owner';
  end if;
  if exists (select 1 from player_works where user_id = u and work_id = p_work) then
    raise exception 'already_started';
  end if;
  if w.requires is not null and not exists
     (select 1 from player_works where user_id = u and work_id = w.requires and status = 'done') then
    raise exception 'locked';
  end if;
  select level into lvl from player_tools where user_id = u and tool_id = w.tool;
  if lvl is null then raise exception 'no_tool'; end if;
  perform internal.spend(u, w.cost, 'repair', p_work, true);
  secs := round(w.minutes * 60 * (1 - (array[0, 0.15, 0.30, 0.45, 0.60])[lvl]));
  ends := now() + make_interval(secs => secs);
  insert into player_works(user_id, work_id, status, started_at, ends_at, cost_paid)
  values (u, p_work, 'running', now(), ends, w.cost);
  return jsonb_build_object('ends_at', ends);
end $$;


ALTER FUNCTION "public"."start_work"("p_work" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."sync_my_game_stats"("p_balance" bigint, "p_lifetime_earned" bigint, "p_xp" bigint) RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'pg_temp'
    AS $$
declare v_id uuid := auth.uid();
begin
 if v_id is null then raise exception 'not_authenticated'; end if;
 -- Client snapshots must never overwrite the authoritative wallet.
 update public.player_state
 set lifetime_earned=greatest(lifetime_earned,greatest(0,coalesce(p_lifetime_earned,0))),
     xp=greatest(xp,greatest(0,coalesce(p_xp,0))),
     updated_at=now()
 where user_id=v_id;
end $$;


ALTER FUNCTION "public"."sync_my_game_stats"("p_balance" bigint, "p_lifetime_earned" bigint, "p_xp" bigint) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."trade_in"("p_car" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'internal'
    AS $$
declare u uuid := internal.me(); pc player_cars; c cat_cars; v bigint;
begin
  perform internal.lock_player(u);
  select * into pc from player_cars where id = p_car and owner_id = u for update;
  if not found then raise exception 'not_owner'; end if;
  if pc.status <> 'parked' then raise exception 'not_parked'; end if;
  select * into c from cat_cars where id = pc.model_id;
  v := floor(c.price * (0.4 + 0.6 * pc.condition / 100.0) * 0.7);
  delete from player_cars where id = p_car;
  if v > 0 then perform internal.credit(u, v, 'trade_in', p_car::text, false); end if;
  return jsonb_build_object('value', v);
end $$;


ALTER FUNCTION "public"."trade_in"("p_car" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."update_my_profile"("p_display_name" "text" DEFAULT NULL::"text", "p_bio" "text" DEFAULT NULL::"text", "p_avatar_kind" "text" DEFAULT NULL::"text", "p_avatar_data" "text" DEFAULT NULL::"text", "p_avatar_frame" "text" DEFAULT NULL::"text") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'internal'
    AS $$
declare
  v_id uuid := internal.me();
  v_kind text;
  v_data text;
  v_done bigint := 0;
  v_talks bigint := 0;
  v_cars bigint := 0;
  v_business bigint := 0;
  v_achievements bigint := 0;
  v_rep integer := 1;
  v_secret boolean := false;
  v_winter boolean := false;
begin
  if v_id is null then raise exception 'not_authenticated'; end if;
  perform internal.lock_player(v_id);

  select coalesce(p_avatar_kind, avatar_kind, 'tg'),
         case when p_avatar_kind is null then avatar_data else p_avatar_data end
    into v_kind, v_data
    from public.profiles where id = v_id;
  if not found then raise exception 'profile_not_found'; end if;
  if v_kind not in ('tg', 'sys', 'img') then raise exception 'invalid_avatar_kind'; end if;

  select count(*) into v_done from public.player_works where user_id = v_id and status = 'done';
  select coalesce((select talks from public.player_state where user_id = v_id), 0) into v_talks;
  select count(*) into v_cars from public.player_cars where owner_id = v_id;
  select count(*) into v_business from public.player_business where user_id = v_id;
  select count(*) into v_achievements from public.player_achievements where user_id = v_id;
  v_rep := internal.rep_level(v_id);
  select exists (select 1 from public.player_achievements where user_id = v_id and achievement_id in ('sec1','sec2','sec3')) into v_secret;
  v_winter := extract(month from now()) in (12, 1, 2);

  -- Store each earned cosmetic once. These records remain valid even if a requirement later changes.
  insert into public.player_unlocks(user_id,kind,ref,source)
  select v_id, x.kind, x.ref, 'profile_progress'
    from (values
      ('avatar','a4',v_done>=10),
      ('avatar','a7',v_talks>=10),
      ('avatar','a9',v_business>=1),
      ('avatar','a10',v_cars>=1),
      ('avatar','a11',v_cars>=3),
      ('avatar','a12',v_cars>=5),
      ('avatar','a13',v_achievements>=12),
      ('avatar','a14',v_rep>=10),
      ('avatar','a15',v_secret),
      ('avatar','a16',v_winter),
      ('frame','f3',v_done>=10),
      ('frame','f6',v_cars>=1),
      ('frame','f4',v_rep>=5),
      ('frame','f5',v_secret),
      ('frame','f7',v_winter)
    ) as x(kind,ref,eligible)
   where x.eligible
     and not exists (
       select 1 from public.player_unlocks pu
        where pu.user_id=v_id and pu.kind=x.kind and pu.ref=x.ref and pu.consumed_at is null
     );

  if v_kind = 'tg' then
    v_data := null;
  elsif v_kind = 'sys' then
    if v_data is null or v_data not in ('a1','a2','a3','a4','a5','a6','a7','a8','a9','a10','a11','a12','a13','a14','a15','a16') then raise exception 'invalid_avatar'; end if;
    if v_data in ('a4','a7','a9','a10','a11','a12','a13','a14','a15','a16')
      and not exists (select 1 from public.player_unlocks where user_id=v_id and kind='avatar' and ref=v_data and consumed_at is null) then
      raise exception 'locked_avatar';
    end if;
  elsif v_kind = 'img' then
    if v_data is null or length(v_data) > 900000
      or not (left(v_data,23) = 'data:image/jpeg;base64,'
        or left(v_data,22) = 'data:image/png;base64,'
        or left(v_data,23) = 'data:image/webp;base64,') then
      raise exception 'invalid_avatar_data';
    end if;
  end if;

  if p_avatar_frame is not null then
    if p_avatar_frame not in ('f0','f1','f2','f3','f4','f5','f6','f7') then raise exception 'invalid_avatar_frame'; end if;
    if p_avatar_frame in ('f3','f4','f5','f6','f7')
      and not exists (select 1 from public.player_unlocks where user_id=v_id and kind='frame' and ref=p_avatar_frame and consumed_at is null) then
      raise exception 'locked_frame';
    end if;
  end if;

  update public.profiles
     set display_name = case when p_display_name is null then display_name else left(p_display_name,16) end,
         bio = case when p_bio is null then bio else left(p_bio,100) end,
         avatar_kind = v_kind, avatar_data = v_data, avatar_frame = p_avatar_frame, updated_at = now()
   where id = v_id;
end
$$;


ALTER FUNCTION "public"."update_my_profile"("p_display_name" "text", "p_bio" "text", "p_avatar_kind" "text", "p_avatar_data" "text", "p_avatar_frame" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."upgrade_business"("p_biz" "text", "p_to" integer) RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'internal'
    AS $$
declare u uuid := internal.me(); b cat_business; cur int; cost bigint;
begin
  perform internal.lock_player(u);
  select * into b from cat_business where id = p_biz;
  if not found then raise exception 'unknown_business'; end if;
  select level into cur from player_business where user_id = u and biz_id = p_biz;
  if cur is null then raise exception 'not_owner'; end if;
  if p_to <> cur + 1 or p_to > 3 then raise exception 'bad_level'; end if;
  cost := round(b.cost * 0.8 * cur);
  perform internal.spend(u, cost, 'business_upgrade', p_biz || ':' || p_to, true);
  update player_business set level = p_to where user_id = u and biz_id = p_biz;
  return jsonb_build_object('level', p_to, 'price', cost);
end $$;


ALTER FUNCTION "public"."upgrade_business"("p_biz" "text", "p_to" integer) OWNER TO "postgres";

SET default_tablespace = '';

SET default_table_access_method = "heap";


CREATE TABLE IF NOT EXISTS "public"."admin_audit_log" (
    "id" bigint NOT NULL,
    "admin_user_id" "uuid" NOT NULL,
    "action" "text" NOT NULL,
    "target_user_id" "uuid",
    "reason" "text",
    "result" "text" DEFAULT 'success'::"text" NOT NULL,
    "metadata" "jsonb" DEFAULT '{}'::"jsonb" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."admin_audit_log" OWNER TO "postgres";


ALTER TABLE "public"."admin_audit_log" ALTER COLUMN "id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."admin_audit_log_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."admin_notifications" (
    "id" bigint NOT NULL,
    "kind" "text" NOT NULL,
    "title" "text" NOT NULL,
    "body" "text" NOT NULL,
    "target_user_id" "uuid",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "read_at" timestamp with time zone
);


ALTER TABLE "public"."admin_notifications" OWNER TO "postgres";


ALTER TABLE "public"."admin_notifications" ALTER COLUMN "id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."admin_notifications_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."admin_object_drafts" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "object_type" "text" NOT NULL,
    "object_id" "text" NOT NULL,
    "payload" "jsonb" NOT NULL,
    "status" "text" DEFAULT 'draft'::"text" NOT NULL,
    "created_by" "uuid" NOT NULL,
    "updated_by" "uuid" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "published_at" timestamp with time zone,
    CONSTRAINT "admin_object_drafts_object_type_check" CHECK (("object_type" = ANY (ARRAY['house'::"text", 'garage'::"text", 'business'::"text", 'car'::"text"]))),
    CONSTRAINT "admin_object_drafts_payload_check" CHECK (("jsonb_typeof"("payload") = 'object'::"text")),
    CONSTRAINT "admin_object_drafts_status_check" CHECK (("status" = ANY (ARRAY['draft'::"text", 'published'::"text"])))
);


ALTER TABLE "public"."admin_object_drafts" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."admin_users" (
    "user_id" "uuid" NOT NULL,
    "role" "text" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "created_by" "uuid",
    CONSTRAINT "admin_users_role_check" CHECK (("role" = ANY (ARRAY['owner'::"text", 'admin'::"text", 'moderator'::"text"])))
);


ALTER TABLE "public"."admin_users" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."car_listings" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "car_id" "uuid" NOT NULL,
    "seller_id" "uuid" NOT NULL,
    "price" bigint NOT NULL,
    "status" "text" DEFAULT 'active'::"text" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "closed_at" timestamp with time zone,
    CONSTRAINT "car_listings_price_check" CHECK (("price" > 0)),
    CONSTRAINT "car_listings_status_check" CHECK (("status" = ANY (ARRAY['active'::"text", 'sold'::"text", 'cancelled'::"text"])))
);

ALTER TABLE ONLY "public"."car_listings" FORCE ROW LEVEL SECURITY;


ALTER TABLE "public"."car_listings" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."car_trades" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "listing_id" "uuid" NOT NULL,
    "car_id" "uuid" NOT NULL,
    "seller_id" "uuid" NOT NULL,
    "buyer_id" "uuid" NOT NULL,
    "price" bigint NOT NULL,
    "commission" bigint NOT NULL,
    "seller_profit" bigint NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "car_trades_check" CHECK (("seller_id" <> "buyer_id")),
    CONSTRAINT "car_trades_commission_check" CHECK (("commission" >= 0)),
    CONSTRAINT "car_trades_price_check" CHECK (("price" > 0))
);

ALTER TABLE ONLY "public"."car_trades" FORCE ROW LEVEL SECURITY;


ALTER TABLE "public"."car_trades" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."cat_business" (
    "id" "text" NOT NULL,
    "name" "text" NOT NULL,
    "cost" bigint NOT NULL,
    "income_per_hour" bigint NOT NULL,
    "min_level" integer DEFAULT 1 NOT NULL,
    "is_active" boolean DEFAULT true NOT NULL,
    "icon" "text" DEFAULT '🏬'::"text" NOT NULL,
    "description" "text" DEFAULT ''::"text" NOT NULL,
    CONSTRAINT "cat_business_cost_check" CHECK (("cost" > 0)),
    CONSTRAINT "cat_business_income_per_hour_check" CHECK (("income_per_hour" > 0))
);


ALTER TABLE "public"."cat_business" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."cat_cars" (
    "id" "text" NOT NULL,
    "name" "text" NOT NULL,
    "class" "text" NOT NULL,
    "price" bigint NOT NULL,
    "hp" integer NOT NULL,
    "is_active" boolean DEFAULT true NOT NULL,
    "color" "text" DEFAULT '#4b83ff'::"text" NOT NULL,
    "body_style" "text" DEFAULT 's'::"text" NOT NULL,
    CONSTRAINT "cat_cars_price_check" CHECK (("price" > 0))
);


ALTER TABLE "public"."cat_cars" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."cat_daily" (
    "day" integer NOT NULL,
    "label" "text" NOT NULL,
    "money" bigint DEFAULT 0 NOT NULL,
    "xp" integer DEFAULT 0 NOT NULL,
    "tool_up" boolean DEFAULT false NOT NULL,
    "unlock" "jsonb",
    CONSTRAINT "cat_daily_day_check" CHECK ((("day" >= 1) AND ("day" <= 10)))
);


ALTER TABLE "public"."cat_daily" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."cat_district" (
    "id" "text" NOT NULL,
    "name" "text" NOT NULL,
    "cost" bigint NOT NULL,
    "minutes" integer NOT NULL,
    "rep" integer DEFAULT 0 NOT NULL,
    "xp" integer DEFAULT 0 NOT NULL,
    "min_level" integer DEFAULT 1 NOT NULL,
    CONSTRAINT "cat_district_cost_check" CHECK (("cost" > 0)),
    CONSTRAINT "cat_district_minutes_check" CHECK (("minutes" > 0))
);


ALTER TABLE "public"."cat_district" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."cat_properties" (
    "id" "text" NOT NULL,
    "kind" "text" NOT NULL,
    "tier" "text" NOT NULL,
    "name" "text" NOT NULL,
    "price" bigint NOT NULL,
    "is_story" boolean DEFAULT false NOT NULL,
    "flats" integer DEFAULT 0 NOT NULL,
    "rent_per_hour" integer DEFAULT 0 NOT NULL,
    "slots" integer DEFAULT 0 NOT NULL,
    "is_active" boolean DEFAULT true NOT NULL,
    CONSTRAINT "cat_properties_flats_check" CHECK (("flats" >= 0)),
    CONSTRAINT "cat_properties_kind_check" CHECK (("kind" = ANY (ARRAY['house'::"text", 'garage'::"text"]))),
    CONSTRAINT "cat_properties_price_check" CHECK (("price" >= 0)),
    CONSTRAINT "cat_properties_rent_per_hour_check" CHECK (("rent_per_hour" >= 0)),
    CONSTRAINT "cat_properties_slots_check" CHECK (("slots" >= 0)),
    CONSTRAINT "garage_slots_by_tier" CHECK ((("kind" <> 'garage'::"text") OR (("tier" = 'n'::"text") AND ("slots" = 1)) OR (("tier" = 'u'::"text") AND ("slots" = 2)) OR (("tier" = 'a'::"text") AND ("slots" = 3))))
);


ALTER TABLE "public"."cat_properties" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."cat_rep_levels" (
    "level" integer NOT NULL,
    "name" "text" NOT NULL,
    "need" bigint NOT NULL,
    "money" bigint DEFAULT 0 NOT NULL,
    "unlock" "jsonb",
    CONSTRAINT "cat_rep_levels_level_check" CHECK (("level" >= 1)),
    CONSTRAINT "cat_rep_levels_need_check" CHECK (("need" >= 0))
);


ALTER TABLE "public"."cat_rep_levels" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."cat_streak_bonus" (
    "streak" integer NOT NULL,
    "money" bigint DEFAULT 0 NOT NULL,
    "unlock" "jsonb"
);


ALTER TABLE "public"."cat_streak_bonus" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."cat_tasks" (
    "id" "text" NOT NULL,
    "category" "text" NOT NULL,
    "name" "text" NOT NULL,
    "description" "text" DEFAULT ''::"text" NOT NULL,
    "metric" "text" NOT NULL,
    "target" bigint NOT NULL,
    "reward" bigint NOT NULL,
    "xp" integer DEFAULT 0 NOT NULL,
    "enabled" boolean DEFAULT true NOT NULL,
    CONSTRAINT "cat_tasks_category_check" CHECK (("category" = ANY (ARRAY['story'::"text", 'normal'::"text", 'daily'::"text", 'long'::"text"]))),
    CONSTRAINT "cat_tasks_reward_check" CHECK (("reward" >= 0)),
    CONSTRAINT "cat_tasks_target_check" CHECK (("target" > 0))
);


ALTER TABLE "public"."cat_tasks" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."cat_tools" (
    "id" "text" NOT NULL,
    "name" "text" NOT NULL,
    "category" "text" NOT NULL,
    "base_price" bigint NOT NULL,
    CONSTRAINT "cat_tools_base_price_check" CHECK (("base_price" > 0))
);


ALTER TABLE "public"."cat_tools" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."cat_works" (
    "id" "text" NOT NULL,
    "property_id" "text" NOT NULL,
    "name" "text" NOT NULL,
    "description" "text" DEFAULT ''::"text" NOT NULL,
    "cost" bigint NOT NULL,
    "minutes" integer NOT NULL,
    "tool" "text" NOT NULL,
    "xp" integer DEFAULT 0 NOT NULL,
    "requires" "text",
    "sort" integer DEFAULT 0 NOT NULL,
    CONSTRAINT "cat_works_cost_check" CHECK (("cost" > 0)),
    CONSTRAINT "cat_works_minutes_check" CHECK (("minutes" > 0)),
    CONSTRAINT "cat_works_xp_check" CHECK (("xp" >= 0))
);


ALTER TABLE "public"."cat_works" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."game_config" (
    "key" "text" NOT NULL,
    "value" "jsonb" NOT NULL
);


ALTER TABLE "public"."game_config" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."notifications" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "user_id" "uuid" NOT NULL,
    "kind" "text" NOT NULL,
    "from_name" "text" NOT NULL,
    "body" "text" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "read_at" timestamp with time zone
);

ALTER TABLE ONLY "public"."notifications" FORCE ROW LEVEL SECURITY;


ALTER TABLE "public"."notifications" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."player_achievement_shelf" (
    "user_id" "uuid" NOT NULL,
    "slot" smallint NOT NULL,
    "achievement_id" "text" NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "player_achievement_shelf_slot_check" CHECK ((("slot" >= 1) AND ("slot" <= 6)))
);


ALTER TABLE "public"."player_achievement_shelf" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."player_achievements" (
    "user_id" "uuid" NOT NULL,
    "achievement_id" "text" NOT NULL,
    "earned_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "player_achievements_id_not_empty" CHECK (("length"("btrim"("achievement_id")) > 0))
);


ALTER TABLE "public"."player_achievements" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."player_bans" (
    "user_id" "uuid" NOT NULL,
    "reason" "text" NOT NULL,
    "banned_until" timestamp with time zone,
    "banned_by" "uuid" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "revoked_at" timestamp with time zone,
    "revoked_by" "uuid",
    "revoke_reason" "text"
);


ALTER TABLE "public"."player_bans" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."player_business" (
    "user_id" "uuid" NOT NULL,
    "biz_id" "text" NOT NULL,
    "level" integer NOT NULL,
    "opened_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "player_business_level_check" CHECK ((("level" >= 1) AND ("level" <= 3)))
);

ALTER TABLE ONLY "public"."player_business" FORCE ROW LEVEL SECURITY;


ALTER TABLE "public"."player_business" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."player_cars" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "owner_id" "uuid" NOT NULL,
    "model_id" "text" NOT NULL,
    "garage_id" "text",
    "condition" integer DEFAULT 100 NOT NULL,
    "invested" bigint DEFAULT 0 NOT NULL,
    "status" "text" DEFAULT 'parked'::"text" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "player_cars_condition_check" CHECK ((("condition" >= 0) AND ("condition" <= 100))),
    CONSTRAINT "player_cars_invested_check" CHECK (("invested" >= 0)),
    CONSTRAINT "player_cars_status_check" CHECK (("status" = ANY (ARRAY['parked'::"text", 'listed'::"text"])))
);

ALTER TABLE ONLY "public"."player_cars" FORCE ROW LEVEL SECURITY;


ALTER TABLE "public"."player_cars" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."player_daily" (
    "user_id" "uuid" NOT NULL,
    "day" "date" NOT NULL,
    "base" "jsonb" NOT NULL
);

ALTER TABLE ONLY "public"."player_daily" FORCE ROW LEVEL SECURITY;


ALTER TABLE "public"."player_daily" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."player_district" (
    "user_id" "uuid" NOT NULL,
    "obj_id" "text" NOT NULL,
    "status" "text" NOT NULL,
    "started_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "ends_at" timestamp with time zone NOT NULL,
    "finished_at" timestamp with time zone,
    CONSTRAINT "player_district_status_check" CHECK (("status" = ANY (ARRAY['running'::"text", 'done'::"text"])))
);

ALTER TABLE ONLY "public"."player_district" FORCE ROW LEVEL SECURITY;


ALTER TABLE "public"."player_district" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."player_event_state" (
    "user_id" "uuid" NOT NULL,
    "next_event_at" timestamp with time zone DEFAULT ("now"() + '00:02:00'::interval) NOT NULL,
    "active_event_id" "uuid",
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."player_event_state" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."player_minigame_runs" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "user_id" "uuid" NOT NULL,
    "game_id" "text" NOT NULL,
    "score" integer,
    "reward" bigint DEFAULT 0 NOT NULL,
    "started_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "completed_at" timestamp with time zone,
    CONSTRAINT "player_minigame_runs_game_id_check" CHECK (("game_id" = ANY (ARRAY['wire'::"text", 'leak'::"text", 'trash'::"text", 'del'::"text"]))),
    CONSTRAINT "player_minigame_runs_reward_check" CHECK (("reward" >= 0)),
    CONSTRAINT "player_minigame_runs_score_check" CHECK ((("score" >= 0) AND ("score" <= 100)))
);


ALTER TABLE "public"."player_minigame_runs" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."player_properties" (
    "user_id" "uuid" NOT NULL,
    "property_id" "text" NOT NULL,
    "acquired_at" timestamp with time zone DEFAULT "now"() NOT NULL
);

ALTER TABLE ONLY "public"."player_properties" FORCE ROW LEVEL SECURITY;


ALTER TABLE "public"."player_properties" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."player_racing_records" (
    "user_id" "uuid" NOT NULL,
    "mode" "text" NOT NULL,
    "difficulty" "text" NOT NULL,
    "best_distance_m" integer DEFAULT 0 NOT NULL,
    "best_elapsed_ms" integer,
    "best_coins_count" integer DEFAULT 0 NOT NULL,
    "best_coins_value" bigint DEFAULT 0 NOT NULL,
    "best_reward" bigint DEFAULT 0 NOT NULL,
    "best_medal" "text",
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "player_racing_records_best_medal_check" CHECK ((("best_medal" = ANY (ARRAY['bronze'::"text", 'silver'::"text", 'gold'::"text"])) OR ("best_medal" IS NULL))),
    CONSTRAINT "player_racing_records_mode_check" CHECK (("mode" = ANY (ARRAY['endless'::"text", 'time'::"text", 'coins'::"text"])))
);


ALTER TABLE "public"."player_racing_records" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."player_racing_results" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "session_id" "uuid" NOT NULL,
    "user_id" "uuid" NOT NULL,
    "mode" "text" NOT NULL,
    "difficulty" "text" NOT NULL,
    "distance_m" integer DEFAULT 0 NOT NULL,
    "elapsed_ms" integer DEFAULT 0 NOT NULL,
    "coins_count" integer DEFAULT 0 NOT NULL,
    "coins_value" bigint DEFAULT 0 NOT NULL,
    "collisions" integer DEFAULT 0 NOT NULL,
    "bonuses_count" integer DEFAULT 0 NOT NULL,
    "successful" boolean DEFAULT false NOT NULL,
    "medal" "text",
    "reward" bigint DEFAULT 0 NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "player_racing_results_bonuses_count_check" CHECK (("bonuses_count" >= 0)),
    CONSTRAINT "player_racing_results_coins_count_check" CHECK (("coins_count" >= 0)),
    CONSTRAINT "player_racing_results_coins_value_check" CHECK (("coins_value" >= 0)),
    CONSTRAINT "player_racing_results_collisions_check" CHECK (("collisions" >= 0)),
    CONSTRAINT "player_racing_results_distance_m_check" CHECK (("distance_m" >= 0)),
    CONSTRAINT "player_racing_results_elapsed_ms_check" CHECK (("elapsed_ms" >= 0)),
    CONSTRAINT "player_racing_results_medal_check" CHECK ((("medal" = ANY (ARRAY['bronze'::"text", 'silver'::"text", 'gold'::"text"])) OR ("medal" IS NULL))),
    CONSTRAINT "player_racing_results_mode_check" CHECK (("mode" = ANY (ARRAY['endless'::"text", 'time'::"text", 'coins'::"text"]))),
    CONSTRAINT "player_racing_results_reward_check" CHECK (("reward" >= 0))
);


ALTER TABLE "public"."player_racing_results" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."player_racing_sessions" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "user_id" "uuid" NOT NULL,
    "mode" "text" NOT NULL,
    "difficulty" "text" NOT NULL,
    "track_id" "text" NOT NULL,
    "car_id" "uuid",
    "car_model_id" "text" NOT NULL,
    "car_class" "text" NOT NULL,
    "car_hp" integer NOT NULL,
    "car_condition" integer NOT NULL,
    "world" "jsonb" DEFAULT '[]'::"jsonb" NOT NULL,
    "started_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "expires_at" timestamp with time zone NOT NULL,
    "status" "text" DEFAULT 'active'::"text" NOT NULL,
    "result" "jsonb" DEFAULT '{}'::"jsonb" NOT NULL,
    "reward" bigint DEFAULT 0 NOT NULL,
    "finished_at" timestamp with time zone,
    "paused_at" timestamp with time zone,
    "paused_total_ms" integer DEFAULT 0 NOT NULL,
    CONSTRAINT "player_racing_sessions_car_condition_check" CHECK ((("car_condition" >= 0) AND ("car_condition" <= 100))),
    CONSTRAINT "player_racing_sessions_car_hp_check" CHECK (("car_hp" > 0)),
    CONSTRAINT "player_racing_sessions_mode_check" CHECK (("mode" = ANY (ARRAY['endless'::"text", 'time'::"text", 'coins'::"text"]))),
    CONSTRAINT "player_racing_sessions_paused_total_ms_check" CHECK (("paused_total_ms" >= 0)),
    CONSTRAINT "player_racing_sessions_reward_check" CHECK (("reward" >= 0)),
    CONSTRAINT "player_racing_sessions_status_check" CHECK (("status" = ANY (ARRAY['active'::"text", 'paused'::"text", 'finished'::"text", 'expired'::"text"]))),
    CONSTRAINT "player_racing_sessions_world_check" CHECK (("jsonb_typeof"("world") = 'array'::"text"))
);


ALTER TABLE "public"."player_racing_sessions" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."player_racing_statistics" (
    "user_id" "uuid" NOT NULL,
    "endless_best_distance" integer DEFAULT 0 NOT NULL,
    "endless_best_coin_value" bigint DEFAULT 0 NOT NULL,
    "coins_best_value" bigint DEFAULT 0 NOT NULL,
    "time_best_ms" integer,
    "time_trials_completed" integer DEFAULT 0 NOT NULL,
    "total_runs" bigint DEFAULT 0 NOT NULL,
    "total_distance_m" bigint DEFAULT 0 NOT NULL,
    "total_collisions" bigint DEFAULT 0 NOT NULL,
    "total_coins" bigint DEFAULT 0 NOT NULL,
    "total_coin_value" bigint DEFAULT 0 NOT NULL,
    "total_rewards" bigint DEFAULT 0 NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."player_racing_statistics" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."player_random_events" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "user_id" "uuid" NOT NULL,
    "event_key" smallint NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "resolved_at" timestamp with time zone,
    "choice_index" smallint,
    "cost" bigint DEFAULT 0 NOT NULL,
    "reward" bigint DEFAULT 0 NOT NULL,
    "xp" integer DEFAULT 0 NOT NULL,
    "rep" integer DEFAULT 0 NOT NULL,
    CONSTRAINT "player_random_events_event_key_check" CHECK ((("event_key" >= 0) AND ("event_key" <= 11)))
);


ALTER TABLE "public"."player_random_events" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."player_rep_claims" (
    "user_id" "uuid" NOT NULL,
    "level" integer NOT NULL,
    "claimed_at" timestamp with time zone DEFAULT "now"() NOT NULL
);

ALTER TABLE ONLY "public"."player_rep_claims" FORCE ROW LEVEL SECURITY;


ALTER TABLE "public"."player_rep_claims" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."player_reward_history" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "user_id" "uuid" NOT NULL,
    "kind" "text" NOT NULL,
    "day" "date" NOT NULL,
    "detail" "jsonb" DEFAULT '{}'::"jsonb" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);

ALTER TABLE ONLY "public"."player_reward_history" FORCE ROW LEVEL SECURITY;


ALTER TABLE "public"."player_reward_history" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."player_state" (
    "user_id" "uuid" NOT NULL,
    "balance" bigint DEFAULT 0 NOT NULL,
    "xp" bigint DEFAULT 0 NOT NULL,
    "lifetime_earned" bigint DEFAULT 0 NOT NULL,
    "materials_spent" bigint DEFAULT 0 NOT NULL,
    "tool_purchases" integer DEFAULT 0 NOT NULL,
    "talks" integer DEFAULT 0 NOT NULL,
    "tutorial" integer DEFAULT 0 NOT NULL,
    "rent_cursor" timestamp with time zone DEFAULT "now"() NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "rep_bonus" bigint DEFAULT 0 NOT NULL,
    "events_solved" integer DEFAULT 0 NOT NULL,
    "night_visit_at" timestamp with time zone,
    CONSTRAINT "player_state_balance_check" CHECK (("balance" >= 0)),
    CONSTRAINT "player_state_lifetime_earned_check" CHECK (("lifetime_earned" >= 0)),
    CONSTRAINT "player_state_materials_spent_check" CHECK (("materials_spent" >= 0)),
    CONSTRAINT "player_state_xp_check" CHECK (("xp" >= 0))
);

ALTER TABLE ONLY "public"."player_state" FORCE ROW LEVEL SECURITY;


ALTER TABLE "public"."player_state" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."player_streak" (
    "user_id" "uuid" NOT NULL,
    "last_day" "date",
    "streak" integer DEFAULT 0 NOT NULL,
    "best" integer DEFAULT 0 NOT NULL
);

ALTER TABLE ONLY "public"."player_streak" FORCE ROW LEVEL SECURITY;


ALTER TABLE "public"."player_streak" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."player_task_claims" (
    "user_id" "uuid" NOT NULL,
    "task_id" "text" NOT NULL,
    "period" "date" DEFAULT '1970-01-01'::"date" NOT NULL,
    "claimed_at" timestamp with time zone DEFAULT "now"() NOT NULL
);

ALTER TABLE ONLY "public"."player_task_claims" FORCE ROW LEVEL SECURITY;


ALTER TABLE "public"."player_task_claims" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."player_tools" (
    "user_id" "uuid" NOT NULL,
    "tool_id" "text" NOT NULL,
    "level" integer NOT NULL,
    CONSTRAINT "player_tools_level_check" CHECK ((("level" >= 1) AND ("level" <= 5)))
);

ALTER TABLE ONLY "public"."player_tools" FORCE ROW LEVEL SECURITY;


ALTER TABLE "public"."player_tools" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."player_unlocks" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "user_id" "uuid" NOT NULL,
    "kind" "text" NOT NULL,
    "ref" "text" NOT NULL,
    "source" "text" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "consumed_at" timestamp with time zone,
    CONSTRAINT "player_unlocks_kind_check" CHECK (("kind" = ANY (ARRAY['item'::"text", 'trophy'::"text", 'title'::"text", 'avatar'::"text", 'frame'::"text"])))
);

ALTER TABLE ONLY "public"."player_unlocks" FORCE ROW LEVEL SECURITY;


ALTER TABLE "public"."player_unlocks" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."player_works" (
    "user_id" "uuid" NOT NULL,
    "work_id" "text" NOT NULL,
    "status" "text" NOT NULL,
    "started_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "ends_at" timestamp with time zone NOT NULL,
    "finished_at" timestamp with time zone,
    "cost_paid" bigint NOT NULL,
    CONSTRAINT "player_works_cost_paid_check" CHECK (("cost_paid" >= 0)),
    CONSTRAINT "player_works_status_check" CHECK (("status" = ANY (ARRAY['running'::"text", 'done'::"text"])))
);

ALTER TABLE ONLY "public"."player_works" FORCE ROW LEVEL SECURITY;


ALTER TABLE "public"."player_works" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."profile_ratings" (
    "profile_id" "uuid" NOT NULL,
    "voter_id" "uuid" NOT NULL,
    "value" smallint NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "profile_ratings_check" CHECK (("profile_id" <> "voter_id")),
    CONSTRAINT "profile_ratings_value_check" CHECK (("value" = ANY (ARRAY['-1'::integer, 1])))
);

ALTER TABLE ONLY "public"."profile_ratings" FORCE ROW LEVEL SECURITY;


ALTER TABLE "public"."profile_ratings" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."profile_visits" (
    "id" bigint NOT NULL,
    "visitor_id" "uuid" NOT NULL,
    "profile_id" "uuid" NOT NULL,
    "visit_day" "date" DEFAULT (("now"() AT TIME ZONE 'utc'::"text"))::"date" NOT NULL,
    "first_seen_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "last_seen_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "visit_count" integer DEFAULT 1 NOT NULL,
    CONSTRAINT "profile_visits_not_self" CHECK (("visitor_id" <> "profile_id")),
    CONSTRAINT "profile_visits_visit_count_check" CHECK (("visit_count" > 0))
);


ALTER TABLE "public"."profile_visits" OWNER TO "postgres";


ALTER TABLE "public"."profile_visits" ALTER COLUMN "id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."profile_visits_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."profiles" (
    "id" "uuid" NOT NULL,
    "tg_id" bigint NOT NULL,
    "username" "text",
    "first_name" "text",
    "photo_url" "text",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "last_seen" timestamp with time zone DEFAULT "now"() NOT NULL,
    "display_name" "text",
    "bio" "text" DEFAULT ''::"text" NOT NULL,
    "avatar_kind" "text" DEFAULT 'tg'::"text" NOT NULL,
    "avatar_data" "text",
    "avatar_frame" "text",
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "equipped_title" "text"
);

ALTER TABLE ONLY "public"."profiles" FORCE ROW LEVEL SECURITY;


ALTER TABLE "public"."profiles" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."racing_tracks" (
    "id" "text" NOT NULL,
    "mode" "text" NOT NULL,
    "difficulty" "text" NOT NULL,
    "distance_m" integer NOT NULL,
    "duration_ms" integer NOT NULL,
    "time_limit_ms" integer,
    "base_reward" bigint DEFAULT 0 NOT NULL,
    "is_active" boolean DEFAULT true NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "racing_tracks_base_reward_check" CHECK (("base_reward" >= 0)),
    CONSTRAINT "racing_tracks_check" CHECK (((("mode" = 'time'::"text") AND ("time_limit_ms" IS NOT NULL) AND ("time_limit_ms" > 0)) OR (("mode" <> 'time'::"text") AND ("time_limit_ms" IS NULL)))),
    CONSTRAINT "racing_tracks_distance_m_check" CHECK (("distance_m" > 0)),
    CONSTRAINT "racing_tracks_duration_ms_check" CHECK (("duration_ms" > 0)),
    CONSTRAINT "racing_tracks_mode_check" CHECK (("mode" = ANY (ARRAY['endless'::"text", 'time'::"text", 'coins'::"text"])))
);


ALTER TABLE "public"."racing_tracks" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."rent_payments" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "user_id" "uuid" NOT NULL,
    "source" "text" NOT NULL,
    "amount" bigint NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "claimed_at" timestamp with time zone,
    CONSTRAINT "rent_payments_amount_check" CHECK (("amount" > 0))
);

ALTER TABLE ONLY "public"."rent_payments" FORCE ROW LEVEL SECURITY;


ALTER TABLE "public"."rent_payments" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."transactions" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "user_id" "uuid" NOT NULL,
    "kind" "text" NOT NULL,
    "amount" bigint NOT NULL,
    "counts_as_earned" boolean DEFAULT false NOT NULL,
    "ref" "text",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);

ALTER TABLE ONLY "public"."transactions" FORCE ROW LEVEL SECURITY;


ALTER TABLE "public"."transactions" OWNER TO "postgres";


ALTER TABLE ONLY "public"."admin_audit_log"
    ADD CONSTRAINT "admin_audit_log_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."admin_notifications"
    ADD CONSTRAINT "admin_notifications_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."admin_object_drafts"
    ADD CONSTRAINT "admin_object_drafts_object_type_object_id_key" UNIQUE ("object_type", "object_id");



ALTER TABLE ONLY "public"."admin_object_drafts"
    ADD CONSTRAINT "admin_object_drafts_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."admin_users"
    ADD CONSTRAINT "admin_users_pkey" PRIMARY KEY ("user_id");



ALTER TABLE ONLY "public"."car_listings"
    ADD CONSTRAINT "car_listings_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."car_trades"
    ADD CONSTRAINT "car_trades_listing_id_key" UNIQUE ("listing_id");



ALTER TABLE ONLY "public"."car_trades"
    ADD CONSTRAINT "car_trades_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."cat_business"
    ADD CONSTRAINT "cat_business_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."cat_cars"
    ADD CONSTRAINT "cat_cars_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."cat_daily"
    ADD CONSTRAINT "cat_daily_pkey" PRIMARY KEY ("day");



ALTER TABLE ONLY "public"."cat_district"
    ADD CONSTRAINT "cat_district_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."cat_properties"
    ADD CONSTRAINT "cat_properties_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."cat_rep_levels"
    ADD CONSTRAINT "cat_rep_levels_pkey" PRIMARY KEY ("level");



ALTER TABLE ONLY "public"."cat_streak_bonus"
    ADD CONSTRAINT "cat_streak_bonus_pkey" PRIMARY KEY ("streak");



ALTER TABLE ONLY "public"."cat_tasks"
    ADD CONSTRAINT "cat_tasks_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."cat_tools"
    ADD CONSTRAINT "cat_tools_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."cat_works"
    ADD CONSTRAINT "cat_works_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."game_config"
    ADD CONSTRAINT "game_config_pkey" PRIMARY KEY ("key");



ALTER TABLE ONLY "public"."notifications"
    ADD CONSTRAINT "notifications_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."player_achievement_shelf"
    ADD CONSTRAINT "player_achievement_shelf_pkey" PRIMARY KEY ("user_id", "slot");



ALTER TABLE ONLY "public"."player_achievement_shelf"
    ADD CONSTRAINT "player_achievement_shelf_user_id_achievement_id_key" UNIQUE ("user_id", "achievement_id");



ALTER TABLE ONLY "public"."player_achievements"
    ADD CONSTRAINT "player_achievements_pkey" PRIMARY KEY ("user_id", "achievement_id");



ALTER TABLE ONLY "public"."player_bans"
    ADD CONSTRAINT "player_bans_pkey" PRIMARY KEY ("user_id");



ALTER TABLE ONLY "public"."player_business"
    ADD CONSTRAINT "player_business_pkey" PRIMARY KEY ("user_id", "biz_id");



ALTER TABLE ONLY "public"."player_cars"
    ADD CONSTRAINT "player_cars_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."player_daily"
    ADD CONSTRAINT "player_daily_pkey" PRIMARY KEY ("user_id", "day");



ALTER TABLE ONLY "public"."player_district"
    ADD CONSTRAINT "player_district_pkey" PRIMARY KEY ("user_id", "obj_id");



ALTER TABLE ONLY "public"."player_event_state"
    ADD CONSTRAINT "player_event_state_pkey" PRIMARY KEY ("user_id");



ALTER TABLE ONLY "public"."player_minigame_runs"
    ADD CONSTRAINT "player_minigame_runs_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."player_properties"
    ADD CONSTRAINT "player_properties_pkey" PRIMARY KEY ("user_id", "property_id");



ALTER TABLE ONLY "public"."player_racing_records"
    ADD CONSTRAINT "player_racing_records_pkey" PRIMARY KEY ("user_id", "mode", "difficulty");



ALTER TABLE ONLY "public"."player_racing_results"
    ADD CONSTRAINT "player_racing_results_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."player_racing_results"
    ADD CONSTRAINT "player_racing_results_session_id_key" UNIQUE ("session_id");



ALTER TABLE ONLY "public"."player_racing_sessions"
    ADD CONSTRAINT "player_racing_sessions_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."player_racing_statistics"
    ADD CONSTRAINT "player_racing_statistics_pkey" PRIMARY KEY ("user_id");



ALTER TABLE ONLY "public"."player_random_events"
    ADD CONSTRAINT "player_random_events_id_user_id_key" UNIQUE ("id", "user_id");



ALTER TABLE ONLY "public"."player_random_events"
    ADD CONSTRAINT "player_random_events_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."player_rep_claims"
    ADD CONSTRAINT "player_rep_claims_pkey" PRIMARY KEY ("user_id", "level");



ALTER TABLE ONLY "public"."player_reward_history"
    ADD CONSTRAINT "player_reward_history_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."player_reward_history"
    ADD CONSTRAINT "player_reward_history_user_id_kind_day_key" UNIQUE ("user_id", "kind", "day");



ALTER TABLE ONLY "public"."player_state"
    ADD CONSTRAINT "player_state_pkey" PRIMARY KEY ("user_id");



ALTER TABLE ONLY "public"."player_streak"
    ADD CONSTRAINT "player_streak_pkey" PRIMARY KEY ("user_id");



ALTER TABLE ONLY "public"."player_task_claims"
    ADD CONSTRAINT "player_task_claims_pkey" PRIMARY KEY ("user_id", "task_id", "period");



ALTER TABLE ONLY "public"."player_tools"
    ADD CONSTRAINT "player_tools_pkey" PRIMARY KEY ("user_id", "tool_id");



ALTER TABLE ONLY "public"."player_unlocks"
    ADD CONSTRAINT "player_unlocks_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."player_works"
    ADD CONSTRAINT "player_works_pkey" PRIMARY KEY ("user_id", "work_id");



ALTER TABLE ONLY "public"."profile_ratings"
    ADD CONSTRAINT "profile_ratings_pkey" PRIMARY KEY ("profile_id", "voter_id");



ALTER TABLE ONLY "public"."profile_visits"
    ADD CONSTRAINT "profile_visits_daily_unique" UNIQUE ("visitor_id", "profile_id", "visit_day");



ALTER TABLE ONLY "public"."profile_visits"
    ADD CONSTRAINT "profile_visits_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."profiles"
    ADD CONSTRAINT "profiles_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."profiles"
    ADD CONSTRAINT "profiles_tg_id_key" UNIQUE ("tg_id");



ALTER TABLE ONLY "public"."racing_tracks"
    ADD CONSTRAINT "racing_tracks_mode_difficulty_key" UNIQUE ("mode", "difficulty");



ALTER TABLE ONLY "public"."racing_tracks"
    ADD CONSTRAINT "racing_tracks_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."rent_payments"
    ADD CONSTRAINT "rent_payments_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."transactions"
    ADD CONSTRAINT "transactions_pkey" PRIMARY KEY ("id");



CREATE UNIQUE INDEX "admin_adjustment_idempotency_idx" ON "public"."transactions" USING "btree" ("user_id", "ref") WHERE (("kind" = 'admin_adjustment'::"text") AND ("ref" IS NOT NULL));



CREATE INDEX "admin_audit_created_idx" ON "public"."admin_audit_log" USING "btree" ("created_at" DESC);



CREATE INDEX "admin_audit_target_idx" ON "public"."admin_audit_log" USING "btree" ("target_user_id", "created_at" DESC);



CREATE INDEX "admin_notifications_created_idx" ON "public"."admin_notifications" USING "btree" ("created_at" DESC);



CREATE INDEX "car_listings_active_idx" ON "public"."car_listings" USING "btree" ("price") WHERE ("status" = 'active'::"text");



CREATE INDEX "cat_works_property_idx" ON "public"."cat_works" USING "btree" ("property_id");



CREATE INDEX "notifications_user_idx" ON "public"."notifications" USING "btree" ("user_id", "created_at" DESC);



CREATE UNIQUE INDEX "one_active_listing_per_car" ON "public"."car_listings" USING "btree" ("car_id") WHERE ("status" = 'active'::"text");



CREATE INDEX "player_achievements_user_earned_idx" ON "public"."player_achievements" USING "btree" ("user_id", "earned_at" DESC);



CREATE INDEX "player_cars_owner_idx" ON "public"."player_cars" USING "btree" ("owner_id");



CREATE UNIQUE INDEX "player_minigame_runs_one_active_idx" ON "public"."player_minigame_runs" USING "btree" ("user_id") WHERE ("completed_at" IS NULL);



CREATE INDEX "player_minigame_runs_user_game_completed_idx" ON "public"."player_minigame_runs" USING "btree" ("user_id", "game_id", "completed_at" DESC);



CREATE INDEX "player_racing_records_coins_idx" ON "public"."player_racing_records" USING "btree" ("best_coins_value" DESC) WHERE ("mode" = 'coins'::"text");



CREATE INDEX "player_racing_records_endless_idx" ON "public"."player_racing_records" USING "btree" ("best_distance_m" DESC) WHERE ("mode" = 'endless'::"text");



CREATE INDEX "player_racing_records_time_idx" ON "public"."player_racing_records" USING "btree" ("best_elapsed_ms") WHERE (("mode" = 'time'::"text") AND ("best_elapsed_ms" IS NOT NULL));



CREATE INDEX "player_racing_results_created_at_idx" ON "public"."player_racing_results" USING "btree" ("created_at" DESC);



CREATE INDEX "player_racing_results_mode_distance_idx" ON "public"."player_racing_results" USING "btree" ("mode", "distance_m" DESC);



CREATE INDEX "player_racing_results_time_idx" ON "public"."player_racing_results" USING "btree" ("mode", "successful", "elapsed_ms");



CREATE INDEX "player_racing_results_user_created_idx" ON "public"."player_racing_results" USING "btree" ("user_id", "created_at" DESC);



CREATE UNIQUE INDEX "player_racing_sessions_one_active_idx" ON "public"."player_racing_sessions" USING "btree" ("user_id") WHERE ("status" = ANY (ARRAY['active'::"text", 'paused'::"text"]));



CREATE INDEX "player_racing_sessions_started_status_idx" ON "public"."player_racing_sessions" USING "btree" ("started_at" DESC, "status");



CREATE INDEX "player_racing_sessions_user_mode_finished_idx" ON "public"."player_racing_sessions" USING "btree" ("user_id", "mode", "finished_at" DESC);



CREATE UNIQUE INDEX "player_random_events_one_active" ON "public"."player_random_events" USING "btree" ("user_id") WHERE ("resolved_at" IS NULL);



CREATE INDEX "player_random_events_user_created_idx" ON "public"."player_random_events" USING "btree" ("user_id", "created_at" DESC);



CREATE INDEX "player_state_earned_idx" ON "public"."player_state" USING "btree" ("lifetime_earned" DESC);



CREATE INDEX "player_unlocks_idx" ON "public"."player_unlocks" USING "btree" ("user_id") WHERE ("consumed_at" IS NULL);



CREATE INDEX "player_works_running_idx" ON "public"."player_works" USING "btree" ("user_id", "status");



CREATE INDEX "profile_visits_profile_last_seen_idx" ON "public"."profile_visits" USING "btree" ("profile_id", "last_seen_at" DESC);



CREATE INDEX "profile_visits_visitor_idx" ON "public"."profile_visits" USING "btree" ("visitor_id", "last_seen_at" DESC);



CREATE INDEX "profiles_created_idx" ON "public"."profiles" USING "btree" ("created_at" DESC);



CREATE INDEX "profiles_last_seen_idx" ON "public"."profiles" USING "btree" ("last_seen" DESC);



CREATE INDEX "rent_pending_idx" ON "public"."rent_payments" USING "btree" ("user_id", "created_at") WHERE ("claimed_at" IS NULL);



CREATE INDEX "transactions_user_idx" ON "public"."transactions" USING "btree" ("user_id", "created_at" DESC);



CREATE OR REPLACE TRIGGER "admin_event_large_transaction_insert" AFTER INSERT ON "public"."transactions" FOR EACH ROW EXECUTE FUNCTION "internal"."admin_event_large_transaction"();



CREATE OR REPLACE TRIGGER "admin_event_listing_insert" AFTER INSERT ON "public"."car_listings" FOR EACH ROW EXECUTE FUNCTION "internal"."admin_event_new_listing"();



CREATE OR REPLACE TRIGGER "admin_event_profile_insert" AFTER INSERT ON "public"."profiles" FOR EACH ROW EXECUTE FUNCTION "internal"."admin_event_new_profile"();



CREATE OR REPLACE TRIGGER "cat_properties_guard_garage_tier" BEFORE UPDATE OF "kind", "tier" ON "public"."cat_properties" FOR EACH ROW EXECUTE FUNCTION "internal"."guard_garage_tier_change"();



ALTER TABLE ONLY "public"."admin_audit_log"
    ADD CONSTRAINT "admin_audit_log_admin_user_id_fkey" FOREIGN KEY ("admin_user_id") REFERENCES "auth"."users"("id");



ALTER TABLE ONLY "public"."admin_audit_log"
    ADD CONSTRAINT "admin_audit_log_target_user_id_fkey" FOREIGN KEY ("target_user_id") REFERENCES "auth"."users"("id");



ALTER TABLE ONLY "public"."admin_notifications"
    ADD CONSTRAINT "admin_notifications_target_user_id_fkey" FOREIGN KEY ("target_user_id") REFERENCES "auth"."users"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."admin_object_drafts"
    ADD CONSTRAINT "admin_object_drafts_created_by_fkey" FOREIGN KEY ("created_by") REFERENCES "auth"."users"("id");



ALTER TABLE ONLY "public"."admin_object_drafts"
    ADD CONSTRAINT "admin_object_drafts_updated_by_fkey" FOREIGN KEY ("updated_by") REFERENCES "auth"."users"("id");



ALTER TABLE ONLY "public"."admin_users"
    ADD CONSTRAINT "admin_users_created_by_fkey" FOREIGN KEY ("created_by") REFERENCES "auth"."users"("id");



ALTER TABLE ONLY "public"."admin_users"
    ADD CONSTRAINT "admin_users_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."car_listings"
    ADD CONSTRAINT "car_listings_car_id_fkey" FOREIGN KEY ("car_id") REFERENCES "public"."player_cars"("id");



ALTER TABLE ONLY "public"."car_listings"
    ADD CONSTRAINT "car_listings_seller_id_fkey" FOREIGN KEY ("seller_id") REFERENCES "auth"."users"("id");



ALTER TABLE ONLY "public"."car_trades"
    ADD CONSTRAINT "car_trades_buyer_id_fkey" FOREIGN KEY ("buyer_id") REFERENCES "auth"."users"("id");



ALTER TABLE ONLY "public"."car_trades"
    ADD CONSTRAINT "car_trades_listing_id_fkey" FOREIGN KEY ("listing_id") REFERENCES "public"."car_listings"("id");



ALTER TABLE ONLY "public"."car_trades"
    ADD CONSTRAINT "car_trades_seller_id_fkey" FOREIGN KEY ("seller_id") REFERENCES "auth"."users"("id");



ALTER TABLE ONLY "public"."cat_works"
    ADD CONSTRAINT "cat_works_property_id_fkey" FOREIGN KEY ("property_id") REFERENCES "public"."cat_properties"("id");



ALTER TABLE ONLY "public"."cat_works"
    ADD CONSTRAINT "cat_works_requires_fkey" FOREIGN KEY ("requires") REFERENCES "public"."cat_works"("id");



ALTER TABLE ONLY "public"."cat_works"
    ADD CONSTRAINT "cat_works_tool_fkey" FOREIGN KEY ("tool") REFERENCES "public"."cat_tools"("id");



ALTER TABLE ONLY "public"."notifications"
    ADD CONSTRAINT "notifications_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."player_achievement_shelf"
    ADD CONSTRAINT "player_achievement_shelf_earned_fk" FOREIGN KEY ("user_id", "achievement_id") REFERENCES "public"."player_achievements"("user_id", "achievement_id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."player_achievement_shelf"
    ADD CONSTRAINT "player_achievement_shelf_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."player_achievements"
    ADD CONSTRAINT "player_achievements_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."player_bans"
    ADD CONSTRAINT "player_bans_banned_by_fkey" FOREIGN KEY ("banned_by") REFERENCES "auth"."users"("id");



ALTER TABLE ONLY "public"."player_bans"
    ADD CONSTRAINT "player_bans_revoked_by_fkey" FOREIGN KEY ("revoked_by") REFERENCES "auth"."users"("id");



ALTER TABLE ONLY "public"."player_bans"
    ADD CONSTRAINT "player_bans_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."player_business"
    ADD CONSTRAINT "player_business_biz_id_fkey" FOREIGN KEY ("biz_id") REFERENCES "public"."cat_business"("id");



ALTER TABLE ONLY "public"."player_business"
    ADD CONSTRAINT "player_business_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."player_cars"
    ADD CONSTRAINT "player_cars_garage_id_fkey" FOREIGN KEY ("garage_id") REFERENCES "public"."cat_properties"("id");



ALTER TABLE ONLY "public"."player_cars"
    ADD CONSTRAINT "player_cars_model_id_fkey" FOREIGN KEY ("model_id") REFERENCES "public"."cat_cars"("id");



ALTER TABLE ONLY "public"."player_cars"
    ADD CONSTRAINT "player_cars_owner_id_fkey" FOREIGN KEY ("owner_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."player_daily"
    ADD CONSTRAINT "player_daily_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."player_district"
    ADD CONSTRAINT "player_district_obj_id_fkey" FOREIGN KEY ("obj_id") REFERENCES "public"."cat_district"("id");



ALTER TABLE ONLY "public"."player_district"
    ADD CONSTRAINT "player_district_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."player_event_state"
    ADD CONSTRAINT "player_event_state_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."player_minigame_runs"
    ADD CONSTRAINT "player_minigame_runs_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."player_properties"
    ADD CONSTRAINT "player_properties_property_id_fkey" FOREIGN KEY ("property_id") REFERENCES "public"."cat_properties"("id");



ALTER TABLE ONLY "public"."player_properties"
    ADD CONSTRAINT "player_properties_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."player_racing_records"
    ADD CONSTRAINT "player_racing_records_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."player_racing_results"
    ADD CONSTRAINT "player_racing_results_session_id_fkey" FOREIGN KEY ("session_id") REFERENCES "public"."player_racing_sessions"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."player_racing_results"
    ADD CONSTRAINT "player_racing_results_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."player_racing_sessions"
    ADD CONSTRAINT "player_racing_sessions_car_id_fkey" FOREIGN KEY ("car_id") REFERENCES "public"."player_cars"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."player_racing_sessions"
    ADD CONSTRAINT "player_racing_sessions_track_id_fkey" FOREIGN KEY ("track_id") REFERENCES "public"."racing_tracks"("id");



ALTER TABLE ONLY "public"."player_racing_sessions"
    ADD CONSTRAINT "player_racing_sessions_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."player_racing_statistics"
    ADD CONSTRAINT "player_racing_statistics_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."player_random_events"
    ADD CONSTRAINT "player_random_events_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."player_rep_claims"
    ADD CONSTRAINT "player_rep_claims_level_fkey" FOREIGN KEY ("level") REFERENCES "public"."cat_rep_levels"("level");



ALTER TABLE ONLY "public"."player_rep_claims"
    ADD CONSTRAINT "player_rep_claims_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."player_reward_history"
    ADD CONSTRAINT "player_reward_history_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."player_state"
    ADD CONSTRAINT "player_state_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."player_streak"
    ADD CONSTRAINT "player_streak_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."player_task_claims"
    ADD CONSTRAINT "player_task_claims_task_id_fkey" FOREIGN KEY ("task_id") REFERENCES "public"."cat_tasks"("id");



ALTER TABLE ONLY "public"."player_task_claims"
    ADD CONSTRAINT "player_task_claims_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."player_tools"
    ADD CONSTRAINT "player_tools_tool_id_fkey" FOREIGN KEY ("tool_id") REFERENCES "public"."cat_tools"("id");



ALTER TABLE ONLY "public"."player_tools"
    ADD CONSTRAINT "player_tools_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."player_unlocks"
    ADD CONSTRAINT "player_unlocks_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."player_works"
    ADD CONSTRAINT "player_works_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."player_works"
    ADD CONSTRAINT "player_works_work_id_fkey" FOREIGN KEY ("work_id") REFERENCES "public"."cat_works"("id");



ALTER TABLE ONLY "public"."profile_ratings"
    ADD CONSTRAINT "profile_ratings_profile_id_fkey" FOREIGN KEY ("profile_id") REFERENCES "public"."profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."profile_ratings"
    ADD CONSTRAINT "profile_ratings_voter_id_fkey" FOREIGN KEY ("voter_id") REFERENCES "public"."profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."profile_visits"
    ADD CONSTRAINT "profile_visits_profile_id_fkey" FOREIGN KEY ("profile_id") REFERENCES "public"."profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."profile_visits"
    ADD CONSTRAINT "profile_visits_visitor_id_fkey" FOREIGN KEY ("visitor_id") REFERENCES "public"."profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."profiles"
    ADD CONSTRAINT "profiles_id_fkey" FOREIGN KEY ("id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."rent_payments"
    ADD CONSTRAINT "rent_payments_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."transactions"
    ADD CONSTRAINT "transactions_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



CREATE POLICY "Admins can read all bans" ON "public"."player_bans" FOR SELECT TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM "public"."admin_users" "au"
  WHERE ("au"."user_id" = "auth"."uid"()))));



CREATE POLICY "Admins can read all player states" ON "public"."player_state" FOR SELECT TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM "public"."admin_users" "au"
  WHERE ("au"."user_id" = "auth"."uid"()))));



CREATE POLICY "Admins can read all profiles" ON "public"."profiles" FOR SELECT TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM "public"."admin_users" "au"
  WHERE ("au"."user_id" = "auth"."uid"()))));



CREATE POLICY "Admins can read all transactions" ON "public"."transactions" FOR SELECT TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM "public"."admin_users" "au"
  WHERE ("au"."user_id" = "auth"."uid"()))));



CREATE POLICY "Admins can read audit log" ON "public"."admin_audit_log" FOR SELECT TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM "public"."admin_users" "au"
  WHERE ("au"."user_id" = "auth"."uid"()))));



CREATE POLICY "Admins can read own record" ON "public"."admin_users" FOR SELECT TO "authenticated" USING (("user_id" = "auth"."uid"()));



CREATE POLICY "Players can read their own achievements" ON "public"."player_achievements" FOR SELECT TO "authenticated" USING ((( SELECT "auth"."uid"() AS "uid") = "user_id"));



ALTER TABLE "public"."admin_audit_log" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."admin_notifications" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."admin_object_drafts" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."admin_users" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."car_listings" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."car_trades" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."cat_business" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."cat_cars" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."cat_daily" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."cat_district" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."cat_properties" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "cat_read" ON "public"."cat_business" FOR SELECT TO "authenticated" USING (true);



CREATE POLICY "cat_read" ON "public"."cat_cars" FOR SELECT TO "authenticated" USING (true);



CREATE POLICY "cat_read" ON "public"."cat_daily" FOR SELECT TO "authenticated" USING (true);



CREATE POLICY "cat_read" ON "public"."cat_district" FOR SELECT TO "authenticated" USING (true);



CREATE POLICY "cat_read" ON "public"."cat_properties" FOR SELECT TO "authenticated" USING (true);



CREATE POLICY "cat_read" ON "public"."cat_rep_levels" FOR SELECT TO "authenticated" USING (true);



CREATE POLICY "cat_read" ON "public"."cat_streak_bonus" FOR SELECT TO "authenticated" USING (true);



CREATE POLICY "cat_read" ON "public"."cat_tasks" FOR SELECT TO "authenticated" USING (true);



CREATE POLICY "cat_read" ON "public"."cat_tools" FOR SELECT TO "authenticated" USING (true);



CREATE POLICY "cat_read" ON "public"."cat_works" FOR SELECT TO "authenticated" USING (true);



ALTER TABLE "public"."cat_rep_levels" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."cat_streak_bonus" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."cat_tasks" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."cat_tools" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."cat_works" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "cfg_read" ON "public"."game_config" FOR SELECT TO "authenticated" USING (true);



ALTER TABLE "public"."game_config" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "market_read" ON "public"."car_listings" FOR SELECT TO "authenticated" USING ((("status" = 'active'::"text") OR ("seller_id" = "auth"."uid"())));



ALTER TABLE "public"."notifications" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "own_read" ON "public"."car_trades" FOR SELECT TO "authenticated" USING ((("seller_id" = "auth"."uid"()) OR ("buyer_id" = "auth"."uid"())));



CREATE POLICY "own_read" ON "public"."notifications" FOR SELECT TO "authenticated" USING (("user_id" = "auth"."uid"()));



CREATE POLICY "own_read" ON "public"."player_business" FOR SELECT TO "authenticated" USING (("user_id" = "auth"."uid"()));



CREATE POLICY "own_read" ON "public"."player_cars" FOR SELECT TO "authenticated" USING (("owner_id" = "auth"."uid"()));



CREATE POLICY "own_read" ON "public"."player_daily" FOR SELECT TO "authenticated" USING (("user_id" = "auth"."uid"()));



CREATE POLICY "own_read" ON "public"."player_district" FOR SELECT TO "authenticated" USING (("user_id" = "auth"."uid"()));



CREATE POLICY "own_read" ON "public"."player_properties" FOR SELECT TO "authenticated" USING (("user_id" = "auth"."uid"()));



CREATE POLICY "own_read" ON "public"."player_rep_claims" FOR SELECT TO "authenticated" USING (("user_id" = "auth"."uid"()));



CREATE POLICY "own_read" ON "public"."player_reward_history" FOR SELECT TO "authenticated" USING (("user_id" = "auth"."uid"()));



CREATE POLICY "own_read" ON "public"."player_state" FOR SELECT TO "authenticated" USING (("user_id" = "auth"."uid"()));



CREATE POLICY "own_read" ON "public"."player_streak" FOR SELECT TO "authenticated" USING (("user_id" = "auth"."uid"()));



CREATE POLICY "own_read" ON "public"."player_task_claims" FOR SELECT TO "authenticated" USING (("user_id" = "auth"."uid"()));



CREATE POLICY "own_read" ON "public"."player_tools" FOR SELECT TO "authenticated" USING (("user_id" = "auth"."uid"()));



CREATE POLICY "own_read" ON "public"."player_unlocks" FOR SELECT TO "authenticated" USING (("user_id" = "auth"."uid"()));



CREATE POLICY "own_read" ON "public"."player_works" FOR SELECT TO "authenticated" USING (("user_id" = "auth"."uid"()));



CREATE POLICY "own_read" ON "public"."profiles" FOR SELECT TO "authenticated" USING (("id" = "auth"."uid"()));



CREATE POLICY "own_read" ON "public"."rent_payments" FOR SELECT TO "authenticated" USING (("user_id" = "auth"."uid"()));



CREATE POLICY "own_read" ON "public"."transactions" FOR SELECT TO "authenticated" USING (("user_id" = "auth"."uid"()));



ALTER TABLE "public"."player_achievement_shelf" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."player_achievements" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."player_bans" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."player_business" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."player_cars" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."player_daily" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."player_district" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."player_event_state" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."player_minigame_runs" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."player_properties" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."player_racing_records" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."player_racing_results" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."player_racing_sessions" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."player_racing_statistics" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."player_random_events" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."player_rep_claims" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."player_reward_history" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."player_state" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."player_streak" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."player_task_claims" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."player_tools" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."player_unlocks" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."player_works" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "profile ratings readable" ON "public"."profile_ratings" FOR SELECT TO "authenticated" USING (true);



ALTER TABLE "public"."profile_ratings" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."profile_visits" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."profiles" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "racing_records_read_own" ON "public"."player_racing_records" FOR SELECT TO "authenticated" USING (("user_id" = ( SELECT "auth"."uid"() AS "uid")));



CREATE POLICY "racing_results_read_own" ON "public"."player_racing_results" FOR SELECT TO "authenticated" USING (("user_id" = ( SELECT "auth"."uid"() AS "uid")));



CREATE POLICY "racing_statistics_read_own" ON "public"."player_racing_statistics" FOR SELECT TO "authenticated" USING (("user_id" = ( SELECT "auth"."uid"() AS "uid")));



ALTER TABLE "public"."racing_tracks" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "racing_tracks_read_active" ON "public"."racing_tracks" FOR SELECT TO "authenticated" USING ("is_active");



ALTER TABLE "public"."rent_payments" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."transactions" ENABLE ROW LEVEL SECURITY;




ALTER PUBLICATION "supabase_realtime" OWNER TO "postgres";


GRANT USAGE ON SCHEMA "public" TO "postgres";
GRANT USAGE ON SCHEMA "public" TO "anon";
GRANT USAGE ON SCHEMA "public" TO "authenticated";
GRANT USAGE ON SCHEMA "public" TO "service_role";






















































































































































REVOKE ALL ON FUNCTION "internal"."admin_actor_role"() FROM PUBLIC;



REVOKE ALL ON FUNCTION "internal"."admin_event_large_transaction"() FROM PUBLIC;



REVOKE ALL ON FUNCTION "internal"."admin_event_new_listing"() FROM PUBLIC;



REVOKE ALL ON FUNCTION "internal"."admin_event_new_profile"() FROM PUBLIC;



REVOKE ALL ON FUNCTION "internal"."emit_admin_event"("p_kind" "text", "p_title" "text", "p_body" "text", "p_target" "uuid") FROM PUBLIC;



REVOKE ALL ON FUNCTION "internal"."guard_garage_tier_change"() FROM PUBLIC;



REVOKE ALL ON FUNCTION "internal"."me"() FROM PUBLIC;



REVOKE ALL ON FUNCTION "internal"."race_build_world"("p_seed" integer, "p_max_distance" integer) FROM PUBLIC;



REVOKE ALL ON FUNCTION "internal"."race_distance_m"("p_elapsed_ms" integer, "p_mode" "text", "p_difficulty" "text", "p_car_hp" integer, "p_condition" integer) FROM PUBLIC;



REVOKE ALL ON FUNCTION "public"."abandon_race"("p_session_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."abandon_race"("p_session_id" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."admin_adjust_balance"("p_admin_user" "uuid", "p_target_user" "uuid", "p_amount" bigint, "p_reason" "text", "p_request_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."admin_adjust_balance"("p_admin_user" "uuid", "p_target_user" "uuid", "p_amount" bigint, "p_reason" "text", "p_request_id" "uuid") TO "service_role";
GRANT ALL ON FUNCTION "public"."admin_adjust_balance"("p_admin_user" "uuid", "p_target_user" "uuid", "p_amount" bigint, "p_reason" "text", "p_request_id" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."admin_adjust_xp"("p_target_user" "uuid", "p_xp" bigint, "p_reason" "text", "p_request_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."admin_adjust_xp"("p_target_user" "uuid", "p_xp" bigint, "p_reason" "text", "p_request_id" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."admin_anticheat_snapshot"("p_hours" integer, "p_limit" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."admin_anticheat_snapshot"("p_hours" integer, "p_limit" integer) TO "authenticated";



REVOKE ALL ON FUNCTION "public"."admin_close_listing"("p_listing_id" "uuid", "p_reason" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."admin_close_listing"("p_listing_id" "uuid", "p_reason" "text") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."admin_dashboard_snapshot_v2"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."admin_dashboard_snapshot_v2"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."admin_dashboard_snapshot_v2"() TO "authenticator";



REVOKE ALL ON FUNCTION "public"."admin_dashboard_stats"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."admin_dashboard_stats"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."admin_dashboard_stats"() TO "authenticator";



REVOKE ALL ON FUNCTION "public"."admin_dashboard_stats"("p_admin_user" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."admin_dashboard_stats"("p_admin_user" "uuid") TO "service_role";
GRANT ALL ON FUNCTION "public"."admin_dashboard_stats"("p_admin_user" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."admin_get_catalog"("p_catalog" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."admin_get_catalog"("p_catalog" "text") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."admin_get_config"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."admin_get_config"() TO "authenticated";



REVOKE ALL ON FUNCTION "public"."admin_list_audit"("p_limit" integer, "p_offset" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."admin_list_audit"("p_limit" integer, "p_offset" integer) TO "authenticated";



REVOKE ALL ON FUNCTION "public"."admin_list_players"("p_query" "text", "p_limit" integer, "p_offset" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."admin_list_players"("p_query" "text", "p_limit" integer, "p_offset" integer) TO "authenticated";



REVOKE ALL ON FUNCTION "public"."admin_market_overview"("p_limit" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."admin_market_overview"("p_limit" integer) TO "authenticated";



REVOKE ALL ON FUNCTION "public"."admin_object_list"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."admin_object_list"() TO "authenticated";



REVOKE ALL ON FUNCTION "public"."admin_object_publish"("p_object_type" "text", "p_object_id" "text", "p_reason" "text", "p_request_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."admin_object_publish"("p_object_type" "text", "p_object_id" "text", "p_reason" "text", "p_request_id" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."admin_object_save_draft"("p_object_type" "text", "p_payload" "jsonb", "p_reason" "text", "p_request_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."admin_object_save_draft"("p_object_type" "text", "p_payload" "jsonb", "p_reason" "text", "p_request_id" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."admin_object_set_active"("p_object_type" "text", "p_object_id" "text", "p_active" boolean, "p_reason" "text", "p_request_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."admin_object_set_active"("p_object_type" "text", "p_object_id" "text", "p_active" boolean, "p_reason" "text", "p_request_id" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."admin_player_detail"("p_target_user" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."admin_player_detail"("p_target_user" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."admin_racing_monitoring_snapshot"("p_hours" integer, "p_limit" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."admin_racing_monitoring_snapshot"("p_hours" integer, "p_limit" integer) TO "authenticated";



REVOKE ALL ON FUNCTION "public"."admin_revoke_ban"("p_target_user" "uuid", "p_reason" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."admin_revoke_ban"("p_target_user" "uuid", "p_reason" "text") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."admin_send_notification"("p_kind" "text", "p_title" "text", "p_body" "text", "p_target_user" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."admin_send_notification"("p_kind" "text", "p_title" "text", "p_body" "text", "p_target_user" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."admin_set_ban"("p_target_user" "uuid", "p_reason" "text", "p_banned_until" timestamp with time zone) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."admin_set_ban"("p_target_user" "uuid", "p_reason" "text", "p_banned_until" timestamp with time zone) TO "authenticated";



REVOKE ALL ON FUNCTION "public"."admin_update_catalog"("p_catalog" "text", "p_id" "text", "p_values" "jsonb", "p_reason" "text", "p_request_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."admin_update_catalog"("p_catalog" "text", "p_id" "text", "p_values" "jsonb", "p_reason" "text", "p_request_id" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."admin_update_config"("p_key" "text", "p_value" "jsonb", "p_reason" "text", "p_request_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."admin_update_config"("p_key" "text", "p_value" "jsonb", "p_reason" "text", "p_request_id" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."bump_talk"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."bump_talk"() TO "authenticated";



REVOKE ALL ON FUNCTION "public"."buy_business"("p_business" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."buy_business"("p_business" "text") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."buy_car"("p_model" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."buy_car"("p_model" "text") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."buy_property"("p_id" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."buy_property"("p_id" "text") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."buy_tool"("p_tool" "text", "p_to" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."buy_tool"("p_tool" "text", "p_to" integer) TO "authenticated";



REVOKE ALL ON FUNCTION "public"."car_deals"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."car_deals"() TO "authenticated";



REVOKE ALL ON FUNCTION "public"."check_my_achievements"("p_timezone_offset" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."check_my_achievements"("p_timezone_offset" integer) TO "authenticated";



REVOKE ALL ON FUNCTION "public"."claim_daily"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."claim_daily"() TO "authenticated";



REVOKE ALL ON FUNCTION "public"."claim_rent"("p_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."claim_rent"("p_id" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."claim_task"("p_task" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."claim_task"("p_task" "text") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."finish_minigame"("p_session_id" "uuid", "p_score" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."finish_minigame"("p_session_id" "uuid", "p_score" integer) TO "authenticated";



REVOKE ALL ON FUNCTION "public"."finish_race"("p_session_id" "uuid", "p_actions" "jsonb") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."finish_race"("p_session_id" "uuid", "p_actions" "jsonb") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."game_bootstrap"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."game_bootstrap"() TO "authenticated";



REVOKE ALL ON FUNCTION "public"."get_minigame_status"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."get_minigame_status"() TO "authenticated";



REVOKE ALL ON FUNCTION "public"."get_my_achievement_shelf"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."get_my_achievement_shelf"() TO "authenticated";



REVOKE ALL ON FUNCTION "public"."get_my_profile_visitors"("p_limit" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."get_my_profile_visitors"("p_limit" integer) TO "authenticated";



REVOKE ALL ON FUNCTION "public"."get_my_racing_stats"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."get_my_racing_stats"() TO "authenticated";



REVOKE ALL ON FUNCTION "public"."get_player_leaderboard"("p_metric" "text", "p_limit" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."get_player_leaderboard"("p_metric" "text", "p_limit" integer) TO "authenticated";



REVOKE ALL ON FUNCTION "public"."get_profile_rating_summary"("p_profile_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."get_profile_rating_summary"("p_profile_id" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."get_public_player_profile"("p_profile_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."get_public_player_profile"("p_profile_id" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."get_public_player_racing_stats"("p_profile_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."get_public_player_racing_stats"("p_profile_id" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."get_racing_leaderboard"("p_metric" "text", "p_limit" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."get_racing_leaderboard"("p_metric" "text", "p_limit" integer) TO "authenticated";



REVOKE ALL ON FUNCTION "public"."get_random_event"("p_weather" "text", "p_winter" boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."get_random_event"("p_weather" "text", "p_winter" boolean) TO "authenticated";



REVOKE ALL ON FUNCTION "public"."mark_notifications_read"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."mark_notifications_read"() TO "authenticated";



REVOKE ALL ON FUNCTION "public"."market_buy_listing"("p_listing_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."market_buy_listing"("p_listing_id" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."market_cancel_listing"("p_listing_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."market_cancel_listing"("p_listing_id" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."market_create_listing"("p_car_id" "uuid", "p_price" bigint) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."market_create_listing"("p_car_id" "uuid", "p_price" bigint) TO "authenticated";



REVOKE ALL ON FUNCTION "public"."market_listings"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."market_listings"() TO "authenticated";



REVOKE ALL ON FUNCTION "public"."market_my_cars"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."market_my_cars"() TO "authenticated";



REVOKE ALL ON FUNCTION "public"."market_my_listings"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."market_my_listings"() TO "authenticated";



REVOKE ALL ON FUNCTION "public"."market_my_trades"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."market_my_trades"() TO "authenticated";



REVOKE ALL ON FUNCTION "public"."move_car"("p_car" "uuid", "p_garage" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."move_car"("p_car" "uuid", "p_garage" "text") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."open_business"("p_biz" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."open_business"("p_biz" "text") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."pause_race"("p_session_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."pause_race"("p_session_id" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."record_profile_visit"("p_profile_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."record_profile_visit"("p_profile_id" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."reset_my_game"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."reset_my_game"() TO "authenticated";



REVOKE ALL ON FUNCTION "public"."resolve_random_event"("p_event_id" "uuid", "p_choice" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."resolve_random_event"("p_event_id" "uuid", "p_choice" integer) TO "authenticated";



REVOKE ALL ON FUNCTION "public"."resume_race"("p_session_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."resume_race"("p_session_id" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."set_my_achievement_shelf"("p_ids" "text"[]) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."set_my_achievement_shelf"("p_ids" "text"[]) TO "authenticated";



REVOKE ALL ON FUNCTION "public"."set_my_title"("p_title" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."set_my_title"("p_title" "text") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."set_profile_rating"("p_profile_id" "uuid", "p_value" smallint) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."set_profile_rating"("p_profile_id" "uuid", "p_value" smallint) TO "authenticated";



REVOKE ALL ON FUNCTION "public"."start_district"("p_obj" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."start_district"("p_obj" "text") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."start_minigame"("p_game_id" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."start_minigame"("p_game_id" "text") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."start_race"("p_mode" "text", "p_difficulty" "text", "p_car_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."start_race"("p_mode" "text", "p_difficulty" "text", "p_car_id" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."start_work"("p_work" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."start_work"("p_work" "text") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."sync_my_game_stats"("p_balance" bigint, "p_lifetime_earned" bigint, "p_xp" bigint) FROM PUBLIC;



REVOKE ALL ON FUNCTION "public"."trade_in"("p_car" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."trade_in"("p_car" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."update_my_profile"("p_display_name" "text", "p_bio" "text", "p_avatar_kind" "text", "p_avatar_data" "text", "p_avatar_frame" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."update_my_profile"("p_display_name" "text", "p_bio" "text", "p_avatar_kind" "text", "p_avatar_data" "text", "p_avatar_frame" "text") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."upgrade_business"("p_biz" "text", "p_to" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."upgrade_business"("p_biz" "text", "p_to" integer) TO "authenticated";


















GRANT ALL ON TABLE "public"."admin_audit_log" TO "service_role";
GRANT SELECT ON TABLE "public"."admin_audit_log" TO "authenticated";



GRANT ALL ON TABLE "public"."admin_notifications" TO "service_role";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."admin_object_drafts" TO "service_role";



GRANT ALL ON TABLE "public"."admin_users" TO "service_role";
GRANT SELECT ON TABLE "public"."admin_users" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."car_listings" TO "service_role";
GRANT SELECT ON TABLE "public"."car_listings" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."car_trades" TO "service_role";
GRANT SELECT ON TABLE "public"."car_trades" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."cat_business" TO "service_role";
GRANT SELECT ON TABLE "public"."cat_business" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."cat_cars" TO "service_role";
GRANT SELECT ON TABLE "public"."cat_cars" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."cat_daily" TO "service_role";
GRANT SELECT ON TABLE "public"."cat_daily" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."cat_district" TO "service_role";
GRANT SELECT ON TABLE "public"."cat_district" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."cat_properties" TO "service_role";
GRANT SELECT ON TABLE "public"."cat_properties" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."cat_rep_levels" TO "service_role";
GRANT SELECT ON TABLE "public"."cat_rep_levels" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."cat_streak_bonus" TO "service_role";
GRANT SELECT ON TABLE "public"."cat_streak_bonus" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."cat_tasks" TO "service_role";
GRANT SELECT ON TABLE "public"."cat_tasks" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."cat_tools" TO "service_role";
GRANT SELECT ON TABLE "public"."cat_tools" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."cat_works" TO "service_role";
GRANT SELECT ON TABLE "public"."cat_works" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."game_config" TO "service_role";
GRANT SELECT ON TABLE "public"."game_config" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."notifications" TO "service_role";
GRANT SELECT ON TABLE "public"."notifications" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."player_achievement_shelf" TO "service_role";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."player_achievements" TO "service_role";
GRANT SELECT ON TABLE "public"."player_achievements" TO "authenticated";



GRANT ALL ON TABLE "public"."player_bans" TO "service_role";
GRANT SELECT ON TABLE "public"."player_bans" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."player_business" TO "service_role";
GRANT SELECT ON TABLE "public"."player_business" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."player_cars" TO "service_role";
GRANT SELECT ON TABLE "public"."player_cars" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."player_daily" TO "service_role";
GRANT SELECT ON TABLE "public"."player_daily" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."player_district" TO "service_role";
GRANT SELECT ON TABLE "public"."player_district" TO "authenticated";



GRANT ALL ON TABLE "public"."player_event_state" TO "service_role";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."player_minigame_runs" TO "service_role";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."player_properties" TO "service_role";
GRANT SELECT ON TABLE "public"."player_properties" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."player_racing_records" TO "service_role";
GRANT SELECT ON TABLE "public"."player_racing_records" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."player_racing_results" TO "service_role";
GRANT SELECT ON TABLE "public"."player_racing_results" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."player_racing_sessions" TO "service_role";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."player_racing_statistics" TO "service_role";
GRANT SELECT ON TABLE "public"."player_racing_statistics" TO "authenticated";



GRANT ALL ON TABLE "public"."player_random_events" TO "service_role";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."player_rep_claims" TO "service_role";
GRANT SELECT ON TABLE "public"."player_rep_claims" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."player_reward_history" TO "service_role";
GRANT SELECT ON TABLE "public"."player_reward_history" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."player_state" TO "service_role";
GRANT SELECT ON TABLE "public"."player_state" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."player_streak" TO "service_role";
GRANT SELECT ON TABLE "public"."player_streak" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."player_task_claims" TO "service_role";
GRANT SELECT ON TABLE "public"."player_task_claims" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."player_tools" TO "service_role";
GRANT SELECT ON TABLE "public"."player_tools" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."player_unlocks" TO "service_role";
GRANT SELECT ON TABLE "public"."player_unlocks" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."player_works" TO "service_role";
GRANT SELECT ON TABLE "public"."player_works" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."profile_ratings" TO "service_role";
GRANT SELECT ON TABLE "public"."profile_ratings" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."profile_visits" TO "service_role";



GRANT SELECT,INSERT,REFERENCES,TRIGGER,TRUNCATE,MAINTAIN,UPDATE ON TABLE "public"."profiles" TO "service_role";
GRANT SELECT ON TABLE "public"."profiles" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."racing_tracks" TO "service_role";
GRANT SELECT ON TABLE "public"."racing_tracks" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."rent_payments" TO "service_role";
GRANT SELECT ON TABLE "public"."rent_payments" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."transactions" TO "service_role";
GRANT SELECT ON TABLE "public"."transactions" TO "authenticated";









ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "postgres";






ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "postgres";






ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON TABLES TO "postgres";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLES TO "anon";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLES TO "authenticated";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLES TO "service_role";































