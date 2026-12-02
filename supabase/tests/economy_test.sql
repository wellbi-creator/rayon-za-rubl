-- pgTAP: проверки экономики. Запуск: supabase test db
begin;
select plan(9);

insert into auth.users (id, aud, role, email) values ('00000000-0000-0000-0000-0000000000a1', 'authenticated', 'authenticated', 'tg1@telegram.local');
insert into public.profiles (id, tg_id) values ('00000000-0000-0000-0000-0000000000a1', 1001);
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000a1', true);

select is((public.game_bootstrap() -> 'state' ->> 'balance')::bigint, 1000000::bigint, 'старт: 1 000 000 ₽');
select throws_ok($$select public.buy_property('zina')$$, 'P0001', 'story_property', 'дом бабы Зины купить нельзя');
select lives_ok($$select public.buy_property('old')$$, 'покупка старого дома');
select is((select balance from public.player_state where user_id = '00000000-0000-0000-0000-0000000000a1'), 900000::bigint, 'списано 100 000');
select throws_ok($$select public.buy_property('old')$$, 'P0001', 'already_owned', 'повторная покупка запрещена');
select lives_ok($$select public.start_work('z1')$$, 'ремонт двери запущен');
select throws_ok($$select public.start_work('z1')$$, 'P0001', 'already_started', 'повторный запуск запрещён');
update public.player_works set ends_at = now() - interval '1 second' where work_id = 'z1';
select lives_ok($$select public.game_bootstrap()$$, 'ремонт завершился по серверному времени');
select lives_ok($$select public.claim_task('st2')$$, 'награда получена');

select * from finish();
rollback;
