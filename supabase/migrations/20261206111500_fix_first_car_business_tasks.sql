-- Restore the two ordinary onboarding tasks and make their progress measurable server-side.
-- Existing player_cars / player_business rows are counted, so players who already
-- completed these actions can claim their rewards immediately after deployment.

create or replace function internal.metric(p_user uuid, k text)
returns bigint
language plpgsql
stable
set search_path = ''
as $function$
begin
  if k like 'w:%' then
    return (
      select count(*)
      from public.player_works
      where user_id = p_user
        and status = 'done'
        and work_id = substr(k, 3)
    );
  end if;

  return case k
    when 'done' then (
      select count(*) from public.player_works
      where user_id = p_user and status = 'done'
    )::bigint
    when 'sp' then (
      select materials_spent from public.player_state where user_id = p_user
    )
    when 'tb' then (
      select tool_purchases from public.player_state where user_id = p_user
    )::bigint
    when 'tk' then (
      select talks from public.player_state where user_id = p_user
    )::bigint
    when 'lvl' then (
      select xp / 100 + 1 from public.player_state where user_id = p_user
    )
    when 'houses' then (
      select count(*)
      from public.player_properties pp
      join public.cat_properties c on c.id = pp.property_id
      where pp.user_id = p_user and c.kind = 'house' and not c.is_story
    )::bigint
    when 'gar' then (
      select count(*)
      from public.player_properties pp
      join public.cat_properties c on c.id = pp.property_id
      where pp.user_id = p_user and c.kind = 'garage'
    )::bigint
    when 'rest' then (
      select count(*)
      from public.player_properties pp
      join public.cat_properties c on c.id = pp.property_id
      where pp.user_id = p_user and c.kind = 'house'
        and internal.prog(p_user, c.id) >= 100
    )::bigint
    when 'mg' then (
      select count(*) from public.player_minigame_runs
      where user_id = p_user and completed_at is not null
    )::bigint
    when 'evc' then (
      select events_solved from public.player_state where user_id = p_user
    )::bigint
    when 'car' then (
      select count(*) from public.player_cars where owner_id = p_user
    )::bigint
    when 'bz' then (
      select count(*) from public.player_business where user_id = p_user
    )::bigint
    when 'race_runs' then (
      select count(*) from public.player_racing_results where user_id = p_user
    )::bigint
    when 'race_distance' then (
      select coalesce(sum(distance_m), 0) from public.player_racing_results where user_id = p_user
    )::bigint
    when 'race_coins' then (
      select coalesce(sum(coins_count), 0) from public.player_racing_results where user_id = p_user
    )::bigint
    when 'race_time' then (
      select count(*) from public.player_racing_results
      where user_id = p_user and mode = 'time' and successful
    )::bigint
    when 'race_clean' then (
      select count(*) from public.player_racing_results
      where user_id = p_user and collisions = 0 and successful
    )::bigint
    else null
  end;
end;
$function$;

update public.cat_tasks
set enabled = true
where id in ('n8', 'n11')
  and category = 'normal';
