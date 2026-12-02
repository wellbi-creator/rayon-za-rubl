# Production schema catalog snapshot

Snapshot date: 2026-12-02  
Source: read-only Supabase management/database metadata APIs for project `orkyrzwtywwxctqdzhjn`.  
Purpose: preserve a machine-derived inventory to reconstruct migrations safely. This file is documentation, not executable SQL.

## Scope and limitations

- Contains schema metadata only; no player records, balances, Telegram IDs, auth identities, or secrets.
- Does not reproduce Supabase-managed `auth`/`storage` schemas, platform roles, grants, publication settings, vault secrets, buckets or object storage.
- Does not replace `supabase db dump`.
- Do not use this snapshot to reset production or rewrite migration history.
- Production PostgreSQL: 17.12. The repo config is set to major version 17.

## Object counts checked

- Public tables: 47
- Table RLS enabled: 47
- Columns: 337
- Primary key definitions: 47
- Foreign-key relationships reported: 82
- Live migration records: 44
- Extensions reported by extension inventory: 78
- Active Edge Functions: 1

## Tables and columns

### `public.cat_properties`
- RLS: включён
- PK: id
- Колонки: `id` text, `kind` text [check: kind = ANY (ARRAY['house'::text, 'garage'::text])], `tier` text, `name` text, `price` bigint [check: price >= 0], `is_story` boolean default false, `flats` integer default 0 [check: flats >= 0], `rent_per_hour` integer default 0 [check: rent_per_hour >= 0], `slots` integer default 0 [check: slots >= 0], `is_active` boolean default true
- FK: cat_works_property_id_fkey: property_id → public.cat_properties(id); player_cars_garage_id_fkey: garage_id → public.cat_properties(id); player_properties_property_id_fkey: property_id → public.cat_properties(id)

### `public.cat_tools`
- RLS: включён
- PK: id
- Колонки: `id` text, `name` text, `category` text, `base_price` bigint [check: base_price > 0]
- FK: player_tools_tool_id_fkey: tool_id → public.cat_tools(id); cat_works_tool_fkey: tool → public.cat_tools(id)

### `public.cat_works`
- RLS: включён
- PK: id
- Колонки: `id` text, `property_id` text, `name` text, `description` text default ''::text, `cost` bigint [check: cost > 0], `minutes` integer [check: minutes > 0], `tool` text, `xp` integer default 0 [check: xp >= 0], `requires` text, `sort` integer default 0
- FK: player_works_work_id_fkey: work_id → public.cat_works(id); cat_works_requires_fkey: requires → public.cat_works(id); cat_works_tool_fkey: tool → public.cat_tools(id); cat_works_property_id_fkey: property_id → public.cat_properties(id)

### `public.cat_tasks`
- RLS: включён
- PK: id
- Колонки: `id` text, `category` text [check: category = ANY (ARRAY['story'::text, 'normal'::text, 'daily'::text, 'long'::text])], `name` text, `description` text default ''::text, `metric` text, `target` bigint [check: target > 0], `reward` bigint [check: reward >= 0], `xp` integer default 0, `enabled` boolean default true
- FK: player_task_claims_task_id_fkey: task_id → public.cat_tasks(id)

### `public.cat_cars`
- RLS: включён
- PK: id
- Колонки: `id` text, `name` text, `class` text, `price` bigint [check: price > 0], `hp` integer, `is_active` boolean default true, `color` text default '#4b83ff'::text, `body_style` text default 's'::text
- FK: player_cars_model_id_fkey: model_id → public.cat_cars(id)

### `public.game_config`
- RLS: включён
- PK: key
- Колонки: `key` text, `value` jsonb
- FK: —

### `public.profiles`
- RLS: включён
- PK: id
- Колонки: `id` uuid, `tg_id` bigint, `username` text, `first_name` text, `photo_url` text, `created_at` timestamp with time zone default now(), `last_seen` timestamp with time zone default now(), `display_name` text, `bio` text default ''::text, `avatar_kind` text default 'tg'::text, `avatar_data` text, `avatar_frame` text, `updated_at` timestamp with time zone default now(), `equipped_title` text
- FK: profile_ratings_voter_id_fkey: voter_id → public.profiles(id); profile_ratings_profile_id_fkey: profile_id → public.profiles(id); profile_visits_visitor_id_fkey: visitor_id → public.profiles(id); profiles_id_fkey: id → auth.users(id); profile_visits_profile_id_fkey: profile_id → public.profiles(id)

