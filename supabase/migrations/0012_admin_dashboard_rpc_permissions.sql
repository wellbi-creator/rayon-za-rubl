-- Stable zero-argument RPC for Scriptable admin dashboard.
create or replace function public.admin_dashboard_stats()
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  perform internal.admin_actor_role();
  return public.admin_dashboard_stats(auth.uid());
end;
$$;
grant usage on schema public to authenticated;
revoke all on function public.admin_dashboard_stats() from public, anon;
grant execute on function public.admin_dashboard_stats() to authenticated, authenticator;
revoke all on function public.admin_dashboard_stats(uuid) from public, anon;
grant execute on function public.admin_dashboard_stats(uuid) to authenticated;
notify pgrst, 'reload schema';