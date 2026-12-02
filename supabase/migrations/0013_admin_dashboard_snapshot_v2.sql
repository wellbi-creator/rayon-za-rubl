create or replace function public.admin_dashboard_snapshot_v2()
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

revoke all on function public.admin_dashboard_snapshot_v2() from public, anon;
grant execute on function public.admin_dashboard_snapshot_v2() to authenticated, authenticator;
notify pgrst, 'reload schema';