### `public.player_state`
- RLS: включён
- PK: user_id
- Колонки: `user_id` uuid, `balance` bigint default 0 [check: balance >= 0], `xp` bigint default 0 [check: xp >= 0], `lifetime_earned` bigint default 0 [check: lifetime_earned >= 0], `materials_spent` bigint default 0 [check: materials_spent >= 0], `tool_purchases` integer default 0, `talks` integer default 0, `tutorial` integer default 0, `rent_cursor` timestamp with time zone default now(), `created_at` timestamp with time zone default now(), `updated_at` timestamp with time zone default now(), `rep_bonus` bigint default 0, `events_solved` integer default 0, `night_visit_at` timestamp with time zone
- FK: player_state_user_id_fkey: user_id → auth.users(id)

### `public.player_properties`
- RLS: включён
- PK: user_id, property_id
- Колонки: `user_id` uuid, `property_id` text, `acquired_at` timestamp with time zone default now()
- FK: player_properties_property_id_fkey: property_id → public.cat_properties(id); player_properties_user_id_fkey: user_id → auth.users(id)

### `public.player_works`
- RLS: включён
- PK: user_id, work_id
- Колонки: `user_id` uuid, `work_id` text, `status` text [check: status = ANY (ARRAY['running'::text, 'done'::text])], `started_at` timestamp with time zone default now(), `ends_at` timestamp with time zone, `finished_at` timestamp with time zone, `cost_paid` bigint [check: cost_paid >= 0]
- FK: player_works_work_id_fkey: work_id → public.cat_works(id); player_works_user_id_fkey: user_id → auth.users(id)

### `public.player_tools`
- RLS: включён
- PK: user_id, tool_id
- Колонки: `user_id` uuid, `tool_id` text, `level` integer [check: level >= 1 AND level <= 5]
- FK: player_tools_tool_id_fkey: tool_id → public.cat_tools(id); player_tools_user_id_fkey: user_id → auth.users(id)

### `public.player_task_claims`
- RLS: включён
- PK: user_id, task_id, period
- Колонки: `user_id` uuid, `task_id` text, `period` date default '1970-01-01'::date, `claimed_at` timestamp with time zone default now()
- FK: player_task_claims_task_id_fkey: task_id → public.cat_tasks(id); player_task_claims_user_id_fkey: user_id → auth.users(id)

### `public.player_daily`
- RLS: включён
- PK: user_id, day
- Колонки: `user_id` uuid, `day` date, `base` jsonb
- FK: player_daily_user_id_fkey: user_id → auth.users(id)

### `public.rent_payments`
- RLS: включён
- PK: id
- Колонки: `id` uuid default gen_random_uuid(), `user_id` uuid, `source` text, `amount` bigint [check: amount > 0], `created_at` timestamp with time zone default now(), `claimed_at` timestamp with time zone
- FK: rent_payments_user_id_fkey: user_id → auth.users(id)

### `public.transactions`
- RLS: включён
- PK: id
- Колонки: `id` uuid default gen_random_uuid(), `user_id` uuid, `kind` text, `amount` bigint, `counts_as_earned` boolean default false, `ref` text, `created_at` timestamp with time zone default now()
- FK: transactions_user_id_fkey: user_id → auth.users(id)

### `public.notifications`
- RLS: включён
- PK: id
- Колонки: `id` uuid default gen_random_uuid(), `user_id` uuid, `kind` text, `from_name` text, `body` text, `created_at` timestamp with time zone default now(), `read_at` timestamp with time zone
- FK: notifications_user_id_fkey: user_id → auth.users(id)

