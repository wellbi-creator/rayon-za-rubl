-- Adds a rolling 24-hour new-player metric to the existing admin dashboard RPC.
-- Keeps the existing function signature, security checks, and all prior metrics.
create or replace function public.admin_dashboard_stats(p_admin_user uuid)
returns jsonb
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $function$
declare
  v_role text;
  v_out jsonb;
begin
  v_role := internal.admin_actor_role();
  if p_admin_user is distinct from auth.uid() then
    raise exception 'admin_actor_mismatch';
  end if;

  select jsonb_build_object(
    'total_players', (select count(*) from public.profiles),
    'online_players', (select count(*) from public.profiles where last_seen >= now() - interval '90 seconds'),
    'active_24h', (select count(*) from public.profiles where last_seen >= now() - interval '24 hours'),
    'new_24h', (select count(*) from public.profiles where created_at >= now() - interval '24 hours'),
    'new_today', (select count(*) from public.profiles where created_at >= date_trunc('day', now())),
    'new_7d', (select count(*) from public.profiles where created_at >= now() - interval '7 days'),
    'total_balance', (select coalesce(sum(balance),0) from public.player_state),
    'lifetime_earned', (select coalesce(sum(lifetime_earned),0) from public.player_state),
    'transactions_today', (select count(*) from public.transactions where created_at >= date_trunc('day', now())),
    'active_listings', (select count(*) from public.car_listings where status = 'active'),
    'completed_trades', (select count(*) from public.car_trades),
    'cars_total', (select count(*) from public.player_cars),
    'banned_players', (select count(*) from public.player_bans where revoked_at is null and (banned_until is null or banned_until > now())),
    'updated_at', now()
  ) into v_out;

  return v_out;
end;
$function$;