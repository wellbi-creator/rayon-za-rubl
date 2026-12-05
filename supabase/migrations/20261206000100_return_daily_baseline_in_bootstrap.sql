-- Return authoritative UTC daily-task baseline with every game bootstrap.
CREATE OR REPLACE FUNCTION public.game_bootstrap()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'internal'
AS $function$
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
    'deals', public.car_deals(),
    'daily_base', internal.daily_base(u)
  );
end
$function$
"}]\n;