### `public.player_cars`
- RLS: включён
- PK: id
- Колонки: `id` uuid default gen_random_uuid(), `owner_id` uuid, `model_id` text, `garage_id` text, `condition` integer default 100 [check: condition >= 0 AND condition <= 100], `invested` bigint default 0 [check: invested >= 0], `status` text default 'parked'::text [check: status = ANY (ARRAY['parked'::text, 'listed'::text])], `created_at` timestamp with time zone default now()
- FK: player_racing_sessions_car_id_fkey: car_id → public.player_cars(id); car_listings_car_id_fkey: car_id → public.player_cars(id); player_cars_garage_id_fkey: garage_id → public.cat_properties(id); player_cars_model_id_fkey: model_id → public.cat_cars(id); player_cars_owner_id_fkey: owner_id → auth.users(id)

### `public.car_listings`
- RLS: включён
- PK: id
- Колонки: `id` uuid default gen_random_uuid(), `car_id` uuid, `seller_id` uuid, `price` bigint [check: price > 0], `status` text default 'active'::text [check: status = ANY (ARRAY['active'::text, 'sold'::text, 'cancelled'::text])], `created_at` timestamp with time zone default now(), `closed_at` timestamp with time zone
- FK: car_listings_seller_id_fkey: seller_id → auth.users(id); car_listings_car_id_fkey: car_id → public.player_cars(id); car_trades_listing_id_fkey: listing_id → public.car_listings(id)

### `public.car_trades`
- RLS: включён
- PK: id
- Колонки: `id` uuid default gen_random_uuid(), `listing_id` uuid, `car_id` uuid, `seller_id` uuid, `buyer_id` uuid, `price` bigint [check: price > 0], `commission` bigint [check: commission >= 0], `seller_profit` bigint, `created_at` timestamp with time zone default now()
- FK: car_trades_seller_id_fkey: seller_id → auth.users(id); car_trades_buyer_id_fkey: buyer_id → auth.users(id); car_trades_listing_id_fkey: listing_id → public.car_listings(id)

### `public.cat_district`
- RLS: включён
- PK: id
- Колонки: `id` text, `name` text, `cost` bigint [check: cost > 0], `minutes` integer [check: minutes > 0], `rep` integer default 0, `xp` integer default 0, `min_level` integer default 1
- FK: player_district_obj_id_fkey: obj_id → public.cat_district(id)

### `public.cat_business`
- RLS: включён
- PK: id
- Колонки: `id` text, `name` text, `cost` bigint [check: cost > 0], `income_per_hour` bigint [check: income_per_hour > 0], `min_level` integer default 1, `is_active` boolean default true, `icon` text default '🏬'::text, `description` text default ''::text
- FK: player_business_biz_id_fkey: biz_id → public.cat_business(id)

### `public.cat_rep_levels`
- RLS: включён
- PK: level
- Колонки: `level` integer [check: level >= 1], `name` text, `need` bigint [check: need >= 0], `money` bigint default 0, `unlock` jsonb
- FK: player_rep_claims_level_fkey: level → public.cat_rep_levels(level)

### `public.cat_daily`
- RLS: включён
- PK: day
- Колонки: `day` integer [check: day >= 1 AND day <= 10], `label` text, `money` bigint default 0, `xp` integer default 0, `tool_up` boolean default false, `unlock` jsonb
- FK: —

### `public.cat_streak_bonus`
- RLS: включён
- PK: streak
- Колонки: `streak` integer, `money` bigint default 0, `unlock` jsonb
- FK: —

### `public.player_district`
- RLS: включён
- PK: user_id, obj_id
- Колонки: `user_id` uuid, `obj_id` text, `status` text [check: status = ANY (ARRAY['running'::text, 'done'::text])], `started_at` timestamp with time zone default now(), `ends_at` timestamp with time zone, `finished_at` timestamp with time zone
- FK: player_district_user_id_fkey: user_id → auth.users(id); player_district_obj_id_fkey: obj_id → public.cat_district(id)

### `public.player_business`
- RLS: включён
- PK: user_id, biz_id
- Колонки: `user_id` uuid, `biz_id` text, `level` integer [check: level >= 1 AND level <= 3], `opened_at` timestamp with time zone default now()
- FK: player_business_user_id_fkey: user_id → auth.users(id); player_business_biz_id_fkey: biz_id → public.cat_business(id)

