create extension if not exists pgtap with schema extensions;
begin;
select plan(26);

select ok(
  (select c.relrowsecurity from pg_catalog.pg_class c where c.oid = 'public.jobs'::regclass),
  'RLS is enabled on jobs'
);
select ok(
  (select c.relrowsecurity from pg_catalog.pg_class c where c.oid = 'public.saved_jobs'::regclass),
  'RLS is enabled on saved jobs'
);
select ok(
  (select c.relrowsecurity from pg_catalog.pg_class c where c.oid = 'public.user_roles'::regclass),
  'RLS is enabled on protected roles'
);
select ok(
  not has_table_privilege('anon', 'public.audit_events', 'select'),
  'anonymous clients cannot read the audit log'
);
select ok(
  not has_table_privilege('authenticated', 'public.user_roles', 'insert'),
  'authenticated clients cannot grant roles directly'
);
select ok(
  has_table_privilege('authenticated', 'public.saved_jobs', 'insert'),
  'authenticated clients can submit saved-job rows subject to RLS'
);
select ok(
  has_table_privilege('authenticated', 'public.saved_jobs', 'select'),
  'authenticated clients can read saved-job rows subject to RLS'
);

select is(
  (select status_label from public.derive_job_status(
    'published', 'confirmed', '2026-01-15', '2026-01-15', 'UTC', null,
    '2026-01-15 12:00:00+00'
  )),
  'Apply Open',
  'opening and closing dates are inclusive'
);
select is(
  (select status_color from public.derive_job_status(
    'published', 'confirmed', '2026-01-15', '2026-01-15', 'UTC', null,
    '2026-01-15 12:00:00+00'
  )),
  'gold',
  'open applications use gold'
);
select is(
  (select status_label from public.derive_job_status(
    'published', 'confirmed', '2026-01-16', '2026-01-20', 'UTC', null,
    '2026-01-15 12:00:00+00'
  )),
  'Upcoming',
  'future opening is upcoming'
);
select is(
  (select status_color from public.derive_job_status(
    'published', 'confirmed', '2026-01-16', '2026-01-20', 'UTC', null,
    '2026-01-15 12:00:00+00'
  )),
  'green',
  'upcoming uses green'
);
select is(
  (select status_color from public.derive_job_status(
    'published', 'confirmed', '2026-01-01', '2026-01-14', 'UTC', null,
    '2026-01-15 12:00:00+00'
  )),
  'red',
  'a passed closing date is expired and red'
);
select is(
  (select status_color from public.derive_job_status(
    'published', 'missing', null, null, null, null,
    '2026-01-15 12:00:00+00'
  )),
  'silver',
  'missing dates are uncertain and silver'
);
select is(
  (select status_color from public.derive_job_status(
    'cancelled', 'missing', null, null, null, null,
    '2026-01-15 12:00:00+00'
  )),
  'red',
  'cancellation takes precedence over missing dates'
);
select is(
  (select status_label from public.derive_job_status(
    'expired', 'missing', null, null, null, null,
    '2026-01-15 12:00:00+00'
  )),
  'Expired',
  'explicit expiration takes precedence over missing dates'
);
select ok(
  (select recently_updated and update_badge_color = 'green'
   from public.derive_job_status(
     'published', 'confirmed', '2026-01-01', '2026-01-20', 'UTC',
     '2026-01-20 00:00:00+00', '2026-01-15 12:00:00+00'
   )),
  'a recent update is a separate green badge'
);
select is(
  (select status_label from public.derive_job_status(
    'published', 'confirmed', '2026-01-01', '2026-01-14', 'America/Los_Angeles', null,
    '2026-01-15 00:30:00+00'
  )),
  'Apply Open',
  'closing date follows the application timezone calendar day'
);

insert into public.locations (id, kind, country_code, name, normalized_name)
values ('00000000-0000-0000-0000-000000000201', 'country', 'ZZ', 'Synthetic country', 'synthetic country');
insert into public.locations (id, parent_id, kind, country_code, name, normalized_name)
values
  ('00000000-0000-0000-0000-000000000202', '00000000-0000-0000-0000-000000000201', 'other', 'ZZ', 'Synthetic region A', 'synthetic region a'),
  ('00000000-0000-0000-0000-000000000203', '00000000-0000-0000-0000-000000000202', 'other', 'ZZ', 'Synthetic region B', 'synthetic region b');
select throws_ok(
  $$insert into public.locations (id, parent_id, kind, country_code, name, normalized_name)
    values ('00000000-0000-0000-0000-000000000204', '00000000-0000-0000-0000-000000000201', 'other', 'YY', 'Wrong country', 'wrong country')$$,
  '23514',
  null,
  'location hierarchy prevents cross-country parent links'
);
select throws_ok(
  $$update public.locations
    set parent_id = '00000000-0000-0000-0000-000000000203'
    where id = '00000000-0000-0000-0000-000000000202'$$,
  '23514',
  null,
  'location hierarchy prevents cycles'
);

insert into auth.users (
  id, aud, role, email, encrypted_password, created_at, updated_at
) values
  ('00000000-0000-0000-0000-000000000101', 'authenticated', 'authenticated', 'foundation-a@example.invalid', '', now(), now()),
  ('00000000-0000-0000-0000-000000000102', 'authenticated', 'authenticated', 'foundation-b@example.invalid', '', now(), now());
insert into public.job_requests (user_id, request_text)
values ('00000000-0000-0000-0000-000000000101', 'Synthetic isolated request');
insert into public.user_roles (user_id, role)
values ('00000000-0000-0000-0000-000000000101', 'admin');
insert into public.audit_events (action, entity_type, entity_id, metadata)
values ('test.seed', 'test', 'synthetic', '{"fixture":true}'::jsonb);

set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000101', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000000101","role":"authenticated","aal":"aal1"}',
  true
);
select is(
  (select count(*) from public.job_requests),
  1::bigint,
  'authenticated user reads their own request'
);
select is(
  (select count(*) from public.audit_events),
  0::bigint,
  'admin without AAL2 cannot read the audit log'
);
select set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000000101","role":"authenticated","aal":"aal2"}',
  true
);
select is(
  (select count(*) from public.audit_events),
  3::bigint,
  'admin with AAL2 can read the audit log'
);
select throws_ok(
  $$select public.admin_set_user_role(
    '00000000-0000-0000-0000-000000000101', 'admin', false
  )$$,
  '23514',
  null,
  'the final active administrator cannot be revoked'
);

select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000102', true);
select set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000000102","role":"authenticated","aal":"aal1"}',
  true
);
select is(
  (select count(*) from public.job_requests),
  0::bigint,
  'another authenticated user cannot read that request'
);
select throws_ok(
  $$insert into public.job_requests (user_id, request_text)
    values ('00000000-0000-0000-0000-000000000101', 'Spoofed owner')$$,
  '42501',
  null,
  'a user cannot create a request for a different account'
);
select throws_ok(
  $$select public.admin_set_user_role(
    '00000000-0000-0000-0000-000000000102', 'admin', true
  )$$,
  '42501',
  null,
  'an AAL1 user cannot grant an administrative role'
);

select * from finish();
rollback;
