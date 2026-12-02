# Production schema reconciliation — read-only audit

Дата: 2026-12-02  
Project ref: `orkyrzwtywwxctqdzhjn`  
Repository: `wellbi-creator/rayon-za-rubl`  
Branch: `rustore-android`

## Scope and safety

This report compares the production schema-only dump from GitHub Actions run `46956133560`, the live Supabase migration history, and the checked-in SQL migration files.

No production SQL was executed during this audit. No player rows, balances, Auth identities, secrets, or admin records were exported into the dump. No production migration history was changed. No game code or `admin/RayonAdmin.js` was changed.

## Verified production snapshot

- PostgreSQL: 17.12
- Public tables: 47
- Public tables with RLS enabled: 47
- Columns: 337
- Constraints: 194
- Public indexes: 89 (the schema dump contains the index definitions)
- Custom functions in `public` and `internal`: 95
- RLS policies in the catalog inventory: 42
- Custom public triggers present in the dump: 4
- Production migration-history records: 44
- Installed extensions: 5

The schema dump contains DDL only. It has no `INSERT` or `COPY` statements. It includes the custom `public` and `internal` schema objects, but Supabase's normal schema dump excludes managed `auth` and `storage` schemas, extension schemas, and custom roles. It is not a full-cluster backup and does not include seed/catalog rows.

## Migration-history comparison

- Production history contains 44 records.
- The repository contains 43 SQL files under `supabase/migrations/`.
- Matching only by timestamp is incorrect: many repository timestamps differ from the versions recorded in production.
- Matching by migration name also reveals unresolved discrepancies.

### Production history entries without an exact matching repository migration name

| Production version | Production name |
|---|---|
| `20261201235231` | `secure_district_and_business_rpc` |
| `20261201235357` | `pin_internal_search_paths_and_revoke_anon_rpc` |
| `20261202001418` | `provision_missing_starter_tools_on_bootstrap` |
| `20261202014003` | `20261202043800_admin_adjust_player_xp` |
| `20261202082951` | `server_achievement_checks_and_rewards` |

### Repository files without an exact matching production history name

- `0007_social_profiles.sql`
- `0012_admin_dashboard_rpc_permissions.sql`
- `0014_admin_adjust_player_xp.sql`
- `0017_server_achievement_checks.sql`
- `20261202210000_admin_racing_monitoring.sql`

These name mismatches do not necessarily mean that the feature is missing from production. The schema dump confirms that several corresponding objects are present. For example, the production database has `public.admin_racing_monitoring_snapshot(integer, integer)` and its racing-monitoring indexes even though the corresponding repository migration has no matching production-history record.

### Duplicate production history entry

Production history contains `add_admin_anticheat_monitoring` twice:

- `20261202140657`
- `20261202141106`

Do not delete or rewrite either history record as part of this audit.

## Structural gap

The production dump contains 47 public tables. The current repository migrations explicitly create 12 of them:

- `profile_visits`
- `player_achievements`
- `player_achievement_shelf`
- `player_minigame_runs`
- `player_event_state`
- `player_random_events`
- `admin_object_drafts`
- `racing_tracks`
- `player_racing_sessions`
- `player_racing_results`
- `player_racing_records`
- `player_racing_statistics`

The other 35 tables have no `CREATE TABLE` definition in the checked-in migration set. They include the foundational player/profile tables, catalog tables, economy tables, car-market tables, and admin tables. In particular, `0007_social_profiles.sql` creates `profile_visits` and references `public.profiles`, but no earlier checked-in migration creates `profiles`. This explains why a clean `supabase db reset` fails before later migrations can run.

The existing migrations also modify foundational objects (for example `profiles`, `player_state`, catalog tables, and `player_unlocks`). A correct baseline therefore cannot be guessed from table names alone: it must be tested against the final dump and the full migration sequence.

## Safe recovery strategy — candidate only

1. Preserve this production dump and the read-only catalog inventory as recovery inputs.
2. Build a candidate squashed baseline from the verified schema snapshot in an isolated GitHub Actions runner / local PostgreSQL 17 environment. Do not apply it to production.
3. Keep the 43 historical SQL files in Git history or an archive outside `supabase/migrations/`; do not silently discard their contents.
4. Test that a fresh PostgreSQL 17 / Supabase local stack can apply the candidate baseline from empty state.
5. Export only static game catalog/config rows (such as `cat_*` and `racing_tracks`) into a reviewed development seed file. Never export player tables, profiles, transactions, bans, or Auth rows into seed data.
6. Verify that all 47 tables have RLS enabled, the 42 expected policies exist, custom triggers/functions/grants are present, and the resulting schema matches the production snapshot.
7. Run a read-only remote migration-list / dry-run check to confirm that the candidate baseline version is already represented in production history before considering any future deployment.
8. Only after all checks pass, prepare a separate, explicit plan for ongoing migration management. Any production history repair or SQL mutation requires separate approval and a backup/rollback plan.

## Explicitly prohibited during this recovery

