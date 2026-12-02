-- Server-side validation for profile avatars and avatar frames.
-- Unlock requirements are derived from authoritative player progress, never client flags.
create or replace function public.update_my_profile(
  p_display_name text default null,
  p_bio text default null,
  p_avatar_kind text default null,
  p_avatar_data text default null,
  p_avatar_frame text default null
)
returns void
language plpgsql
security definer
set search_path = public, internal
as $function$
declare
  v_id uuid := internal.me();
  v_kind text := coalesce(p_avatar_kind, 'tg');
  v_data text := p_avatar_data;
  v_done bigint := 0;
  v_talks bigint := 0;
  v_cars bigint := 0;
  v_business bigint := 0;
  v_achievements bigint := 0;
  v_rep integer := 1;
  v_secret boolean := false;
  v_winter boolean := false;
begin
  if v_id is null then
    raise exception 'not_authenticated';
  end if;

  if v_kind not in ('tg', 'sys', 'img') then
    raise exception 'invalid_avatar_kind';
  end if;

  select count(*) into v_done
    from public.player_works
   where user_id = v_id and status = 'done';

  select coalesce(talks, 0) into v_talks
    from public.player_state where user_id = v_id;

  select count(*) into v_cars
    from public.player_cars where owner_id = v_id;

  select count(*) into v_business
    from public.player_business where user_id = v_id;

  select count(*) into v_achievements
    from public.player_achievements where user_id = v_id;

  v_rep := internal.rep_level(v_id);

  select exists (
    select 1 from public.player_achievements
     where user_id = v_id and achievement_id in ('sec1', 'sec2', 'sec3')
  ) into v_secret;

  -- Match the game's winter season (December, January, February).
  v_winter := extract(month from now()) in (12, 1, 2);

  if v_kind = 'tg' then
    v_data := null;
  elsif v_kind = 'sys' then
    if v_data not in ('a1','a2','a3','a4','a5','a6','a7','a8','a9','a10','a11','a12','a13','a14','a15','a16') then
      raise exception 'invalid_avatar';
    end if;

    if (v_data = 'a4' and v_done < 10)
      or (v_data = 'a7' and v_talks < 10)
      or (v_data = 'a9' and v_business < 1)
      or (v_data = 'a10' and v_cars < 1)
      or (v_data = 'a11' and v_cars < 3)
      or (v_data = 'a12' and v_cars < 5)
      or (v_data = 'a13' and v_achievements < 12)
      or (v_data = 'a14' and v_rep < 10)
      or (v_data = 'a15' and not v_secret)
      or (v_data = 'a16' and not v_winter) then
      raise exception 'locked_avatar';
    end if;
  elsif v_kind = 'img' then
    if v_data is null
      or length(v_data) > 900000
      or not (
        left(v_data, 23) = 'data:image/jpeg;base64,'
        or left(v_data, 22) = 'data:image/png;base64,'
        or left(v_data, 23) = 'data:image/webp;base64,'
      ) then
      raise exception 'invalid_avatar_data';
    end if;
  end if;

  if p_avatar_frame is not null then
    if p_avatar_frame not in ('f0','f1','f2','f3','f4','f5','f6','f7') then
      raise exception 'invalid_avatar_frame';
    end if;

    if (p_avatar_frame = 'f3' and v_done < 10)
      or (p_avatar_frame = 'f6' and v_cars < 1)
      or (p_avatar_frame = 'f4' and v_rep < 5)
      or (p_avatar_frame = 'f5' and not v_secret)
      or (p_avatar_frame = 'f7' and not v_winter) then
      raise exception 'locked_frame';
    end if;
  end if;

  update public.profiles
     set display_name = case when p_display_name is null then display_name else left(p_display_name, 16) end,
         bio = case when p_bio is null then bio else left(p_bio, 100) end,
         avatar_kind = v_kind,
         avatar_data = v_data,
         avatar_frame = p_avatar_frame,
         updated_at = now()
   where id = v_id;
end
$function$;

revoke all on function public.update_my_profile(text, text, text, text, text) from public, anon;
grant execute on function public.update_my_profile(text, text, text, text, text) to authenticated;
