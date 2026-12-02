create or replace function internal.metric(p_user uuid,k text)
returns bigint language plpgsql stable set search_path=public,internal as $$
begin
 if k like 'w:%' then return (select count(*) from public.player_works where user_id=p_user and status='done' and work_id=substr(k,3)); end if;
 return case k
  when 'done' then (select count(*) from public.player_works where user_id=p_user and status='done')::bigint
  when 'sp' then (select materials_spent from public.player_state where user_id=p_user)
  when 'tb' then (select tool_purchases from public.player_state where user_id=p_user)::bigint
  when 'tk' then (select talks from public.player_state where user_id=p_user)::bigint
  when 'lvl' then (select xp/100+1 from public.player_state where user_id=p_user)
  when 'houses' then (select count(*) from public.player_properties pp join public.cat_properties c on c.id=pp.property_id where pp.user_id=p_user and c.kind='house' and not c.is_story)::bigint
  when 'gar' then (select count(*) from public.player_properties pp join public.cat_properties c on c.id=pp.property_id where pp.user_id=p_user and c.kind='garage')::bigint
  when 'rest' then (select count(*) from public.player_properties pp join public.cat_properties c on c.id=pp.property_id where pp.user_id=p_user and c.kind='house' and internal.prog(p_user,c.id)>=100)::bigint
  when 'mg' then (select count(*) from public.player_minigame_runs where user_id=p_user and completed_at is not null)::bigint
  when 'evc' then (select events_solved from public.player_state where user_id=p_user)::bigint
  else null end;
end; $$;
create or replace function public.resolve_random_event(p_event_id uuid,p_choice integer)
returns jsonb language plpgsql security definer set search_path=public,internal,pg_temp as $$
declare u uuid:=internal.me(); ev public.player_random_events; opts jsonb; opt jsonb; c bigint; r bigint; x integer; msg text; repairs integer;
begin
 if p_choice not between 0 and 1 then raise exception 'bad_event_choice'; end if;
 perform internal.lock_player(u);
 select * into ev from public.player_random_events where id=p_event_id and user_id=u and resolved_at is null for update;
 if not found then raise exception 'event_not_active'; end if;
 opts:=case ev.event_key
 when 0 then '[["Вызвать аварийку",8000,0,15,"Аварийка всё починила."],["Перекрыть вентиль самому",1000,0,8,"Кое-как справился, течь остановилась."]]'::jsonb
 when 1 then '[["Взять генератор напрокат",5000,0,10,"Свет вернулся."],["Подождать до утра",0,0,0,"Посидели при свечах."]]'::jsonb
 when 2 then '[["Заменить лампу",3000,0,8,"Во дворе снова светло."],["Не обращать внимания",0,0,0,"Пока обойдётся."]]'::jsonb
 when 3 then '[["Показать отчёт о работах",0,0,0,""],["Сослаться на занятость",2000,0,0,"Пришлось заплатить штраф."]]'::jsonb
 when 4 then '[["Помочь",0,2000,15,"Спасибо, сосед! Держи на чай."],["Отказать",0,0,0,"Ну ладно, сам как-нибудь."]]'::jsonb
 when 5 then '[["Взять заказ",0,12000,20,"Заказ выполнен, деньги получены."],["Отказаться",0,0,0,"Может, в другой раз."]]'::jsonb
 when 6 then '[["Заменить фонарь",4000,0,12,"Фонарь снова горит."],["Оставить до утра",0,0,0,"Во дворе тёмно, зато спокойно."]]'::jsonb
 when 7 then '[["Вызвать кровельщиков",7000,0,15,"Крышу залатали."],["Подставить вёдра",500,0,5,"Пока капает в вёдра…"]]'::jsonb
 when 8 then '[["Нанять уборщиков",3000,5000,20,"Двор расчистили, жильцы скинулись на чай."],["Расчистить самому",0,1500,10,"Размялся! Жильцы поблагодарили."]]'::jsonb
 when 9 then '[["Починить забор",4000,0,10,"Забор как новый."],["Подпереть доской",300,0,3,"Постоит ещё."]]'::jsonb
 when 10 then '[["Устроить двор-праздник",2000,7000,20,"Праздник удался! Жильцы скинулись на благоустройство."],["Просто погулять",0,0,5,"Хорошо живётся в хорошем районе."]]'::jsonb
 else '[["Вызвать мастера",6000,0,15,"Отопление налажено."],["Греть чайником",0,0,0,"Баба Зина ворчит, но терпит."]]'::jsonb end;
 opt:=opts->p_choice; c:=(opt->>1)::bigint; r:=(opt->>2)::bigint; x:=(opt->>3)::integer; msg:=opt->>4;
 if ev.event_key=3 and p_choice=0 then select count(*) into repairs from public.player_works where user_id=u and status='done'; if repairs>=3 then r:=10000;x:=20;msg:='Инспекция довольна: премия за порядок!'; else r:=0;x:=0;msg:='Пока работ мало, инспектор пожал плечами.'; end if; end if;
 if c>0 then perform internal.spend(u,c,'random_event',ev.id::text,false); end if;
 if r>0 then perform internal.credit(u,r,'random_event',ev.id::text,true); end if;
 update public.player_state set xp=xp+x,events_solved=events_solved+1,updated_at=now() where user_id=u;
 update public.player_random_events set resolved_at=now(),choice_index=p_choice,cost=c,reward=r,xp=x,rep=0 where id=ev.id;
 update public.player_event_state set active_event_id=null,next_event_at=now()+interval '10 minutes',updated_at=now() where user_id=u;
 perform internal.check_rep(u); perform internal.notify(u,'event','Служба района',coalesce(msg,'Событие решено.'));
 return jsonb_build_object('ok',true,'cost',c,'reward',r,'xp',x,'message',msg,'events_solved',(select events_solved from public.player_state where user_id=u));
end; $$;
