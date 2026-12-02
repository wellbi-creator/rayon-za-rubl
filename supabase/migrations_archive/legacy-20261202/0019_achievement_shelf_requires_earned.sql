alter table public.player_achievement_shelf
  add constraint player_achievement_shelf_earned_fk
  foreign key (user_id, achievement_id)
  references public.player_achievements(user_id, achievement_id)
  on delete cascade;
