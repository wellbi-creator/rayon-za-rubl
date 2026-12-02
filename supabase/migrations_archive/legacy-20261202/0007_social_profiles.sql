-- 0007_social_profiles.sql
-- Социальная основа: посещения профилей и серверный рейтинг.
-- Идентификатор игрока берётся только из auth.uid(); клиент не может подделать visitor_id.

create table if not exists public.profile_visits (
  id bigint generated always as identity primary key,
  visitor_id uuid not null references public.profiles(id) on delete cascade,
  profile_id uuid not null references public.profiles(id) on delete cascade,
  visit_day date not null default (now() at time zone 'utc')::date,
  first_seen_at timestamptz not null default now(),
  last_seen_at timestamptz not null default now(),
  visit_count integer not null default 1 check (visit_count > 0),
  constraint profile_visits_not_self check (visitor_id <> profile_id),
  constraint profile_visits_daily_unique unique (visitor_id, profile_id, visit_day)
);

create index if not exists profile_visits_profile_last_seen_idx
  on public.profile_visits (profile_id, last_seen_at desc);

create index if not exists profile_visits_visitor_idx
  on public.profile_visits (visitor_id, last_seen_at desc);

alter table public.profile_visits enable row level security;

-- Клиентам запрещено напрямую читать/писать таблицу.
revoke all on public.profile_visits from anon, authenticated;

create or replace function public.record_profile_visit(p_profile_id uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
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

create or replace function public.get_my_profile_visitors(p_limit integer default 30)
returns table (
  visitor_id uuid,
  username text,
  first_name text,
  photo_url text,
  last_seen_at timestamptz,
  total_visits bigint
)
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select
    pv.visitor_id,
    p.username,
    p.first_name,
    p.photo_url,
    max(pv.last_seen_at) as last_seen_at,
    sum(pv.visit_count)::bigint as total_visits
  from public.profile_visits pv
  join public.profiles p on p.id = pv.visitor_id
  where pv.profile_id = auth.uid()
  group by pv.visitor_id, p.username, p.first_name, p.photo_url
  order by max(pv.last_seen_at) desc
  limit greatest(1, least(coalesce(p_limit, 30), 100));
$$;

create or replace function public.get_player_leaderboard(
  p_metric text default 'earned',
  p_limit integer default 50
)
returns table (
  place bigint,
  profile_id uuid,
  username text,
  first_name text,
  photo_url text,
  metric_value bigint
)
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
begin
  if auth.uid() is null then
    raise exception 'not_authenticated';
  end if;

  if p_metric not in ('earned', 'balance', 'xp') then
    raise exception 'invalid_metric';
  end if;

  return query
  with ranked as (
    select
      p.id,
      p.username,
      p.first_name,
      p.photo_url,
      case p_metric
        when 'earned' then coalesce(ps.lifetime_earned, 0)
        when 'balance' then coalesce(ps.balance, 0)
        when 'xp' then coalesce(ps.xp, 0)
      end::bigint as score
    from public.profiles p
    left join public.player_state ps on ps.user_id = p.id
  )
  select
    row_number() over (order by r.score desc, r.id)::bigint,
    r.id,
    r.username,
    r.first_name,
    r.photo_url,
    r.score
  from ranked r
  order by r.score desc, r.id
  limit greatest(1, least(coalesce(p_limit, 50), 100));
end;
$$;

revoke all on function public.record_profile_visit(uuid) from public, anon;
revoke all on function public.get_my_profile_visitors(integer) from public, anon;
revoke all on function public.get_player_leaderboard(text, integer) from public, anon;

grant execute on function public.record_profile_visit(uuid) to authenticated;
grant execute on function public.get_my_profile_visitors(integer) to authenticated;
grant execute on function public.get_player_leaderboard(text, integer) to authenticated;
