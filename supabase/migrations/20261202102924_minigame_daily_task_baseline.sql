create or replace function internal.daily_base(p_user uuid)
returns jsonb language plpgsql set search_path=public,internal as $function$
declare d date := (now() at time zone 'utc')::date; b jsonb;
begin
  select base into b from public.player_daily where user_id=p_user and day=d;
  if b is null then
    b:=jsonb_build_object('done',internal.metric(p_user,'done'),'sp',internal.metric(p_user,'sp'),
      'tb',internal.metric(p_user,'tb'),'tk',internal.metric(p_user,'tk'),'mg',internal.metric(p_user,'mg'));
    insert into public.player_daily(user_id,day,base) values(p_user,d,b) on conflict do nothing;
    select base into b from public.player_daily where user_id=p_user and day=d;
  elsif not (b ? 'mg') then
    b:=b || jsonb_build_object('mg',internal.metric(p_user,'mg'));
    update public.player_daily set base=b where user_id=p_user and day=d;
  end if;
  return b;
end $function$;

create or replace function public.get_minigame_status()
returns jsonb language plpgsql security definer
set search_path=public,internal,pg_temp as $$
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