### `public.player_streak`
- RLS: включён
- PK: user_id
- Колонки: `user_id` uuid, `last_day` date, `streak` integer default 0, `best` integer default 0
- FK: player_streak_user_id_fkey: user_id → auth.users(id)

### `public.player_reward_history`
- RLS: включён
- PK: id
- Колонки: `id` uuid default gen_random_uuid(), `user_id` uuid, `kind` text, `day` date, `detail` jsonb default '{}'::jsonb, `created_at` timestamp with time zone default now()
- FK: player_reward_history_user_id_fkey: user_id → auth.users(id)

### `public.player_rep_claims`
- RLS: включён
- PK: user_id, level
- Колонки: `user_id` uuid, `level` integer, `claimed_at` timestamp with time zone default now()
- FK: player_rep_claims_level_fkey: level → public.cat_rep_levels(level); player_rep_claims_user_id_fkey: user_id → auth.users(id)

### `public.player_unlocks`
- RLS: включён
- PK: id
- Колонки: `id` uuid default gen_random_uuid(), `user_id` uuid, `kind` text [check: kind = ANY (ARRAY['item'::text, 'trophy'::text, 'title'::text, 'avatar'::text, 'frame'::text])], `ref` text, `source` text, `created_at` timestamp with time zone default now(), `consumed_at` timestamp with time zone
- FK: player_unlocks_user_id_fkey: user_id → auth.users(id)

### `public.admin_users`
- RLS: включён
- PK: user_id
- Колонки: `user_id` uuid, `role` text [check: role = ANY (ARRAY['owner'::text, 'admin'::text, 'moderator'::text])], `created_at` timestamp with time zone default now(), `created_by` uuid
- FK: admin_users_created_by_fkey: created_by → auth.users(id); admin_users_user_id_fkey: user_id → auth.users(id)

### `public.player_bans`
- RLS: включён
- PK: user_id
- Колонки: `user_id` uuid, `reason` text, `banned_until` timestamp with time zone, `banned_by` uuid, `created_at` timestamp with time zone default now(), `revoked_at` timestamp with time zone, `revoked_by` uuid, `revoke_reason` text
- FK: player_bans_banned_by_fkey: banned_by → auth.users(id); player_bans_user_id_fkey: user_id → auth.users(id); player_bans_revoked_by_fkey: revoked_by → auth.users(id)

### `public.admin_audit_log`
- RLS: включён
- PK: id
- Колонки: `id` bigint, `admin_user_id` uuid, `action` text, `target_user_id` uuid, `reason` text, `result` text default 'success'::text, `metadata` jsonb default '{}'::jsonb, `created_at` timestamp with time zone default now()
- FK: admin_audit_log_target_user_id_fkey: target_user_id → auth.users(id); admin_audit_log_admin_user_id_fkey: admin_user_id → auth.users(id)

### `public.admin_notifications`
- RLS: включён
- PK: id
- Колонки: `id` bigint, `kind` text, `title` text, `body` text, `target_user_id` uuid, `created_at` timestamp with time zone default now(), `read_at` timestamp with time zone
- FK: admin_notifications_target_user_id_fkey: target_user_id → auth.users(id)

### `public.profile_visits`
- RLS: включён
- PK: id
- Колонки: `id` bigint, `visitor_id` uuid, `profile_id` uuid, `visit_day` date default ((now() AT TIME ZONE 'utc'::text))::date, `first_seen_at` timestamp with time zone default now(), `last_seen_at` timestamp with time zone default now(), `visit_count` integer default 1 [check: visit_count > 0]
- FK: profile_visits_visitor_id_fkey: visitor_id → public.profiles(id); profile_visits_profile_id_fkey: profile_id → public.profiles(id)