- Do not run `supabase db push` against production.
- Do not run `supabase db reset --linked` against production.
- Do not insert, delete, rename, or repair rows in `supabase_migrations.schema_migrations` during this phase.
- Do not blindly apply `20261202210000_admin_racing_monitoring.sql`; its function and indexes already exist in production.
- Do not change admin roles, `admin_users`, admin RPCs, or `admin/RayonAdmin.js`.
- Do not run a production schema restore from this dump.

## Admin-panel invariant

The Scriptable admin panel remains a separate client of the same Supabase project. The Android/RuStore work must not move it into the game, change its auth/session, alter roles, or replace its RPCs. The reconciliation process must preserve all admin tables, functions, grants, and policies found in the production snapshot.


## Development seed data prepared

A separate `supabase/seed.sql` has been added on `rustore-android`. It was exported with read-only SELECTs from static game-content tables only:

- `cat_properties`: 10 rows
- `cat_tools`: 9 rows
- `cat_works`: 47 rows
- `cat_tasks`: 36 rows
- `cat_cars`: 12 rows
- `cat_business`: 5 rows
- `cat_district`: 9 rows
- `cat_rep_levels`: 12 rows
- `cat_daily`: 10 rows
- `cat_streak_bonus`: 5 rows
- `game_config`: 4 rows
- `racing_tracks`: 6 rows

The seed intentionally excludes all player-owned tables, profiles, balances, transactions, bans, player cars, Auth users, and administrative user records. It uses `ON CONFLICT DO NOTHING` and is intended for local development/reset only.


## First baseline test and migration-version constraint

The first isolated candidate successfully completed all of the following:

- Started a clean Supabase local stack on PostgreSQL 17.
- Applied the schema-only dump as a single baseline migration.
- Applied the catalog-only seed file.
- Rebuilt 47 public tables, 95 custom functions, 42 policies, 4 custom public triggers, and RLS on all 47 tables.
- Matched the production snapshot's object-name sets for those categories.

The production `db push --dry-run` then stopped safely because the candidate folder contained only the baseline version, while production has 43 earlier migration versions recorded. The CLI explicitly reported that remote migration versions were missing locally. No migration was pushed and no production history was changed.

### Revised compatibility approach

The next candidate keeps all 44 exact production migration version/name pairs in the active migration directory:

- 43 earlier versions are represented by comment-only compatibility placeholders. They execute no SQL.
- The latest recorded version, `20261202174811`, contains the verified full schema snapshot.
- The original 43 repository SQL files are retained under `supabase/migrations_archive/legacy-20261202/`.
- The baseline file is named to match the latest production migration version and name.

This allows a clean local reset to replay the no-op historical version markers, then create the current production schema from the snapshot, while preserving the version inventory expected by the remote database. It avoids `migration repair` and avoids any production migration-history mutation.

This revised approach is still a candidate until both the local schema comparison and production `db push --dry-run` succeed. The commit/archive step is gated behind those checks.


## Revised baseline verification — passed

The compatibility candidate passed on GitHub Actions run [46958596961](https://github.com/wellbi-creator/rayon-za-rubl/actions/runs/46958596961):

- Fresh local Supabase stack started successfully on PostgreSQL 17.
- `supabase db reset` completed successfully, including the static catalog seed.
- Rebuilt schema matched the production snapshot for 47 tables, 95 functions, 42 policies, 4 custom public triggers, 47 RLS-enabled tables, 33 explicit index definitions, and 194 constraints.
- Production `supabase db push --dry-run` returned: `Remote database is up to date.`
- No production migration was pushed and no production migration-history row was changed.

The verified baseline and compatibility version markers were committed to `rustore-android` at commit `390898ecb1e34249abc142091904fa4ae931857c`. The active migration directory now has 44 versioned files: 43 comment-only placeholders matching the existing production history, plus the full schema baseline at version `20261202174811`. The original 43 SQL migration files remain preserved in `supabase/migrations_archive/legacy-20261202/`.

The `main` branch has not been merged or changed by this baseline commit. `admin/RayonAdmin.js` is byte-for-byte unchanged between `main` and `rustore-android` (same Git blob SHA). Production game data, Auth records, admin roles, and admin RPCs were not modified.


## Routine CI after baseline recovery — passed

After restoring routine database CI, GitHub Actions run [46960081934, attempt 2](https://github.com/wellbi-creator/rayon-za-rubl/actions/runs/46960081934) completed successfully:

- Web syntax checks: passed.
- Telegram Edge Function type-check: passed.
- `supabase start`: passed.
- `supabase db reset`: passed using the 44 version markers, production baseline, and static seed.
- pgTAP economy tests: **9/9 passed**.

The existing economy test file had three incorrect `throws_ok` expectations: it treated the application error message as the SQLSTATE. The assertions now correctly expect SQLSTATE `P0001` and the respective application error messages (`story_property`, `already_owned`, `already_started`). This was a test-only correction; game RPC implementation was not changed.
