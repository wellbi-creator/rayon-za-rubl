-- Persist earned profile avatars/frames so selling a car later does not relock cosmetics.
alter table public.player_unlocks
  drop constraint if exists player_unlocks_kind_check;
alter table public.player_unlocks
  add constraint player_unlocks_kind_check
  check (kind = any (array['item','trophy','title','avatar','frame']::text[]));

create or replace function public.update_my_profile(
  p_display_name text default null,
  p_bio text default null,
  p_avatar_kind text default null,
  p_avatar_data text default null,
  p_avatar_frame text default null
)
returns void language plpgsql security definer
set search_path = public, internal
as $function$
declare
  v_id uuid := internal.me();
  v_kind text;
  v_data text;
  v_done bigint := 0;
  v_talks bigint := 0;
  v_cars bigint := 0;
  v_business bigint := 0;
  v_achievements bigint := 0;
  v_rep integer := 1;
  v_secret boolean := false;
  v_winter boolean := false;
begin
  if v_id is null then raise exception 'not_authenticated'; end if;
  perform internal.lock_player(v_id);

  select coalesce(p_avatar_kind, avatar_kind, 'tg'),
         case when p_avatar_kind is null then avatar_data else p_avatar_data end
    into v_kind, v_data
    from public.profiles where id = v_id;
  if not found then raise exception 'profile_not_found'; end if;
  if v_kind not in ('tg', 'sys', 'img') then raise exception 'invalid_avatar_kind'; end if;

  select count(*) into v_done from public.player_works where user_id = v_id and status = 'done';
  select coalesce((select talks from public.player_state where user_id = v_id), 0) into v_talks;
  select count(*) into v_cars from public.player_cars where owner_id = v_id;
  select count(*) into v_business from public.player_business where user_id = v_id;
  select count(*) into v_achievements from public.player_achievements where user_id = v_id;
  v_rep := internal.rep_level(v_id);
  select exists (select 1 from public.player_achievements where user_id = v_id and achievement_id in ('sec1','sec2','sec3')) into v_secret;
  v_winter := extract(month from now()) in (12, 1, 2);

  -- Store each earned cosmetic once. These records remain valid even if a requirement later changes.
  insert into public.player_unlocks(user_id,kind,ref,source)
  select v_id, x.kind, x.ref, 'profile_progress'
    from (values
      ('avatar','a4',v_done>=10),
      ('avatar','a7',v_talks>=10),
      ('avatar','a9',v_business>=1),
      ('avatar','a10',v_cars>=1),
      ('avatar','a11',v_cars>=3),
      ('avatar','a12',v_cars>=5),
      ('avatar','a13',v_achievements>=12),
      ('avatar','a14',v_rep>=10),
      ('avatar','a15',v_secret),
      ('avatar','a16',v_winter),
      ('frame','f3',v_done>=10),
      ('frame','f6',v_cars>=1),
      ('frame','f4',v_rep>=5),
      ('frame','f5',v_secret),
      ('frame','f7',v_winter)
    ) as x(kind,ref,eligible)
   where x.eligible
     and not exists (
       select 1 from public.player_unlocks pu
        where pu.user_id=v_id and pu.kind=x.kind and pu.ref=x.ref and pu.consumed_at is null
     );

  if v_kind = 'tg' then
    v_data := null;
  elsif v_kind = 'sys' then
    if v_data is null or v_data not in ('a1','a2','a3','a4','a5','a6','a7','a8','a9','a10','a11','a12','a13','a14','a15','a16') then raise exception 'invalid_avatar'; end if;
    if v_data in ('a4','a7','a9','a10','a11','a12','a13','a14','a15','a16')
      and not exists (select 1 from public.player_unlocks where user_id=v_id and kind='avatar' and ref=v_data and consumed_at is null) then
      raise exception 'locked_avatar';
    end if;
  elsif v_kind = 'img' then
    if v_data is null or length(v_data) > 900000
      or not (left(v_data,23) = 'data:image/jpeg;base64,'
        or left(v_data,22) = 'data:image/png;base64,'
        or left(v_data,23) = 'data:image/webp;base64,') then
      raise exception 'invalid_avatar_data';
    end if;
  end if;

  if p_avatar_frame is not null then
    if p_avatar_frame not in ('f0','f1','f2','f3','f4','f5','f6','f7') then raise exception 'invalid_avatar_frame'; end if;
    if p_avatar_frame in ('f3','f4','f5','f6','f7')
      and not exists (select 1 from public.player_unlocks where user_id=v_id and kind='frame' and ref=p_avatar_frame and consumed_at is null) then
      raise exception 'locked_frame';
    end if;
  end if;

  update public.profiles
     set display_name = case when p_display_name is null then display_name else left(p_display_name,16) end,
         bio = case when p_bio is null then bio else left(p_bio,100) end,
         avatar_kind = v_kind, avatar_data = v_data, avatar_frame = p_avatar_frame, updated_at = now()
   where id = v_id;
end
$function$;
revoke all on function public.update_my_profile(text,text,text,text,text) from public, anon;
grant execute on function public.update_my_profile(text,text,text,text,text) to authenticated;
