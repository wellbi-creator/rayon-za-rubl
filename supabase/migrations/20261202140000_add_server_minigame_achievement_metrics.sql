-- Complete the server-side achievement metric set with completed mini-game sessions.
create or replace function public.check_my_achievements()
returns jsonb
language plpgsql
security definer
set search_path = public, internal
as $function$
declare
  u uuid := internal.me();
  v record;
  earned jsonb := '[]'::jsonb;
  metrics jsonb;
  rewards int[] := array[3000,10000,30000,100000];
  xps int[] := array[10,25,60,150];
  reps int[] := array[1,3,6,12];
  i int;
  aid text;
  amount bigint := 0;
  xp_add bigint := 0;
  rep_add bigint := 0;
  n int;
begin
  if u is null then raise exception 'not_authenticated'; end if;
  perform internal.lock_player(u);
  perform internal.finish_due(u);

  select jsonb_build_object(
    'done',(select count(*) from player_works where user_id=u and status='done'),
    'rest',(select count(*) from player_properties pp where pp.user_id=u and internal.prog(u,pp.property_id)>=100),
    'cars',(select count(*) from player_cars where owner_id=u),
    'earned',(select lifetime_earned from player_state where user_id=u),
    'spent',(select materials_spent from player_state where user_id=u),
    'tasks',(select count(*) from player_task_claims where user_id=u),
    'rep',internal.rep_level(u),
    'streak',(select coalesce(best,streak,0) from player_streak where user_id=u),
    'occ',(select coalesce(sum(case when internal.prog(u,pp.property_id)>=50 then floor(cp.flats*internal.prog(u,pp.property_id)/100.0) else 0 end),0)
           from player_properties pp join cat_properties cp on cp.id=pp.property_id where pp.user_id=u and cp.kind='house'),
    'biz',(select count(*) from player_business where user_id=u),
    'games',(select count(*) from player_minigame_runs where user_id=u and completed_at is not null),
    'events',(select events_solved from player_state where user_id=u),
    'tool',(select coalesce(max(level),0) from player_tools where user_id=u),
    'talk',(select talks from player_state where user_id=u),
    'gar',(select count(*) from player_properties pp join cat_properties cp on cp.id=pp.property_id where pp.user_id=u and cp.kind='garage')
  ) into metrics;

  for v in select * from (values
    ('build','done',array[1,10,50,150]),
    ('rest','rest',array[1,3,5,8]),
    ('cars','cars',array[1,3,5,7]),
    ('earn','earned',array[100000,1000000,10000000,50000000]),
    ('spent','spent',array[50000,500000,2000000,10000000]),
    ('task','tasks',array[5,15,30,60]),
    ('rep','rep',array[3,5,8,12]),
    ('strk','streak',array[3,7,14,30]),
    ('occ','occ',array[4,15,40,80]),
    ('biz','biz',array[1,2,3,5]),
    ('game','games',array[1,10,30,100]),
    ('evt','events',array[1,5,15,30]),
    ('tool','tool',array[2,3,4,5])
  ) as t(prefix,metric,targets)
  loop
    for i in 1..4 loop
      aid := v.prefix || (i-1)::text;
      if coalesce((metrics->>v.metric)::bigint,0) >= v.targets[i] then
        insert into player_achievements(user_id,achievement_id)
        values(u,aid) on conflict do nothing;
        get diagnostics n = row_count;
        if n > 0 then
          amount := amount + rewards[i];
          xp_add := xp_add + xps[i];
          rep_add := rep_add + reps[i];
          earned := earned || jsonb_build_array(jsonb_build_object('id',aid,'reward',rewards[i],'xp',xps[i],'rep',reps[i]));
        end if;
      end if;
    end loop;
  end loop;

  -- Secret achievements currently based on server-owned counters.
  for aid in select unnest(array['sec1','sec3']) loop
    if (aid='sec1' and coalesce((metrics->>'talk')::int,0)>=100)
       or (aid='sec3' and coalesce((metrics->>'gar')::int,0)>=4) then
      insert into player_achievements(user_id,achievement_id) values(u,aid) on conflict do nothing;
      get diagnostics n = row_count;
      if n>0 then
        amount:=amount+25000; xp_add:=xp_add+100; rep_add:=rep_add+8;
        earned:=earned||jsonb_build_array(jsonb_build_object('id',aid,'reward',25000,'xp',100,'rep',8));
      end if;
    end if;
  end loop;

  if amount>0 then perform internal.credit(u,amount,'achievement','batch',true); end if;
  if xp_add>0 or rep_add>0 then
    update player_state set xp=xp+xp_add, rep_bonus=rep_bonus+rep_add, updated_at=now() where user_id=u;
  end if;
  return jsonb_build_object('new',earned,'metrics',metrics);
end;
$function$;

revoke all on function public.check_my_achievements() from public, anon;
grant execute on function public.check_my_achievements() to authenticated;