### `public.profile_ratings`
- RLS: включён
- PK: profile_id, voter_id
- Колонки: `profile_id` uuid, `voter_id` uuid, `value` smallint [check: value = ANY (ARRAY['-1'::integer, 1])], `created_at` timestamp with time zone default now(), `updated_at` timestamp with time zone default now()
- FK: profile_ratings_voter_id_fkey: voter_id → public.profiles(id); profile_ratings_profile_id_fkey: profile_id → public.profiles(id)

### `public.player_achievements`
- RLS: включён
- PK: user_id, achievement_id
- Колонки: `user_id` uuid, `achievement_id` text [check: length(btrim(achievement_id)) > 0], `earned_at` timestamp with time zone default now()
- FK: player_achievement_shelf_earned_fk: user_id,achievement_id → public.player_achievements(user_id,achievement_id); player_achievements_user_id_fkey: user_id → auth.users(id)

### `public.player_achievement_shelf`
- RLS: включён
- PK: user_id, slot
- Колонки: `user_id` uuid, `slot` smallint [check: slot >= 1 AND slot <= 6], `achievement_id` text, `updated_at` timestamp with time zone default now()
- FK: player_achievement_shelf_user_id_fkey: user_id → auth.users(id); player_achievement_shelf_earned_fk: user_id,achievement_id → public.player_achievements(user_id,achievement_id)

### `public.player_minigame_runs`
- RLS: включён
- PK: id
- Колонки: `id` uuid default gen_random_uuid(), `user_id` uuid, `game_id` text [check: game_id = ANY (ARRAY['wire'::text, 'leak'::text, 'trash'::text, 'del'::text])], `score` integer [check: score >= 0 AND score <= 100], `reward` bigint default 0 [check: reward >= 0], `started_at` timestamp with time zone default now(), `completed_at` timestamp with time zone
- FK: player_minigame_runs_user_id_fkey: user_id → auth.users(id)

### `public.player_event_state`
- RLS: включён
- PK: user_id
- Колонки: `user_id` uuid, `next_event_at` timestamp with time zone default (now() + '00:02:00'::interval), `active_event_id` uuid, `updated_at` timestamp with time zone default now()
- FK: player_event_state_user_id_fkey: user_id → auth.users(id)

### `public.player_random_events`
- RLS: включён
- PK: id
- Колонки: `id` uuid default gen_random_uuid(), `user_id` uuid, `event_key` smallint [check: event_key >= 0 AND event_key <= 11], `created_at` timestamp with time zone default now(), `resolved_at` timestamp with time zone, `choice_index` smallint, `cost` bigint default 0, `reward` bigint default 0, `xp` integer default 0, `rep` integer default 0
- FK: player_random_events_user_id_fkey: user_id → auth.users(id)

### `public.admin_object_drafts`
- RLS: включён
- PK: id
- Колонки: `id` uuid default gen_random_uuid(), `object_type` text [check: object_type = ANY (ARRAY['house'::text, 'garage'::text, 'business'::text, 'car'::text])], `object_id` text, `payload` jsonb [check: jsonb_typeof(payload) = 'object'::text], `status` text default 'draft'::text [check: status = ANY (ARRAY['draft'::text, 'published'::text])], `created_by` uuid, `updated_by` uuid, `created_at` timestamp with time zone default now(), `updated_at` timestamp with time zone default now(), `published_at` timestamp with time zone
- FK: admin_object_drafts_created_by_fkey: created_by → auth.users(id); admin_object_drafts_updated_by_fkey: updated_by → auth.users(id)

### `public.racing_tracks`
- RLS: включён
- PK: id
- Колонки: `id` text, `mode` text [check: mode = ANY (ARRAY['endless'::text, 'time'::text, 'coins'::text])], `difficulty` text, `distance_m` integer [check: distance_m > 0], `duration_ms` integer [check: duration_ms > 0], `time_limit_ms` integer, `base_reward` bigint default 0 [check: base_reward >= 0], `is_active` boolean default true, `created_at` timestamp with time zone default now()
- FK: player_racing_sessions_track_id_fkey: track_id → public.racing_tracks(id)

