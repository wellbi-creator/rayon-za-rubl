-- Этап 1 из переноса достижений: серверное хранение факта получения.
-- Клиент может читать только собственные достижения; запись будет добавлена
-- отдельным серверным этапом вместе с проверкой условий и выдачей наград.

create table if not exists public.player_achievements (
  user_id uuid not null references auth.users(id) on delete cascade,
  achievement_id text not null,
  earned_at timestamptz not null default now(),
  primary key (user_id, achievement_id),
  constraint player_achievements_id_not_empty check (length(btrim(achievement_id)) > 0)
);

create index if not exists player_achievements_user_earned_idx
  on public.player_achievements (user_id, earned_at desc);

alter table public.player_achievements enable row level security;

drop policy if exists "Players can read their own achievements"
  on public.player_achievements;

create policy "Players can read their own achievements"
  on public.player_achievements
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

revoke all on table public.player_achievements from anon, authenticated;
grant select on table public.player_achievements to authenticated;
