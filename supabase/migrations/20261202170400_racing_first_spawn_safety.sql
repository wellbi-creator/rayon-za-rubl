create or replace function internal.race_build_world(p_seed integer,p_max_distance integer)
returns jsonb language plpgsql immutable
set search_path = ''
as $function$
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
$function$;