### `public.player_racing_sessions`
- RLS: включён
- PK: id
- Колонки: `id` uuid default gen_random_uuid(), `user_id` uuid, `mode` text [check: mode = ANY (ARRAY['endless'::text, 'time'::text, 'coins'::text])], `difficulty` text, `track_id` text, `car_id` uuid, `car_model_id` text, `car_class` text, `car_hp` integer [check: car_hp > 0], `car_condition` integer [check: car_condition >= 0 AND car_condition <= 100], `world` jsonb default '[]'::jsonb [check: jsonb_typeof(world) = 'array'::text], `started_at` timestamp with time zone default now(), `expires_at` timestamp with time zone, `status` text default 'active'::text [check: status = ANY (ARRAY['active'::text, 'paused'::text, 'finished'::text, 'expired'::text])], `result` jsonb default '{}'::jsonb, `reward` bigint default 0 [check: reward >= 0], `finished_at` timestamp with time zone, `paused_at` timestamp with time zone, `paused_total_ms` integer default 0 [check: paused_total_ms >= 0]
- FK: player_racing_sessions_track_id_fkey: track_id → public.racing_tracks(id); player_racing_sessions_user_id_fkey: user_id → auth.users(id); player_racing_results_session_id_fkey: session_id → public.player_racing_sessions(id); player_racing_sessions_car_id_fkey: car_id → public.player_cars(id)

### `public.player_racing_results`
- RLS: включён
- PK: id
- Колонки: `id` uuid default gen_random_uuid(), `session_id` uuid, `user_id` uuid, `mode` text [check: mode = ANY (ARRAY['endless'::text, 'time'::text, 'coins'::text])], `difficulty` text, `distance_m` integer default 0 [check: distance_m >= 0], `elapsed_ms` integer default 0 [check: elapsed_ms >= 0], `coins_count` integer default 0 [check: coins_count >= 0], `coins_value` bigint default 0 [check: coins_value >= 0], `collisions` integer default 0 [check: collisions >= 0], `bonuses_count` integer default 0 [check: bonuses_count >= 0], `successful` boolean default false, `medal` text [check: (medal = ANY (ARRAY['bronze'::text, 'silver'::text, 'gold'::text])) OR medal IS NULL], `reward` bigint default 0 [check: reward >= 0], `created_at` timestamp with time zone default now()
- FK: player_racing_results_session_id_fkey: session_id → public.player_racing_sessions(id); player_racing_results_user_id_fkey: user_id → auth.users(id)

### `public.player_racing_records`
- RLS: включён
- PK: user_id, mode, difficulty
- Колонки: `user_id` uuid, `mode` text [check: mode = ANY (ARRAY['endless'::text, 'time'::text, 'coins'::text])], `difficulty` text, `best_distance_m` integer default 0, `best_elapsed_ms` integer, `best_coins_count` integer default 0, `best_coins_value` bigint default 0, `best_reward` bigint default 0, `best_medal` text [check: (best_medal = ANY (ARRAY['bronze'::text, 'silver'::text, 'gold'::text])) OR best_medal IS NULL], `updated_at` timestamp with time zone default now()
- FK: player_racing_records_user_id_fkey: user_id → auth.users(id)

### `public.player_racing_statistics`
- RLS: включён
- PK: user_id
- Колонки: `user_id` uuid, `endless_best_distance` integer default 0, `endless_best_coin_value` bigint default 0, `coins_best_value` bigint default 0, `time_best_ms` integer, `time_trials_completed` integer default 0, `total_runs` bigint default 0, `total_distance_m` bigint default 0, `total_collisions` bigint default 0, `total_coins` bigint default 0, `total_coin_value` bigint default 0, `total_rewards` bigint default 0, `updated_at` timestamp with time zone default now()
- FK: player_racing_statistics_user_id_fkey: user_id → auth.users(id)


## Live migration history

