-- Expand public profile statistics using server-owned progress records.
drop function if exists public.get_public_player_profile(uuid);

create function public.get_public_player_profile(p_profile_id uuid)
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
set search_path = public, pg_temp
as $function$
  select
    p.id,
    coalesce(nullif(p.display_name,''),nullif(p.username,''),p.first_name,'Игрок'),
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

revoke all on function public.get_public_player_profile(uuid) from public, anon;
grant execute on function public.get_public_player_profile(uuid) to authenticated;
