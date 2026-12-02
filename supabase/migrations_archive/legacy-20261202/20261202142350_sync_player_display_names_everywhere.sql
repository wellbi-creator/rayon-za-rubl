-- Keep the current player nickname consistent in leaderboard, public profiles and visitor lists.
create or replace function public.get_player_leaderboard(
  p_metric text default 'earned'::text,
  p_limit integer default 50
)
returns table(
  place bigint,
  profile_id uuid,
  username text,
  first_name text,
  photo_url text,
  display_name text,
  avatar_kind text,
  avatar_data text,
  avatar_frame text,
  metric_value bigint
)
language plpgsql
stable
security definer
set search_path to 'public', 'pg_temp'
as $function$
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
$function$;

create or replace function public.get_public_player_profile(p_profile_id uuid)
returns table(
  profile_id uuid,
  display_name text,
  bio text,
  photo_url text,
  avatar_kind text,
  avatar_data text,
  avatar_frame text,
  lifetime_earned bigint,
  balance bigint,
  xp bigint,
  completed_repairs bigint,
  completed_tasks bigint,
  minigames_played bigint,
  events_solved bigint,
  cars_owned bigint,
  businesses_owned bigint,
  achievements_count bigint,
  houses_owned bigint
)
language sql
stable
security definer
set search_path to 'public', 'pg_temp'
as $function$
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
$function$;

create or replace function public.get_my_profile_visitors(p_limit integer default 30)
returns table(
  visitor_id uuid,
  username text,
  first_name text,
  photo_url text,
  display_name text,
  avatar_kind text,
  avatar_data text,
  avatar_frame text,
  last_seen_at timestamptz,
  total_visits bigint
)
language sql
stable
security definer
set search_path to 'public', 'pg_temp'
as $function$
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
$function$;