- `20261201235231` — `secure_district_and_business_rpc`
- `20261201235357` — `pin_internal_search_paths_and_revoke_anon_rpc`
- `20261202001418` — `provision_missing_starter_tools_on_bootstrap`
- `20261202004540` — `admin_panel_complete`
- `20261202004622` — `admin_market_management`
- `20261202004927` — `admin_notifications_in_game_feed`
- `20261202005008` — `admin_global_economy_settings`
- `20261202011115` — `admin_dashboard_snapshot_v2`
- `20261202014003` — `20261202043800_admin_adjust_player_xp`
- `20261202021715` — `admin_dashboard_new_players_24h`
- `20261202080802` — `player_achievements_storage`
- `20261202081319` — `reset_player_game_progress`
- `20261202082951` — `server_achievement_checks_and_rewards`
- `20261202084838` — `server_achievement_showcase_shelf`
- `20261202084914` — `achievement_shelf_requires_earned`
- `20261202102508` — `server_minigame_runs_rewards_and_cooldowns`
- `20261202102530` — `minigame_status_rpc`
- `20261202102924` — `minigame_daily_task_baseline`
- `20261202103314` — `minigame_minimum_session_durations`
- `20261202103350` — `enable_server_minigame_tasks`
- `20261202123034` — `server_random_events_rewards`
- `20261202123121` — `fix_random_event_resolution_and_task_metric`
- `20261202123231` — `include_random_events_in_game_reset`
- `20261202123437` — `set_initial_random_event_delay`
- `20261202123502` — `enable_random_event_task`
- `20261202123628` — `preserve_weather_weighted_random_events`
- `20261202133028` — `secure_profile_avatar_and_frame_unlocks`
- `20261202133202` — `harden_avatar_validation_null_handling`
- `20261202133410` — `persist_profile_cosmetic_unlocks`
- `20261202134311` — `add_server_minigame_achievement_metrics`
- `20261202134440` — `server_night_visit_achievement`
- `20261202134603` — `expand_public_player_statistics`
- `20261202140657` — `add_admin_anticheat_monitoring`
- `20261202141106` — `add_admin_anticheat_monitoring`
- `20261202142350` — `sync_player_display_names_everywhere`
- `20261202155456` — `add_admin_object_builder`
- `20261202170225` — `racing_server_foundation`
- `20261202170310` — `racing_record_accuracy_and_finish_bounds`
- `20261202170626` — `racing_first_spawn_safety`
- `20261202170659` — `racing_pause_resume_sessions`
- `20261202170741` — `racing_abandon_and_pause_window`
- `20261202171228` — `racing_daily_task_progress_rpc`
- `20261202171339` — `public_profile_racing_statistics`
- `20261202174811` — `allow_switching_from_abandoned_minigame`

## Extension inventory

The API lists 78 extensions available in this Postgres build; only these 5 are installed in the project:

- `pgcrypto` (1.3)
- `uuid-ossp` (1.1)
- `supabase_vault` (0.3.2)
- `pg_stat_statements` (1.11)
- `plpgsql` (1.0)

Other available extensions are not installed. They are intentionally not listed here.

 (default 2.6, installed not reported)
