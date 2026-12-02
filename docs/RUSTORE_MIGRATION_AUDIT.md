# Безопасная подготовка к RuStore — аудит GitHub и Supabase

Дата проверки: 2026-12-02

## Границы изменений

Все изменения этого этапа находятся только в ветке `rustore-android`.
Основная ветка `main`, опубликованный GitHub Pages и production Supabase не изменялись.
Файлы `admin/RayonAdmin.js`, админские RPC, роли и таблица `admin_users` в этом этапе не менялись.

## Обязательное условие: админ-панель должна оставаться общей

Админ-панель Scriptable остаётся отдельным инструментом управления и продолжает работать с тем же Supabase-проектом.
Появление Android-клиента не должно:
- переносить админку внутрь приложения;
- менять её URL, способ запуска или Scriptable-окружение;
- заменять или удалять её Supabase-сессию;
- менять роли `owner`, `admin`, `moderator` и таблицу `admin_users`;
- менять или отключать существующие RPC администрирования, античита и гоночного мониторинга.

Telegram и Android — два игровых клиента одного backend. Админка остаётся отдельным административным клиентом того же backend.

## Снимок проекта

- GitHub: `wellbi-creator/rayon-za-rubl`
- Исходная контрольная точка: `274425c6dab4dab758a2bb981f72e8a0d0bb6c84`
- Рабочая ветка: `rustore-android`
- Supabase project ref: `orkyrzwtywwxctqdzhjn`
- Production PostgreSQL: `17.12`
- Таблицы схемы `public`: 47; RLS включён на всех 47.
- История Supabase: 44 записи.
- SQL-файлы в `supabase/migrations`: 43.

## Найденный migration drift

Сверка сделана по имени миграции, а не только по timestamp в имени файла: timestamp файлов в репозитории во многих случаях не совпадает с версией, записанной в Supabase.

### Записи production, для которых не найден соответствующий файл в репозитории

- `secure_district_and_business_rpc` (20261201235231)
- `pin_internal_search_paths_and_revoke_anon_rpc` (20261201235357)
- `provision_missing_starter_tools_on_bootstrap` (20261202001418)
- `20261202043800_admin_adjust_player_xp` (20261202014003)
- `server_achievement_checks_and_rewards` (20261202082951)

### Файлы репозитория, для которых не найдено точное совпадение по имени в production history

- `0007_social_profiles.sql` (`social_profiles`)
- `0012_admin_dashboard_rpc_permissions.sql` (`admin_dashboard_rpc_permissions`)
- `0014_admin_adjust_player_xp.sql` (`admin_adjust_player_xp`)
- `0017_server_achievement_checks.sql` (`server_achievement_checks`)
- `20261202210000_admin_racing_monitoring.sql` (`admin_racing_monitoring`)

### Дополнительные несоответствия

- В production history дважды присутствует имя `add_admin_anticheat_monitoring`: версии `20261202140657` и `20261202141106`.
- Несколько timestamp в именах локальных файлов отличаются от версий в production history.
- В репозитории нет начальной миграции, создающей базовые таблицы профилей и игрового состояния.
- Нет `supabase/seed.sql`.
- Локальный reset на GitHub Actions останавливается на первой миграции `0007_social_profiles.sql`: таблица `public.profiles` ещё не существует.
- При этом в production уже присутствуют игровые таблицы, функции и данные. Это означает, что текущий набор SQL-файлов не является воспроизводимой историей создания production-схемы с нуля.
- RPC `admin_racing_monitoring_snapshot(integer,integer)` и индексы гоночного мониторинга уже существуют в production, хотя соответствующая миграция не отражена в migration history. Не применять её повторно автоматически.

## Почему production migration history не исправлялась

Нельзя безопасно добавлять записи в `supabase_migrations.schema_migrations`, удалять версии, переименовывать файлы или повторно применять SQL только ради совпадения списков. Это может скрыть реальное отличие схемы и привести к повреждению работающей базы при следующем deploy.

Следующий корректный шаг для полной синхронизации:
1. Получить полный schema dump production без пользовательских данных и секретов.
2. Сверить таблицы, типы, индексы, триггеры, функции, grants и RLS с SQL-файлами.
3. Восстановить отсутствующую базовую миграцию в отдельной временной базе.
4. Воспроизвести все изменения по порядку и сравнить результат с production.
5. Только после проверки подготовить согласованную историю миграций.
6. Любые изменения production выполнять отдельным согласованным планом, с резервной копией и проверкой отката.

До этого момента не запускать `supabase db push` и не редактировать production migration history.

## Исправления CI в ветке rustore-android

1. `scripts/check-web.mjs`: исправлен путь с отсутствующего `web/index.html` на корневой `index.html`; проверяются встроенные скрипты без их исполнения.
2. `.github/workflows/ci.yml`: проверка `web/src/api.js` больше не скрывает ошибки через `|| true`; файл проверяется как ES-модуль.
3. `supabase/functions/telegram-auth/index.ts`: WebCrypto получает свежий `ArrayBuffer`, чтобы устранить несовместимость TypeScript-типа `Uint8Array<ArrayBufferLike>` с `BufferSource`. Алгоритм HMAC и проверка Telegram initData не менялись.
4. `supabase/config.toml`: локальная major-версия PostgreSQL выровнена с production (17).

Полный локальный `supabase db reset` временно переведён в ручной opt-in через `workflow_dispatch` и input `run_database_reset`. Это не объявляет миграции исправленными: автоматический reset пока отключён, потому что он заведомо падает на отсутствующей базовой схеме. После восстановления baseline этот job нужно вернуть в обычный CI.

## Проверки и ограничения

После коммитов нужно дождаться нового GitHub Actions run на ветке `rustore-android` и проверить web и edge jobs.
Database job будет skipped при обычном push до восстановления baseline.

## Изменённые файлы

- `.github/workflows/ci.yml`
- `scripts/check-web.mjs`
- `supabase/functions/telegram-auth/index.ts`
- `supabase/config.toml`

Админ-панель и её SQL/RPC в рамках этого этапа не изменялись.
