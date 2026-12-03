-- One-time Telegram confirmation for signing into the standalone iOS app.
-- This migration is a draft and must be reviewed before it is applied anywhere.

create table public.ios_telegram_link_requests (
  id uuid primary key default gen_random_uuid(),
  challenge_hash text not null unique
    check (challenge_hash ~ '^[0-9a-f]{64}$'),
  telegram_user_id bigint,
  telegram_username text,
  telegram_first_name text,
  user_id uuid references auth.users(id) on delete cascade,
  status text not null default 'pending'
    check (status in ('pending', 'confirmed', 'cancelled')),
  created_at timestamptz not null default now(),
  expires_at timestamptz not null,
  started_at timestamptz,
  confirmed_at timestamptz,
  consumed_at timestamptz,
  constraint ios_telegram_link_expiry_after_creation
    check (expires_at > created_at),
  constraint ios_telegram_link_confirmed_user
    check ((status = 'confirmed') = (user_id is not null)),
  constraint ios_telegram_link_confirmed_at
    check ((status = 'confirmed') = (confirmed_at is not null))
);

create index ios_telegram_link_requests_expiry_idx
  on public.ios_telegram_link_requests (expires_at);

alter table public.ios_telegram_link_requests enable row level security;
revoke all on table public.ios_telegram_link_requests from public, anon, authenticated;
grant all on table public.ios_telegram_link_requests to service_role;

-- Store only a one-way hash of the caller IP for request-creation throttling.
create table public.ios_telegram_link_attempts (
  ip_hash text primary key
    check (ip_hash ~ '^[0-9a-f]{64}$'),
  window_started_at timestamptz not null default now(),
  attempts integer not null default 1
    check (attempts between 1 and 6)
);

alter table public.ios_telegram_link_attempts enable row level security;
revoke all on table public.ios_telegram_link_attempts from public, anon, authenticated;
grant all on table public.ios_telegram_link_attempts to service_role;

create or replace function public.consume_ios_telegram_link_attempt(p_ip_hash text)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_attempts integer;
begin
  if p_ip_hash !~ '^[0-9a-f]{64}$' then
    return false;
  end if;

  insert into public.ios_telegram_link_attempts (ip_hash, window_started_at, attempts)
  values (p_ip_hash, pg_catalog.now(), 1)
  on conflict (ip_hash) do update
    set window_started_at = case
          when public.ios_telegram_link_attempts.window_started_at <= pg_catalog.now() - interval '10 minutes'
            then pg_catalog.now()
          else public.ios_telegram_link_attempts.window_started_at
        end,
        attempts = case
          when public.ios_telegram_link_attempts.window_started_at <= pg_catalog.now() - interval '10 minutes'
            then 1
          else least(public.ios_telegram_link_attempts.attempts + 1, 6)
        end
  returning attempts into v_attempts;

  return v_attempts <= 5;
end;
$$;

alter function public.consume_ios_telegram_link_attempt(text) owner to postgres;
revoke all on function public.consume_ios_telegram_link_attempt(text) from public, anon, authenticated;
grant execute on function public.consume_ios_telegram_link_attempt(text) to service_role;
