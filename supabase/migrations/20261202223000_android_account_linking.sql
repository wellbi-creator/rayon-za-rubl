create table public.android_link_codes (
  code_hash text primary key
    check (code_hash ~ '^[0-9a-f]{64}$'),
  user_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null,
  used_at timestamptz,
  constraint android_link_codes_expiry_after_creation
    check (expires_at > created_at)
);

alter table public.android_link_codes enable row level security;

revoke all on table public.android_link_codes from public, anon, authenticated;
grant all on table public.android_link_codes to service_role;

create index android_link_codes_user_expiry_idx
  on public.android_link_codes (user_id, expires_at);

create unique index android_link_codes_one_unused_per_user_idx
  on public.android_link_codes (user_id)
  where used_at is null;

create or replace function public.consume_android_link_code(p_code_hash text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid;
begin
  update public.android_link_codes
     set used_at = pg_catalog.now()
   where code_hash = p_code_hash
     and used_at is null
     and expires_at > pg_catalog.now()
  returning user_id into v_user_id;

  return v_user_id;
end;
$$;

alter function public.consume_android_link_code(text) owner to postgres;
revoke all on function public.consume_android_link_code(text) from public, anon, authenticated;
grant execute on function public.consume_android_link_code(text) to service_role;


-- A short pairing code needs an online guessing limit. Store only a hash of the
-- caller IP, never the raw address. Ten attempts are allowed per rolling
-- ten-minute window for each IP hash.
create table public.android_link_attempts (
  ip_hash text primary key
    check (ip_hash ~ '^[0-9a-f]{64}$'),
  window_started_at timestamptz not null default now(),
  attempts integer not null default 1
    check (attempts between 1 and 11)
);

alter table public.android_link_attempts enable row level security;
revoke all on table public.android_link_attempts from public, anon, authenticated;
grant all on table public.android_link_attempts to service_role;

create or replace function public.consume_android_link_attempt(p_ip_hash text)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_attempts integer;
begin
  insert into public.android_link_attempts (ip_hash, window_started_at, attempts)
  values (p_ip_hash, pg_catalog.now(), 1)
  on conflict (ip_hash) do update
    set window_started_at = case
          when public.android_link_attempts.window_started_at <= pg_catalog.now() - interval '10 minutes'
            then pg_catalog.now()
          else public.android_link_attempts.window_started_at
        end,
        attempts = case
          when public.android_link_attempts.window_started_at <= pg_catalog.now() - interval '10 minutes'
            then 1
          else pg_catalog.least(public.android_link_attempts.attempts + 1, 11)
        end
  returning attempts into v_attempts;

  return v_attempts <= 10;
end;
$$;

alter function public.consume_android_link_attempt(text) owner to postgres;
revoke all on function public.consume_android_link_attempt(text) from public, anon, authenticated;
grant execute on function public.consume_android_link_attempt(text) to service_role;
