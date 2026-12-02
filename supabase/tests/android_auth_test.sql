begin;
select plan(15);

insert into auth.users (id, aud, role, email)
values
  ('00000000-0000-0000-0000-00000000a201', 'authenticated', 'authenticated', 'telegram_9201@users.telegram.local'),
  ('00000000-0000-0000-0000-00000000a202', 'authenticated', 'authenticated', 'telegram_9202@users.telegram.local');

insert into public.android_link_codes (code_hash, user_id, created_at, expires_at)
values
  (repeat('a', 64), '00000000-0000-0000-0000-00000000a201', now(), now() + interval '10 minutes'),
  (repeat('b', 64), '00000000-0000-0000-0000-00000000a202', now() - interval '2 minutes', now() - interval '1 minute');

select ok(
  (select relrowsecurity from pg_class where oid = 'public.android_link_codes'::regclass),
  'link codes table has RLS enabled'
);
select ok(
  not has_table_privilege('anon', 'public.android_link_codes', 'SELECT'),
  'anon cannot read link codes'
);
select ok(
  not has_table_privilege('authenticated', 'public.android_link_codes', 'SELECT'),
  'authenticated cannot read link codes'
);
select ok(
  not has_function_privilege('anon', 'public.consume_android_link_code(text)', 'EXECUTE'),
  'anon cannot consume link codes'
);
select ok(
  not has_function_privilege('authenticated', 'public.consume_android_link_code(text)', 'EXECUTE'),
  'authenticated cannot consume link codes'
);
select ok(
  has_function_privilege('service_role', 'public.consume_android_link_code(text)', 'EXECUTE'),
  'service_role can consume link codes'
);
select ok(
  has_table_privilege('service_role', 'public.android_link_codes', 'INSERT'),
  'service_role can create link codes'
);
select is(
  public.consume_android_link_code(repeat('a', 64)),
  '00000000-0000-0000-0000-00000000a201'::uuid,
  'valid code returns the existing player UUID'
);
select is(
  public.consume_android_link_code(repeat('a', 64)),
  null::uuid,
  'a consumed code cannot be reused'
);
select is(
  public.consume_android_link_code(repeat('b', 64)),
  null::uuid,
  'an expired code is rejected'
);


select ok(
  (select relrowsecurity from pg_class where oid = 'public.android_link_attempts'::regclass),
  'attempt rate-limit table has RLS enabled'
);
select ok(
  not has_table_privilege('anon', 'public.android_link_attempts', 'SELECT'),
  'anon cannot read rate-limit records'
);
select ok(
  not has_function_privilege('anon', 'public.consume_android_link_attempt(text)', 'EXECUTE'),
  'anon cannot update rate limits'
);
select ok(
  has_function_privilege('service_role', 'public.consume_android_link_attempt(text)', 'EXECUTE'),
  'service_role can update rate limits'
);
select ok(
  (
    select bool_and(allowed)
    from generate_series(1, 10) as attempt_no
    cross join lateral (
      select public.consume_android_link_attempt(repeat('c', 64)) as allowed
    ) as attempt_result
  ) and not public.consume_android_link_attempt(repeat('c', 64)),
  'only ten attempts are allowed in a ten-minute window'
);

select * from finish();
rollback;