- `hypopg` (default 1.4.1, installed not reported)
- `http` (default 1.6, installed not reported)
- `amcheck` (default 1.4, installed not reported)
- `fuzzystrmatch` (default 1.2, installed not reported)
- `postgis` (default 3.3.7, installed not reported)
- `pgaudit` (default 17.1, installed not reported)
- `pg_buffercache` (default 1.5, installed not reported)
- `tcn` (default 1.0, installed not reported)
- `pg_cron` (default 1.6.4, installed not reported)
- `postgis_tiger_geocoder` (default 3.3.7, installed not reported)
- `lo` (default 1.1, installed not reported)
- `pg_trgm` (default 1.6, installed not reported)
- `postgis_raster` (default 3.3.7, installed not reported)
- `cube` (default 1.5, installed not reported)
- `postgis_topology` (default 3.3.7, installed not reported)
- `rum` (default 1.3, installed not reported)
- `pgrouting` (default 3.4.1, installed not reported)
- `hstore` (default 1.8, installed not reported)
- `pg_visibility` (default 1.2, installed not reported)
- `pgjwt` (default 0.2.0, installed not reported)
- `pgcrypto` (default 1.3, installed 1.3)
- `vector` (default 0.8.2, installed not reported)
- `refint` (default 1.0, installed not reported)
- `tsm_system_time` (default 1.0, installed not reported)
- `dict_int` (default 1.0, installed not reported)
- `uuid-ossp` (default 1.1, installed 1.1)
- `sslinfo` (default 1.2, installed not reported)
- `wrappers` (default 0.6.3, installed not reported)
- `supabase_vault` (default 0.3.2, installed 0.3.2)
- `autoinc` (default 1.0, installed not reported)
- `pg_partman` (default 5.3.1, installed not reported)
- `isn` (default 1.2, installed not reported)
- `address_standardizer_data_us` (default 3.3.7, installed not reported)
- `pg_freespacemap` (default 1.2, installed not reported)
- `pg_graphql` (default 1.6.3, installed not reported)
- `plpgsql_check` (default 2.8, installed not reported)
- `intarray` (default 1.5, installed not reported)
- `pg_stat_monitor` (default 2.1, installed not reported)
- `postgis_sfcgal` (default 3.3.7, installed not reported)
- `address_standardizer` (default 3.3.7, installed not reported)
- `index_advisor` (default 0.2.1, installed not reported)
- `pg_hashids` (default 1.3.0-cd0e1b31d52b394a0df64079406a14a4f7387cd6, installed not reported)
- `dblink` (default 1.2, installed not reported)
- `pg_tle` (default 1.4.0, installed not reported)
- `pageinspect` (default 1.12, installed not reported)
- `bloom` (default 1.0, installed not reported)
- `pg_walinspect` (default 1.1, installed not reported)
- `seg` (default 1.4, installed not reported)
- `moddatetime` (default 1.0, installed not reported)
- `pgrowlocks` (default 1.2, installed not reported)
- `pgstattuple` (default 1.5, installed not reported)
- `pg_net` (default 0.20.4, installed not reported)
- `btree_gist` (default 1.7, installed not reported)
- `tsm_system_rows` (default 1.0, installed not reported)
- `pgtap` (default 1.3.3, installed not reported)
- `file_fdw` (default 1.0, installed not reported)
- `postgres_fdw` (default 1.1, installed not reported)
- `ltree` (default 1.3, installed not reported)
- `unaccent` (default 1.1, installed not reported)
- `pgmq` (default 1.5.1, installed not reported)
- `btree_gin` (default 1.3, installed not reported)
- `pgsodium` (default 3.1.8, installed not reported)
- `earthdistance` (default 1.2, installed not reported)
- `citext` (default 1.6, installed not reported)
- `dict_xsyn` (default 1.0, installed not reported)
- `insert_username` (default 1.0, installed not reported)
- `pg_repack` (default 1.5.2, installed not reported)
- `pg_stat_statements` (default 1.11, installed 1.11)
- `intagg` (default 1.1, installed not reported)
- `pg_prewarm` (default 1.2, installed not reported)
- `pgroonga` (default 3.2.5, installed not reported)
- `xml2` (default 1.1, installed not reported)
- `tablefunc` (default 1.0, installed not reported)
- `plpgsql` (default 1.0, installed 1.0)
- `pgroonga_database` (default 3.2.5, installed not reported)
- `pg_jsonschema` (default 0.3.3, installed not reported)
- `pg_surgery` (default 1.0, installed not reported)

## Edge Functions

- `telegram-auth`: ACTIVE, version 4, verify_jwt=false

## Generated TypeScript schema

The generated Supabase client type snapshot is stored at `web/src/database.types.ts`. It is generated from the live public schema and is intended for client typing, not as a substitute for SQL DDL.

## Next safe reconstruction steps

1. Obtain a schema-only `supabase db dump` (the Supabase CLI filters managed schemas and excludes table data by default).
2. Compare that dump with the checked-in migrations and the catalog snapshot above.
3. Rebuild the missing initial/base schema in an isolated PostgreSQL 17 environment.
4. Replay all repository migrations in order and compare resulting schema, policies, triggers, function signatures, ACLs and extension dependencies.
5. Exercise the game and the separate Scriptable admin panel against the isolated environment.
6. Only after all checks pass, prepare a reviewed forward-only migration-history reconciliation plan. No production changes are authorized by this document.
