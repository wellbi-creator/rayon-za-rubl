-- Полный сброс игрового прогресса текущего игрока.
-- Учетная запись Telegram/Supabase и модераторские записи сохраняются.
create or replace function public.reset_my_game()
returns jsonb
language plpgsql
security definer
set search_path = public, internal
as $$
declare
  u uuid := internal.me();
begin
  if u is null then
    raise exception 'not_authenticated';
  end if;

  -- Сначала связанные записи рынка, затем автомобили игрока.
  delete from car_trades where seller_id = u or buyer_id = u;
  delete from car_listings where seller_id = u;
  delete from player_cars where owner_id = u;

  -- Вся игровая история и состояние.
  delete from player_achievements where user_id = u;
  delete from player_unlocks where user_id = u;
  delete from player_reward_history where user_id = u;
  delete from player_rep_claims where user_id = u;
  delete from player_task_claims where user_id = u;
  delete from player_daily where user_id = u;
  delete from player_streak where user_id = u;
  delete from player_works where user_id = u;
  delete from player_district where user_id = u;
  delete from player_business where user_id = u;
  delete from player_tools where user_id = u;
  delete from player_properties where user_id = u;
  delete from rent_payments where user_id = u;
  delete from transactions where user_id = u;
  delete from notifications where user_id = u;
  delete from admin_notifications where target_user_id = u;
  delete from player_state where user_id = u;

  -- Сбрасываем социальные следы и оформление самого профиля.
  delete from profile_visits where visitor_id = u or profile_id = u;
  delete from profile_ratings where voter_id = u or profile_id = u;
  update profiles
     set display_name = null,
         bio = '',
         avatar_kind = 'tg',
         avatar_data = null,
         avatar_frame = null,
         updated_at = now()
   where id = u;

  -- После следующего bootstrap игрок получит стартовый баланс,
  -- первый дом, базовые инструменты и чистые счетчики.
  return jsonb_build_object('ok', true, 'reset_at', now());
end;
$$;

revoke all on function public.reset_my_game() from public, anon;
grant execute on function public.reset_my_game() to authenticated;
