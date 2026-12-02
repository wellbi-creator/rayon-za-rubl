-- Server-side showcase shelf for earned achievements.
create table if not exists public.player_achievement_shelf (
  user_id uuid not null references auth.users(id) on delete cascade,
  slot smallint not null check (slot between 1 and 6),
  achievement_id text not null,
  updated_at timestamptz not null default now(),
  primary key (user_id, slot),
  unique (user_id, achievement_id)
);

alter table public.player_achievement_shelf enable row level security;
revoke all on public.player_achievement_shelf from anon, authenticated;

create or replace function public.get_my_achievement_shelf()
returns text[]
language plpgsql
security definer
set search_path = public, internal
as $$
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

create or replace function public.set_my_achievement_shelf(p_ids text[])
returns text[]
language plpgsql
security definer
set search_path = public, internal
as $$
declare
  u uuid := internal.me();
  ids text[] := coalesce(p_ids, array[]::text[]);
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

revoke all on function public.get_my_achievement_shelf() from public, anon;
revoke all on function public.set_my_achievement_shelf(text[]) from public, anon;
grant execute on function public.get_my_achievement_shelf() to authenticated;
grant execute on function public.set_my_achievement_shelf(text[]) to authenticated;
