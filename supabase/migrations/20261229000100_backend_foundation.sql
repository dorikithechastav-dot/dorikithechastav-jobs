-- Version-controlled foundation only; this migration has not been applied.
-- When applied, it creates database objects and a private evidence bucket.
-- It creates no users, jobs, credentials, or provider accounts.

create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions;
create extension if not exists postgis with schema extensions;
create schema if not exists private;
revoke all on schema private from public;
grant usage on schema private to anon, authenticated;

create type public.job_publication_state as enum (
  'draft', 'pending_review', 'published', 'paused',
  'expired', 'cancelled', 'withdrawn', 'archived'
);
create type public.review_decision as enum ('pending', 'verified', 'rejected', 'revoked');
create type public.review_state as enum ('pending', 'approved', 'rejected', 'revoked');
create type public.job_date_review_state as enum ('missing', 'uncertain', 'confirmed');
create type public.location_kind as enum ('country', 'admin1', 'admin2', 'locality', 'postal_area', 'other');
create type public.source_kind as enum ('government_authority', 'official_employer', 'official_partner');
create type public.application_link_state as enum ('pending', 'valid', 'rejected', 'revoked');
create type public.extension_state as enum ('pending', 'approved', 'rejected', 'withdrawn');
create type public.job_change_kind as enum ('content_update', 'cancellation', 'withdrawal');
create type public.job_request_state as enum ('new', 'triaged', 'fulfilled', 'declined', 'closed');
create type public.notification_channel as enum ('in_app', 'email', 'push');
create type public.notification_state as enum ('queued', 'sent', 'failed', 'cancelled');
create type public.sponsorship_state as enum ('pending', 'approved', 'rejected', 'paused', 'ended');
create type public.content_review_state as enum ('pending', 'approved', 'rejected');

create table public.categories (
  slug text primary key check (slug ~ '^[a-z0-9-]+$'),
  label text not null,
  active boolean not null default true,
  sort_order smallint not null default 0
);

create table public.locations (
  id uuid primary key default gen_random_uuid(),
  parent_id uuid references public.locations(id) on delete restrict,
  kind public.location_kind not null,
  country_code char(2) not null check (country_code ~ '^[A-Z]{2}$'),
  region_code text,
  name text not null check (length(btrim(name)) between 1 and 160),
  normalized_name text not null check (length(btrim(normalized_name)) between 1 and 160),
  timezone_name text,
  centroid extensions.geography(Point, 4326),
  active boolean not null default true,
  created_at timestamptz not null default now(),
  constraint country_location_has_no_parent check (kind <> 'country' or parent_id is null),
  constraint non_country_location_has_parent check (kind = 'country' or parent_id is not null)
);
create unique index locations_parent_name_kind_uq
  on public.locations (coalesce(parent_id, '00000000-0000-0000-0000-000000000000'::uuid), country_code, kind, normalized_name);
create index locations_parent_active_idx on public.locations (parent_id, active, normalized_name);
create index locations_centroid_gix on public.locations using gist (centroid);

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text check (display_name is null or length(display_name) <= 120),
  preferred_locale text not null default 'en' check (preferred_locale ~ '^[a-z]{2,3}([_-][A-Za-z0-9]{2,8})*$'),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Only moderator/admin are elevated roles. Employer access is scoped per organization.
create table public.user_roles (
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null check (role in ('moderator', 'admin')),
  granted_by uuid references auth.users(id) on delete set null,
  granted_at timestamptz not null default now(),
  revoked_at timestamptz,
  primary key (user_id, role, granted_at),
  check (revoked_at is null or revoked_at >= granted_at)
);
create unique index user_roles_one_active_role_uq on public.user_roles(user_id, role) where revoked_at is null;

create table public.organizations (
  id uuid primary key default gen_random_uuid(),
  display_name text not null check (length(btrim(display_name)) between 1 and 200),
  public_website text check (public_website is null or public_website ~ '^https://'),
  country_code char(2) check (country_code is null or country_code ~ '^[A-Z]{2}$'),
  created_by uuid not null references auth.users(id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.organization_members (
  organization_id uuid not null references public.organizations(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  member_role text not null check (member_role in ('owner', 'editor')),
  added_at timestamptz not null default now(),
  revoked_at timestamptz,
  primary key (organization_id, user_id),
  check (revoked_at is null or revoked_at >= added_at)
);

create table public.source_registry (
  id uuid primary key default gen_random_uuid(),
  source_kind public.source_kind not null,
  publisher_name text not null check (length(btrim(publisher_name)) between 1 and 200),
  canonical_host text not null check (canonical_host = lower(canonical_host) and canonical_host ~ '^[a-z0-9.-]+$'),
  country_code char(2) check (country_code is null or country_code ~ '^[A-Z]{2}$'),
  official_homepage text not null check (official_homepage ~ '^https://'),
  state public.review_state not null default 'pending',
  reviewed_by uuid references auth.users(id) on delete restrict,
  reviewed_at timestamptz,
  valid_until timestamptz,
  created_at timestamptz not null default now(),
  constraint source_review_has_reviewer check (state not in ('approved', 'rejected', 'revoked') or (reviewed_by is not null and reviewed_at is not null))
);
create unique index source_registry_host_active_uq on public.source_registry(canonical_host) where state = 'approved';

create table public.employer_verification_events (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete restrict,
  submitted_by uuid not null references auth.users(id) on delete restrict,
  submission_event_id uuid references public.employer_verification_events(id) on delete restrict,
  decision public.review_decision not null,
  evidence_object_key text,
  reviewer_id uuid references auth.users(id) on delete restrict,
  decision_reason text check (decision_reason is null or length(decision_reason) <= 2000),
  valid_until timestamptz,
  created_at timestamptz not null default pg_catalog.clock_timestamp(),
  constraint employer_review_metadata check (
    (decision = 'pending' and reviewer_id is null and submission_event_id is null)
    or (decision <> 'pending' and reviewer_id is not null and submission_event_id is not null)
  )
);
create index employer_verifications_latest_idx on public.employer_verification_events(organization_id, created_at desc, id desc);
create unique index employer_verification_submission_review_once_uq
  on public.employer_verification_events(submission_event_id)
  where submission_event_id is not null;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'employer-verification-evidence',
  'employer-verification-evidence',
  false,
  10485760,
  array['application/pdf', 'image/jpeg', 'image/png']
)
on conflict (id) do update
set public = false,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

create table public.qualification_frameworks (
  id uuid primary key default gen_random_uuid(),
  framework_code text not null unique check (framework_code ~ '^[a-z0-9._-]+$'),
  name text not null,
  jurisdiction_code text not null,
  source_registry_id uuid references public.source_registry(id) on delete restrict,
  reference_only boolean not null default false,
  active boolean not null default true,
  created_at timestamptz not null default now()
);

create table public.qualification_levels (
  id uuid primary key default gen_random_uuid(),
  framework_id uuid not null references public.qualification_frameworks(id) on delete restrict,
  level_code text not null check (level_code ~ '^[a-z0-9._-]+$'),
  label text not null,
  display_order smallint not null,
  active boolean not null default true,
  unique (framework_id, level_code),
  unique (framework_id, display_order)
);

create table public.qualification_equivalencies (
  id uuid primary key default gen_random_uuid(),
  from_level_id uuid not null references public.qualification_levels(id) on delete restrict,
  to_level_id uuid not null references public.qualification_levels(id) on delete restrict,
  source_registry_id uuid references public.source_registry(id) on delete restrict,
  source_reference text check (source_reference is null or source_reference ~ '^https://'),
  state public.content_review_state not null default 'pending',
  reviewer_id uuid references auth.users(id) on delete restrict,
  reviewed_at timestamptz,
  note text check (note is null or length(note) <= 2000),
  created_at timestamptz not null default now(),
  constraint equivalency_is_directional check (from_level_id <> to_level_id),
  constraint approved_equivalency_has_provenance check (state <> 'approved' or (source_registry_id is not null and source_reference is not null and reviewer_id is not null and reviewed_at is not null))
);
create unique index qualification_equivalency_pair_uq on public.qualification_equivalencies(from_level_id, to_level_id, source_registry_id);

create table public.jobs (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete restrict,
  slug text not null unique check (slug ~ '^[a-z0-9-]+$'),
  title text not null check (length(btrim(title)) between 1 and 240),
  summary text check (summary is null or length(summary) <= 800),
  description text not null check (length(description) between 1 and 50000),
  location_id uuid references public.locations(id) on delete restrict,
  work_mode text not null default 'on_site' check (work_mode in ('on_site', 'hybrid', 'remote', 'unspecified')),
  employment_type text check (employment_type is null or employment_type in ('full_time', 'part_time', 'contract', 'temporary', 'internship', 'apprenticeship', 'unspecified')),
  publication_state public.job_publication_state not null default 'draft',
  date_review_state public.job_date_review_state not null default 'missing',
  application_open_date date,
  application_close_date date,
  application_timezone text,
  updated_highlight_until timestamptz,
  created_by uuid not null references auth.users(id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint application_date_order check (application_open_date is null or application_close_date is null or application_close_date >= application_open_date),
  constraint confirmed_dates_are_complete check (
    date_review_state <> 'confirmed'
    or (application_open_date is not null and application_close_date is not null and application_timezone is not null)
  ),
  constraint highlight_has_dates check (updated_highlight_until is null or date_review_state = 'confirmed')
);
create index jobs_publication_dates_idx on public.jobs(publication_state, application_close_date);
create index jobs_location_idx on public.jobs(location_id, publication_state);
create index jobs_org_idx on public.jobs(organization_id, created_at desc);
create index jobs_search_idx on public.jobs using gin (
  to_tsvector('simple', coalesce(title, '') || ' ' || coalesce(summary, '') || ' ' || coalesce(description, ''))
);

create table public.saved_jobs (
  user_id uuid not null references auth.users(id) on delete cascade,
  job_id uuid not null references public.jobs(id) on delete cascade,
  saved_at timestamptz not null default now(),
  primary key (user_id, job_id)
);
create index saved_jobs_job_idx on public.saved_jobs(job_id, saved_at desc);

create table public.job_categories (
  job_id uuid not null references public.jobs(id) on delete cascade,
  category_slug text not null references public.categories(slug) on delete restrict,
  primary key (job_id, category_slug)
);
create index job_categories_category_idx on public.job_categories(category_slug, job_id);

create table public.job_sources (
  id uuid primary key default gen_random_uuid(),
  job_id uuid not null references public.jobs(id) on delete cascade,
  source_registry_id uuid references public.source_registry(id) on delete restrict,
  submitted_url text not null check (submitted_url ~ '^https://' and submitted_url !~ '^https://[^/]*@'),
  source_published_at timestamptz,
  checked_at timestamptz,
  content_digest text check (content_digest is null or content_digest ~ '^[a-f0-9]{64}$'),
  submitted_by uuid not null references auth.users(id) on delete restrict,
  created_at timestamptz not null default now(),
  unique (job_id, id)
);
create index job_sources_job_idx on public.job_sources(job_id, created_at desc);

create table public.job_verification_events (
  id uuid primary key default gen_random_uuid(),
  job_id uuid not null references public.jobs(id) on delete restrict,
  job_source_id uuid not null references public.job_sources(id) on delete restrict,
  decision public.review_decision not null check (decision <> 'pending'),
  reviewer_id uuid not null references auth.users(id) on delete restrict,
  decision_reason text check (decision_reason is null or length(decision_reason) <= 2000),
  valid_until timestamptz,
  created_at timestamptz not null default pg_catalog.clock_timestamp(),
  constraint job_source_belongs_to_job foreign key (job_id, job_source_id)
    references public.job_sources(job_id, id) deferrable initially immediate
);
create index job_verifications_latest_idx on public.job_verification_events(job_id, created_at desc, id desc);

create table public.job_application_links (
  id uuid primary key default gen_random_uuid(),
  job_id uuid not null references public.jobs(id) on delete restrict,
  source_registry_id uuid references public.source_registry(id) on delete restrict,
  application_url text not null check (application_url ~ '^https://' and application_url !~ '^https://[^/]*@'),
  state public.application_link_state not null default 'pending',
  submitted_by uuid not null references auth.users(id) on delete restrict,
  reviewed_by uuid references auth.users(id) on delete restrict,
  reviewed_at timestamptz,
  valid_until timestamptz,
  created_at timestamptz not null default now(),
  constraint validated_link_has_reviewer check (state not in ('valid', 'rejected', 'revoked') or (reviewed_by is not null and reviewed_at is not null))
);
create index job_application_links_job_idx on public.job_application_links(job_id, state, valid_until);

create table public.job_date_extensions (
  id uuid primary key default gen_random_uuid(),
  job_id uuid not null references public.jobs(id) on delete restrict,
  requested_close_date date not null,
  source_registry_id uuid references public.source_registry(id) on delete restrict,
  source_reference text not null check (source_reference ~ '^https://'),
  reason text not null check (length(btrim(reason)) between 1 and 2000),
  state public.extension_state not null default 'pending',
  requested_by uuid not null references auth.users(id) on delete restrict,
  previous_close_date date,
  reviewer_id uuid references auth.users(id) on delete restrict,
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  constraint extension_review_metadata check (state not in ('approved', 'rejected') or (reviewer_id is not null and reviewed_at is not null)),
  constraint approved_extension_has_previous_date check (state <> 'approved' or previous_close_date is not null)
);
create index job_date_extensions_pending_idx on public.job_date_extensions(state, created_at);

create table public.job_change_requests (
  id uuid primary key default gen_random_uuid(),
  job_id uuid not null references public.jobs(id) on delete restrict,
  change_kind public.job_change_kind not null,
  requested_by uuid not null references auth.users(id) on delete restrict,
  source_registry_id uuid references public.source_registry(id) on delete restrict,
  source_reference text check (source_reference is null or source_reference ~ '^https://'),
  reason text not null check (length(btrim(reason)) between 1 and 2000),
  state public.extension_state not null default 'pending',
  reviewed_by uuid references auth.users(id) on delete restrict,
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  constraint approved_change_has_provenance check (
    state <> 'approved'
    or (source_registry_id is not null and source_reference is not null and reviewed_by is not null and reviewed_at is not null)
  )
);

create table public.job_qualification_requirements (
  id uuid primary key default gen_random_uuid(),
  job_id uuid not null references public.jobs(id) on delete cascade,
  qualification_level_id uuid references public.qualification_levels(id) on delete restrict,
  requirement_text text not null check (length(btrim(requirement_text)) between 1 and 3000),
  source_reference text check (source_reference is null or source_reference ~ '^https://'),
  source_registry_id uuid references public.source_registry(id) on delete restrict,
  state public.content_review_state not null default 'pending',
  reviewed_by uuid references auth.users(id) on delete restrict,
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  constraint approved_requirement_has_provenance check (state <> 'approved' or (source_reference is not null and source_registry_id is not null and reviewed_by is not null and reviewed_at is not null))
);
create index job_qualification_requirements_job_idx on public.job_qualification_requirements(job_id, state);

create table public.job_requests (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  category_slug text references public.categories(slug) on delete set null,
  location_id uuid references public.locations(id) on delete set null,
  request_text text not null check (length(btrim(request_text)) between 1 and 2000),
  state public.job_request_state not null default 'new',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index job_requests_owner_idx on public.job_requests(user_id, created_at desc);

create table public.official_notifications (
  id uuid primary key default gen_random_uuid(),
  source_registry_id uuid not null references public.source_registry(id) on delete restrict,
  source_reference text not null check (source_reference ~ '^https://' and source_reference !~ '^https://[^/]*@'),
  locale text not null default 'en' check (locale ~ '^[a-z]{2,3}([_-][A-Za-z0-9]{2,8})*$'),
  title text not null check (length(btrim(title)) between 1 and 240),
  body text not null check (length(btrim(body)) between 1 and 10000),
  state public.content_review_state not null default 'pending',
  published_at timestamptz,
  expires_at timestamptz,
  reviewed_by uuid references auth.users(id) on delete restrict,
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  constraint published_notification_has_review check (state <> 'approved' or (reviewed_by is not null and reviewed_at is not null and published_at is not null))
);
create index official_notifications_live_idx on public.official_notifications(published_at desc, expires_at) where state = 'approved';

create table public.notification_preferences (
  user_id uuid primary key references auth.users(id) on delete cascade,
  in_app_enabled boolean not null default true,
  email_enabled boolean not null default false,
  push_enabled boolean not null default false,
  locale text not null default 'en' check (locale ~ '^[a-z]{2,3}([_-][A-Za-z0-9]{2,8})*$'),
  updated_at timestamptz not null default now()
);

create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  channel public.notification_channel not null default 'in_app',
  title text not null check (length(title) <= 240),
  body text not null check (length(body) <= 5000),
  job_id uuid references public.jobs(id) on delete set null,
  official_notification_id uuid references public.official_notifications(id) on delete set null,
  read_at timestamptz,
  created_at timestamptz not null default now()
);
create index notifications_user_unread_idx on public.notifications(user_id, created_at desc) where read_at is null;

create table public.notification_outbox (
  id uuid primary key default gen_random_uuid(),
  notification_id uuid not null references public.notifications(id) on delete cascade,
  idempotency_key text not null unique,
  state public.notification_state not null default 'queued',
  attempt_count smallint not null default 0 check (attempt_count between 0 and 20),
  next_attempt_at timestamptz not null default now(),
  last_error_code text check (last_error_code is null or length(last_error_code) <= 80),
  created_at timestamptz not null default now(),
  delivered_at timestamptz
);
create index notification_outbox_due_idx on public.notification_outbox(next_attempt_at) where state in ('queued', 'failed');

create table public.sponsorships (
  id uuid primary key default gen_random_uuid(),
  job_id uuid not null references public.jobs(id) on delete restrict,
  organization_id uuid not null references public.organizations(id) on delete restrict,
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  state public.sponsorship_state not null default 'pending',
  reviewed_by uuid references auth.users(id) on delete restrict,
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  constraint sponsorship_date_order check (ends_at > starts_at),
  constraint sponsorship_review_has_reviewer check (state not in ('approved', 'rejected') or (reviewed_by is not null and reviewed_at is not null))
);
create index sponsorships_live_idx on public.sponsorships(starts_at, ends_at) where state = 'approved';

create table public.job_translations (
  id uuid primary key default gen_random_uuid(),
  job_id uuid not null references public.jobs(id) on delete cascade,
  locale text not null check (locale ~ '^[a-z]{2,3}([_-][A-Za-z0-9]{2,8})*$'),
  title text not null check (length(btrim(title)) between 1 and 240),
  summary text check (summary is null or length(summary) <= 800),
  description text not null check (length(description) between 1 and 50000),
  state public.content_review_state not null default 'pending',
  reviewer_id uuid references auth.users(id) on delete restrict,
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  unique (job_id, locale),
  constraint approved_translation_has_review check (state <> 'approved' or (reviewer_id is not null and reviewed_at is not null))
);

create table public.audit_events (
  id bigint generated always as identity primary key,
  actor_id uuid references auth.users(id) on delete set null,
  action text not null check (action ~ '^[a-z][a-z0-9_.-]{1,80}$'),
  entity_type text not null check (entity_type ~ '^[a-z][a-z0-9_.-]{1,80}$'),
  entity_id text not null check (length(entity_id) <= 120),
  metadata jsonb not null default '{}'::jsonb check (jsonb_typeof(metadata) = 'object'),
  created_at timestamptz not null default now()
);
create index audit_events_entity_idx on public.audit_events(entity_type, entity_id, created_at desc);

create or replace function private.touch_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := pg_catalog.clock_timestamp();
  return new;
end;
$$;

create or replace function private.handle_new_auth_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id) values (new.id) on conflict (id) do nothing;
  insert into public.notification_preferences (user_id)
  values (new.id)
  on conflict (user_id) do nothing;
  return new;
end;
$$;
alter function private.handle_new_auth_user() owner to postgres;
drop trigger if exists on_auth_user_created_profile on auth.users;
create trigger on_auth_user_created_profile
  after insert on auth.users
  for each row execute function private.handle_new_auth_user();

create or replace function private.has_current_user_role(p_role text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select auth.uid() is not null and exists (
    select 1 from public.user_roles r
    where r.user_id = auth.uid() and r.role = p_role and r.revoked_at is null
  );
$$;
alter function private.has_current_user_role(text) owner to postgres;

create or replace function private.is_privileged_session(p_role text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select (auth.jwt() ->> 'aal') = 'aal2' and private.has_current_user_role(p_role);
$$;
alter function private.is_privileged_session(text) owner to postgres;

create or replace function private.is_org_member(p_organization_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select auth.uid() is not null and exists (
    select 1 from public.organization_members m
    where m.organization_id = p_organization_id
      and m.user_id = auth.uid()
      and m.revoked_at is null
  );
$$;
alter function private.is_org_member(uuid) owner to postgres;

create or replace function private.source_url_matches_registry(p_source_registry_id uuid, p_url text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.source_registry sr
    where sr.id = p_source_registry_id
      and sr.state = 'approved'
      and (sr.valid_until is null or sr.valid_until > pg_catalog.statement_timestamp())
      and (
        lower(substring(p_url from '^https://([^/:?#]+)')) = sr.canonical_host
        or lower(substring(p_url from '^https://([^/:?#]+)')) like '%.' || sr.canonical_host
      )
  );
$$;
alter function private.source_url_matches_registry(uuid, text) owner to postgres;

create or replace function private.current_job_source_is_approved(p_job_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.job_verification_events e
    join public.job_sources js on js.id = e.job_source_id and js.job_id = e.job_id
    join public.source_registry sr on sr.id = js.source_registry_id
    where e.job_id = p_job_id
      and e.decision = 'verified'
      and (e.valid_until is null or e.valid_until > pg_catalog.statement_timestamp())
      and sr.state = 'approved'
      and (sr.valid_until is null or sr.valid_until > pg_catalog.statement_timestamp())
      and private.source_url_matches_registry(js.source_registry_id, js.submitted_url)
      and e.id = (
        select latest.id from public.job_verification_events latest
        where latest.job_id = p_job_id
        order by latest.created_at desc, latest.id desc
        limit 1
      )
  );
$$;
alter function private.current_job_source_is_approved(uuid) owner to postgres;

create or replace function private.public_job_provenance(p_job_id uuid)
returns table (
  source_registry_id uuid,
  publisher_name text,
  canonical_host text,
  checked_at timestamptz
)
language sql
stable
security definer
set search_path = ''
as $$
  select sr.id, sr.publisher_name, sr.canonical_host, js.checked_at
  from public.job_verification_events e
  join public.job_sources js on js.id = e.job_source_id and js.job_id = e.job_id
  join public.source_registry sr on sr.id = js.source_registry_id
  where e.job_id = p_job_id
    and e.decision = 'verified'
    and private.current_job_source_is_approved(p_job_id)
  order by e.created_at desc, e.id desc
  limit 1;
$$;
alter function private.public_job_provenance(uuid) owner to postgres;

create or replace function private.job_is_public(p_job_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.jobs j
    where j.id = p_job_id
      and j.publication_state in ('published', 'expired', 'cancelled', 'withdrawn')
      and private.current_job_source_is_approved(j.id)
  );
$$;
alter function private.job_is_public(uuid) owner to postgres;

create or replace function private.organization_is_public(p_organization_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.jobs j
    where j.organization_id = p_organization_id and private.job_is_public(j.id)
  );
$$;
alter function private.organization_is_public(uuid) owner to postgres;

create or replace function private.source_is_currently_approved(p_source_registry_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.source_registry s
    where s.id = p_source_registry_id and s.state = 'approved'
      and (s.valid_until is null or s.valid_until > pg_catalog.statement_timestamp())
  );
$$;
alter function private.source_is_currently_approved(uuid) owner to postgres;

create or replace function private.audit_job_change()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_old jsonb;
  v_new jsonb := pg_catalog.to_jsonb(new);
  v_old_state text;
  v_new_state text;
  v_changed_fields text[];
begin
  if tg_op = 'UPDATE' then
    v_old := pg_catalog.to_jsonb(old);
    v_old_state := old.publication_state::text;
    select coalesce(pg_catalog.array_agg(field.key order by field.key), array[]::text[])
    into v_changed_fields
    from pg_catalog.jsonb_each(v_new) as field(key, value)
    where v_old -> field.key is distinct from field.value;
    if cardinality(v_changed_fields) = 0 then return new; end if;
  else
    select coalesce(pg_catalog.array_agg(field.key order by field.key), array[]::text[])
    into v_changed_fields
    from pg_catalog.jsonb_object_keys(v_new) as field(key);
  end if;
  v_new_state := new.publication_state::text;
  insert into public.audit_events (actor_id, action, entity_type, entity_id, metadata)
  values (
    auth.uid(),
    case
      when tg_op = 'INSERT' then 'job.created'
      when v_old_state is distinct from v_new_state then 'job.publication_state_changed'
      else 'job.updated'
    end,
    'job',
    new.id::text,
    pg_catalog.jsonb_build_object(
      'old_state', v_old_state,
      'new_state', v_new_state,
      'changed_fields', v_changed_fields
    )
  );
  return new;
end;
$$;
alter function private.audit_job_change() owner to postgres;
create trigger jobs_audit_publication_state
  after insert on public.jobs
  for each row execute function private.audit_job_change();
create trigger jobs_audit_update
  after update on public.jobs
  for each row execute function private.audit_job_change();

create or replace function private.audit_review_change()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_old jsonb;
  v_new jsonb := pg_catalog.to_jsonb(new);
  v_state_key text;
  v_old_state text;
  v_new_state text;
  v_entity_id text;
  v_actor uuid;
  v_changed_fields text[];
begin
  v_state_key := case
    when tg_table_name in ('employer_verification_events', 'job_verification_events') then 'decision'
    else 'state'
  end;
  if tg_op = 'UPDATE' then
    v_old := pg_catalog.to_jsonb(old);
    v_old_state := v_old ->> v_state_key;
    select coalesce(pg_catalog.array_agg(field.key order by field.key), array[]::text[])
    into v_changed_fields
    from pg_catalog.jsonb_each(v_new) as field(key, value)
    where v_old -> field.key is distinct from field.value;
    if cardinality(v_changed_fields) = 0 then return new; end if;
  else
    select coalesce(pg_catalog.array_agg(field.key order by field.key), array[]::text[])
    into v_changed_fields
    from pg_catalog.jsonb_object_keys(v_new) as field(key);
  end if;
  v_new_state := v_new ->> v_state_key;
  v_entity_id := coalesce(v_new ->> 'id', v_new ->> 'job_id', v_new ->> 'organization_id');
  if v_entity_id is null and v_new ? 'user_id' then
    v_entity_id := coalesce(v_new ->> 'organization_id', 'user') || ':' || (v_new ->> 'user_id');
  end if;
  v_actor := coalesce(
    auth.uid(),
    nullif(v_new ->> 'reviewer_id', '')::uuid,
    nullif(v_new ->> 'reviewed_by', '')::uuid
  );
  insert into public.audit_events (actor_id, action, entity_type, entity_id, metadata)
  values (
    v_actor,
    tg_table_name || case
      when tg_op = 'INSERT' then '.created'
      when v_old_state is distinct from v_new_state then '.state_changed'
      else '.updated'
    end,
    tg_table_name,
    coalesce(v_entity_id, 'unknown'),
    pg_catalog.jsonb_build_object(
      'old_state', v_old_state,
      'new_state', v_new_state,
      'changed_fields', v_changed_fields
    )
  );
  return new;
end;
$$;
alter function private.audit_review_change() owner to postgres;

create trigger source_registry_audit_review after insert or update on public.source_registry
  for each row execute function private.audit_review_change();
create trigger employer_verification_audit_review after insert or update on public.employer_verification_events
  for each row execute function private.audit_review_change();
create trigger job_verification_audit_review after insert or update on public.job_verification_events
  for each row execute function private.audit_review_change();
create trigger qualification_equivalencies_audit_review after insert or update on public.qualification_equivalencies
  for each row execute function private.audit_review_change();
create trigger application_links_audit_review after insert or update on public.job_application_links
  for each row execute function private.audit_review_change();
create trigger date_extensions_audit_review after insert or update on public.job_date_extensions
  for each row execute function private.audit_review_change();
create trigger job_change_requests_audit_review after insert or update on public.job_change_requests
  for each row execute function private.audit_review_change();
create trigger qualification_requirements_audit_review after insert or update on public.job_qualification_requirements
  for each row execute function private.audit_review_change();
create trigger official_notifications_audit_review after insert or update on public.official_notifications
  for each row execute function private.audit_review_change();
create trigger sponsorships_audit_review after insert or update on public.sponsorships
  for each row execute function private.audit_review_change();
create trigger job_translations_audit_review after insert or update on public.job_translations
  for each row execute function private.audit_review_change();
create trigger organizations_audit_change after insert or update on public.organizations
  for each row execute function private.audit_review_change();
create trigger organization_members_audit_change after insert or update on public.organization_members
  for each row execute function private.audit_review_change();
create trigger job_sources_audit_change after insert or update on public.job_sources
  for each row execute function private.audit_review_change();
create trigger job_categories_audit_change after insert or update on public.job_categories
  for each row execute function private.audit_review_change();
create trigger job_requests_audit_change after insert or update on public.job_requests
  for each row execute function private.audit_review_change();

create or replace function private.audit_role_change()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.audit_events (actor_id, action, entity_type, entity_id, metadata)
  values (
    auth.uid(),
    'user_role.changed',
    'user_role',
    new.user_id::text || ':' || new.role,
    pg_catalog.jsonb_build_object('role', new.role, 'active', new.revoked_at is null)
  );
  return new;
end;
$$;
alter function private.audit_role_change() owner to postgres;
create trigger user_roles_audit_change after insert or update on public.user_roles
  for each row execute function private.audit_role_change();

create or replace function private.reject_append_only_mutation()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  raise exception 'append-only record cannot be changed' using errcode = '55000';
end;
$$;

create trigger job_verification_events_append_only before update or delete on public.job_verification_events
  for each row execute function private.reject_append_only_mutation();
create trigger employer_verification_events_append_only before update or delete on public.employer_verification_events
  for each row execute function private.reject_append_only_mutation();
create trigger audit_events_append_only before update or delete on public.audit_events
  for each row execute function private.reject_append_only_mutation();

create or replace function private.validate_application_timezone()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.date_review_state = 'confirmed' and not exists (
    select 1 from pg_catalog.pg_timezone_names z where z.name = new.application_timezone
  ) then
    raise exception 'confirmed application dates require a valid IANA timezone' using errcode = '23514';
  end if;
  return new;
end;
$$;
create trigger jobs_validate_application_timezone_insert
  before insert on public.jobs
  for each row execute function private.validate_application_timezone();
create trigger jobs_validate_application_timezone_update
  before update of date_review_state, application_timezone on public.jobs
  for each row execute function private.validate_application_timezone();

create or replace function private.validate_location_hierarchy()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_parent_kind public.location_kind;
  v_parent_country char(2);
begin
  if new.timezone_name is not null and not exists (
    select 1 from pg_catalog.pg_timezone_names z where z.name = new.timezone_name
  ) then
    raise exception 'location timezone must be a valid IANA timezone' using errcode = '23514';
  end if;
  if new.kind = 'country' then
    return new;
  end if;
  select parent.kind, parent.country_code
  into v_parent_kind, v_parent_country
  from public.locations parent
  where parent.id = new.parent_id;
  if not found or new.parent_id = new.id then
    raise exception 'location parent is invalid' using errcode = '23514';
  end if;
  if v_parent_country <> new.country_code then
    raise exception 'child and parent locations must use the same country code' using errcode = '23514';
  end if;
  if (new.kind = 'admin1' and v_parent_kind <> 'country')
    or (new.kind = 'admin2' and v_parent_kind <> 'admin1')
    or (new.kind = 'locality' and v_parent_kind not in ('country', 'admin1', 'admin2'))
    or (new.kind = 'postal_area' and v_parent_kind not in ('country', 'admin1', 'admin2', 'locality')) then
    raise exception 'location parent kind is incompatible with child kind' using errcode = '23514';
  end if;
  if tg_op = 'UPDATE' then
    if exists (
      with recursive ancestors(id, parent_id) as (
        select p.id, p.parent_id from public.locations p where p.id = new.parent_id
        union all
        select p.id, p.parent_id
        from public.locations p
        join ancestors a on p.id = a.parent_id
      )
      select 1 from ancestors where id = new.id
    ) then
      raise exception 'location hierarchy cannot contain a cycle' using errcode = '23514';
    end if;
  end if;
  return new;
end;
$$;
create trigger locations_validate_hierarchy_insert
  before insert on public.locations
  for each row execute function private.validate_location_hierarchy();
create trigger locations_validate_hierarchy_update
  before update of parent_id, kind, country_code, timezone_name on public.locations
  for each row execute function private.validate_location_hierarchy();

create or replace function public.derive_job_status(
  p_publication_state public.job_publication_state,
  p_date_review_state public.job_date_review_state,
  p_open_date date,
  p_close_date date,
  p_timezone text,
  p_updated_highlight_until timestamptz,
  p_as_of timestamptz default pg_catalog.statement_timestamp()
)
returns table (
  status_label text,
  status_color text,
  recently_updated boolean,
  update_badge_color text
)
language plpgsql
stable
set search_path = ''
as $$
declare
  v_today date;
  v_recent boolean := false;
begin
  if p_publication_state in ('cancelled', 'withdrawn') then
    return query select initcap(p_publication_state::text), 'red', false, null::text;
    return;
  end if;
  if p_publication_state = 'expired' then
    return query select 'Expired', 'red', false, null::text;
    return;
  end if;
  if p_publication_state <> 'published' then
    return query select 'Not Open', 'silver', false, null::text;
    return;
  end if;
  if p_date_review_state <> 'confirmed'
     or p_open_date is null or p_close_date is null
     or p_timezone is null
     or not exists (select 1 from pg_catalog.pg_timezone_names z where z.name = p_timezone)
     or p_close_date < p_open_date then
    return query select 'Dates Uncertain', 'silver', false, null::text;
    return;
  end if;

  v_today := (p_as_of at time zone p_timezone)::date;
  if p_close_date < v_today then
    return query select 'Expired', 'red', false, null::text;
    return;
  end if;

  v_recent := p_updated_highlight_until is not null and p_updated_highlight_until > p_as_of;
  if p_open_date > v_today then
    return query select 'Upcoming', 'green', v_recent, case when v_recent then 'green' else null end;
    return;
  end if;
  if p_open_date <= v_today and p_close_date >= v_today then
    -- Apply Open remains the primary badge; a recent reviewed change is a
    -- separate green "Updated" badge, never a reason to hide an open job.
    return query select 'Apply Open', 'gold', v_recent, case when v_recent then 'green' else null end;
    return;
  end if;

  return query select 'Dates Uncertain', 'silver', false, null::text;
end;
$$;

create or replace function private.application_link_is_public(p_job_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.jobs j
    cross join lateral public.derive_job_status(
      j.publication_state, j.date_review_state, j.application_open_date,
      j.application_close_date, j.application_timezone, j.updated_highlight_until,
      pg_catalog.statement_timestamp()
    ) status
    where j.id = p_job_id
      and j.publication_state = 'published'
      and status.status_label in ('Apply Open', 'Upcoming')
      and private.current_job_source_is_approved(j.id)
  );
$$;
alter function private.application_link_is_public(uuid) owner to postgres;

create or replace function public.expire_published_jobs(p_as_of timestamptz default pg_catalog.statement_timestamp())
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_count integer;
begin
  update public.jobs j
  set publication_state = 'expired', updated_at = p_as_of
  where j.publication_state = 'published'
    and j.date_review_state = 'confirmed'
    and j.application_close_date is not null
    and j.application_timezone is not null
    and exists (select 1 from pg_catalog.pg_timezone_names z where z.name = j.application_timezone)
    and j.application_close_date < (p_as_of at time zone j.application_timezone)::date;
  get diagnostics v_count = row_count;
  return v_count;
end;
$$;
alter function public.expire_published_jobs(timestamptz) owner to postgres;

create or replace function public.admin_review_job(
  p_job_id uuid,
  p_job_source_id uuid,
  p_decision public.review_decision,
  p_reason text,
  p_valid_until timestamptz default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_event_id uuid;
  v_source_url text;
  v_publication_state public.job_publication_state;
begin
  if v_actor is null or not (private.is_privileged_session('moderator') or private.is_privileged_session('admin')) then
    raise exception 'MFA-protected moderator or admin role required' using errcode = '42501';
  end if;
  if p_decision not in ('verified', 'rejected', 'revoked') then
    raise exception 'invalid verification decision' using errcode = '22023';
  end if;
  select js.submitted_url into v_source_url
  from public.job_sources js
  where js.id = p_job_source_id and js.job_id = p_job_id;
  if not found then
    raise exception 'job source not found for this listing' using errcode = 'P0002';
  end if;
  if p_decision = 'verified'
     and not private.source_url_matches_registry(
       (select js.source_registry_id from public.job_sources js where js.id = p_job_source_id),
       v_source_url
     ) then
    raise exception 'verified source URL must match a currently approved source registry host' using errcode = '23514';
  end if;
  select publication_state into v_publication_state
  from public.jobs
  where id = p_job_id
  for update;
  if not found then raise exception 'job not found' using errcode = 'P0002'; end if;
  if p_decision = 'verified'
     and v_publication_state in ('expired', 'cancelled', 'withdrawn', 'archived') then
    raise exception 'terminal job states require an explicit extension or cannot be reopened' using errcode = '23514';
  end if;

  insert into public.job_verification_events(job_id, job_source_id, decision, reviewer_id, decision_reason, valid_until)
  values (p_job_id, p_job_source_id, p_decision, v_actor, left(p_reason, 2000), p_valid_until)
  returning id into v_event_id;

  if p_decision = 'verified' then
    update public.job_sources
    set checked_at = pg_catalog.statement_timestamp()
    where id = p_job_source_id;
  end if;
  update public.jobs
  set publication_state = case
        when p_decision = 'verified' then 'published'::public.job_publication_state
        when v_publication_state in ('expired', 'cancelled', 'withdrawn', 'archived') then v_publication_state
        else 'paused'::public.job_publication_state
      end,
      updated_at = pg_catalog.statement_timestamp()
  where id = p_job_id;
  return v_event_id;
end;
$$;
alter function public.admin_review_job(uuid, uuid, public.review_decision, text, timestamptz) owner to postgres;

create or replace function public.admin_review_application_link(
  p_link_id uuid,
  p_decision public.application_link_state
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_link public.job_application_links%rowtype;
  v_host text;
  v_registered_host text;
begin
  if v_actor is null or not (private.is_privileged_session('moderator') or private.is_privileged_session('admin')) then
    raise exception 'MFA-protected moderator or admin role required' using errcode = '42501';
  end if;
  if p_decision not in ('valid', 'rejected', 'revoked') then
    raise exception 'invalid application-link decision' using errcode = '22023';
  end if;
  select * into v_link from public.job_application_links where id = p_link_id for update;
  if not found then raise exception 'application link not found' using errcode = 'P0002'; end if;
  select sr.canonical_host into v_registered_host
  from public.source_registry sr
  where sr.id = v_link.source_registry_id
    and sr.state = 'approved'
    and (sr.valid_until is null or sr.valid_until > pg_catalog.statement_timestamp());
  if p_decision = 'valid' then
    v_host := lower(substring(v_link.application_url from '^https://([^/:?#]+)'));
    if v_registered_host is null or not (v_host = v_registered_host or v_host like '%.' || v_registered_host) then
      raise exception 'application URL host must match a currently approved source' using errcode = '23514';
    end if;
  end if;
  update public.job_application_links
  set state = p_decision, reviewed_by = v_actor, reviewed_at = pg_catalog.statement_timestamp(),
      valid_until = case when p_decision = 'valid' then pg_catalog.statement_timestamp() + interval '90 days' else null end
  where id = p_link_id;
end;
$$;
alter function public.admin_review_application_link(uuid, public.application_link_state) owner to postgres;

create or replace function public.admin_review_job_extension(
  p_extension_id uuid,
  p_decision public.extension_state
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_extension public.job_date_extensions%rowtype;
  v_job public.jobs%rowtype;
begin
  if v_actor is null or not (private.is_privileged_session('moderator') or private.is_privileged_session('admin')) then
    raise exception 'MFA-protected moderator or admin role required' using errcode = '42501';
  end if;
  if p_decision not in ('approved', 'rejected') then
    raise exception 'extension decision must be approved or rejected' using errcode = '22023';
  end if;
  select * into v_extension from public.job_date_extensions where id = p_extension_id for update;
  if not found or v_extension.state <> 'pending' then
    raise exception 'pending date extension not found' using errcode = 'P0002';
  end if;
  select * into v_job from public.jobs where id = v_extension.job_id for update;
  if not found then raise exception 'job not found' using errcode = 'P0002'; end if;
  if p_decision = 'approved' then
    if v_job.publication_state in ('cancelled', 'withdrawn', 'archived') then
      raise exception 'cancelled or withdrawn jobs cannot be reopened by a date extension' using errcode = '23514';
    end if;
    if not private.source_url_matches_registry(
      v_extension.source_registry_id,
      v_extension.source_reference
    ) then
      raise exception 'extension requires a currently approved official source' using errcode = '23514';
    end if;
    if v_job.date_review_state <> 'confirmed'
       or v_extension.requested_close_date <= v_job.application_close_date then
      raise exception 'extension must increase a confirmed closing date' using errcode = '23514';
    end if;
  end if;
  update public.job_date_extensions
  set state = p_decision, previous_close_date = v_job.application_close_date,
      reviewer_id = v_actor, reviewed_at = pg_catalog.statement_timestamp()
  where id = v_extension.id;
  if p_decision = 'approved' then
    update public.jobs
    set application_close_date = v_extension.requested_close_date,
        publication_state = case when publication_state = 'expired' then 'published'::public.job_publication_state else publication_state end,
        updated_highlight_until = pg_catalog.statement_timestamp() + interval '7 days',
        updated_at = pg_catalog.statement_timestamp()
    where id = v_job.id;
  end if;
end;
$$;
alter function public.admin_review_job_extension(uuid, public.extension_state) owner to postgres;

create or replace function public.admin_approve_job_extension(p_extension_id uuid)
returns void
language sql
security definer
set search_path = ''
as $$
  select public.admin_review_job_extension(p_extension_id, 'approved');
$$;
alter function public.admin_approve_job_extension(uuid) owner to postgres;

create or replace function public.admin_set_user_role(p_user_id uuid, p_role text, p_enabled boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
begin
  if v_actor is null or not private.is_privileged_session('admin') then
    raise exception 'MFA-protected admin role required' using errcode = '42501';
  end if;
  if p_role not in ('moderator', 'admin') then
    raise exception 'only moderator/admin roles may be assigned here' using errcode = '22023';
  end if;
  perform pg_catalog.pg_advisory_xact_lock(8734201, 1);
  if p_role = 'admin' and not p_enabled
     and exists (
       select 1 from public.user_roles
       where user_id = p_user_id and role = 'admin' and revoked_at is null
     )
     and (select count(*) from public.user_roles where role = 'admin' and revoked_at is null) <= 1 then
    raise exception 'cannot revoke the last active administrator' using errcode = '23514';
  end if;
  if p_enabled then
    insert into public.user_roles(user_id, role, granted_by)
    values (p_user_id, p_role, v_actor)
    on conflict (user_id, role) where revoked_at is null do nothing;
  else
    update public.user_roles set revoked_at = pg_catalog.statement_timestamp()
    where user_id = p_user_id and role = p_role and revoked_at is null;
  end if;
end;
$$;
alter function public.admin_set_user_role(uuid, text, boolean) owner to postgres;

-- Default deny: every domain table has RLS, and only explicit grants/policies follow.
alter table public.categories enable row level security;
alter table public.locations enable row level security;
alter table public.profiles enable row level security;
alter table public.user_roles enable row level security;
alter table public.organizations enable row level security;
alter table public.organization_members enable row level security;
alter table public.source_registry enable row level security;
alter table public.employer_verification_events enable row level security;
alter table public.qualification_frameworks enable row level security;
alter table public.qualification_levels enable row level security;
alter table public.qualification_equivalencies enable row level security;
alter table public.jobs enable row level security;
alter table public.saved_jobs enable row level security;
alter table public.job_categories enable row level security;
alter table public.job_sources enable row level security;
alter table public.job_verification_events enable row level security;
alter table public.job_application_links enable row level security;
alter table public.job_date_extensions enable row level security;
alter table public.job_change_requests enable row level security;
alter table public.job_qualification_requirements enable row level security;
alter table public.job_requests enable row level security;
alter table public.official_notifications enable row level security;
alter table public.notification_preferences enable row level security;
alter table public.notifications enable row level security;
alter table public.notification_outbox enable row level security;
alter table public.sponsorships enable row level security;
alter table public.job_translations enable row level security;
alter table public.audit_events enable row level security;

revoke all on all tables in schema public from anon, authenticated;
revoke all on all sequences in schema public from anon, authenticated;
grant usage on schema public to anon, authenticated;

alter table storage.objects enable row level security;
create policy employer_evidence_owner_upload on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'employer-verification-evidence'
    and (storage.foldername(name))[1] = auth.uid()::text
    and storage.filename(name) ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
  );
create policy employer_evidence_owner_or_admin_read on storage.objects
  for select to authenticated
  using (
    bucket_id = 'employer-verification-evidence'
    and (
      (storage.foldername(name))[1] = auth.uid()::text
      or private.is_privileged_session('admin')
    )
  );

create policy categories_public_read on public.categories for select to anon, authenticated using (active);
create policy locations_public_read on public.locations for select to anon, authenticated using (active);
create policy frameworks_public_read on public.qualification_frameworks for select to anon, authenticated using (active);
create policy levels_public_read on public.qualification_levels for select to anon, authenticated using (active);
create policy equivalencies_approved_read on public.qualification_equivalencies for select to anon, authenticated
  using (state = 'approved' and private.source_url_matches_registry(source_registry_id, source_reference));

create policy profiles_owner_read on public.profiles for select to authenticated using (id = auth.uid());
create policy profiles_owner_update on public.profiles for update to authenticated using (id = auth.uid()) with check (id = auth.uid());
create policy user_roles_owner_or_admin_read on public.user_roles for select to authenticated
  using (user_id = auth.uid() or private.is_privileged_session('admin'));

create policy organizations_public_or_member_read on public.organizations for select to anon, authenticated
  using (private.organization_is_public(id) or private.is_org_member(id) or created_by = auth.uid() or private.is_privileged_session('admin'));
create policy organizations_owner_insert on public.organizations for insert to authenticated
  with check (created_by = auth.uid());
create policy organization_members_self_or_admin_read on public.organization_members for select to authenticated
  using (user_id = auth.uid() or private.is_privileged_session('admin'));
create policy organization_members_initial_owner_insert on public.organization_members for insert to authenticated
  with check (
    user_id = auth.uid() and member_role = 'owner'
    and exists (select 1 from public.organizations o where o.id = organization_id and o.created_by = auth.uid())
  );

create policy employer_verification_member_read on public.employer_verification_events for select to authenticated
  using (private.is_org_member(organization_id) or private.is_privileged_session('admin'));
create policy employer_verification_owner_submit on public.employer_verification_events for insert to authenticated
  with check (
    decision = 'pending' and reviewer_id is null and submitted_by = auth.uid()
    and private.is_org_member(organization_id)
  );

create policy saved_jobs_owner_select on public.saved_jobs for select to authenticated
  using (user_id = auth.uid());
create policy saved_jobs_owner_insert on public.saved_jobs for insert to authenticated
  with check (user_id = auth.uid() and private.job_is_public(job_id));
create policy saved_jobs_owner_delete on public.saved_jobs for delete to authenticated
  using (user_id = auth.uid());

create policy source_registry_admin_read on public.source_registry for select to authenticated
  using (private.is_privileged_session('moderator') or private.is_privileged_session('admin'));

create policy jobs_public_member_admin_read on public.jobs for select to anon, authenticated
  using (private.job_is_public(id) or private.is_org_member(organization_id)
    or private.is_privileged_session('moderator') or private.is_privileged_session('admin'));
create policy jobs_member_draft_insert on public.jobs for insert to authenticated
  with check (publication_state = 'draft' and created_by = auth.uid() and private.is_org_member(organization_id));
create policy jobs_member_draft_update on public.jobs for update to authenticated
  using (publication_state = 'draft' and private.is_org_member(organization_id))
  with check (publication_state = 'draft' and private.is_org_member(organization_id));

create policy job_categories_public_or_member_read on public.job_categories for select to anon, authenticated
  using (private.job_is_public(job_id) or exists (select 1 from public.jobs j where j.id = job_id and private.is_org_member(j.organization_id)));
create policy job_categories_member_draft_insert on public.job_categories for insert to authenticated
  with check (exists (select 1 from public.jobs j where j.id = job_id and j.publication_state = 'draft' and private.is_org_member(j.organization_id)));

create policy job_sources_member_read on public.job_sources for select to authenticated
  using (exists (select 1 from public.jobs j where j.id = job_id and private.is_org_member(j.organization_id))
    or private.is_privileged_session('moderator') or private.is_privileged_session('admin'));
create policy job_sources_member_draft_submit on public.job_sources for insert to authenticated
  with check (submitted_by = auth.uid() and exists (
    select 1 from public.jobs j where j.id = job_id and j.publication_state = 'draft' and private.is_org_member(j.organization_id)
  ));
create policy job_verification_admin_read on public.job_verification_events for select to authenticated
  using (private.is_privileged_session('moderator') or private.is_privileged_session('admin'));

create policy application_link_member_or_public_read on public.job_application_links for select to anon, authenticated
  using (
    (state = 'valid' and (valid_until is null or valid_until > now())
      and private.application_link_is_public(job_id)
      and private.source_url_matches_registry(source_registry_id, application_url))
    or exists (select 1 from public.jobs j where j.id = job_id and private.is_org_member(j.organization_id))
    or private.is_privileged_session('moderator') or private.is_privileged_session('admin')
  );
create policy application_link_member_draft_submit on public.job_application_links for insert to authenticated
  with check (state = 'pending' and reviewed_by is null and submitted_by = auth.uid()
    and exists (select 1 from public.jobs j where j.id = job_id and j.publication_state = 'draft' and private.is_org_member(j.organization_id)));

create policy extensions_member_read on public.job_date_extensions for select to authenticated
  using (exists (select 1 from public.jobs j where j.id = job_id and private.is_org_member(j.organization_id))
    or private.is_privileged_session('moderator') or private.is_privileged_session('admin'));
create policy extensions_member_submit on public.job_date_extensions for insert to authenticated
  with check (state = 'pending' and reviewer_id is null and previous_close_date is null
    and requested_by = auth.uid()
    and exists (select 1 from public.jobs j where j.id = job_id and private.is_org_member(j.organization_id)));

create policy change_requests_member_read on public.job_change_requests for select to authenticated
  using (exists (select 1 from public.jobs j where j.id = job_id and private.is_org_member(j.organization_id))
    or private.is_privileged_session('moderator') or private.is_privileged_session('admin'));
create policy change_requests_member_submit on public.job_change_requests for insert to authenticated
  with check (state = 'pending' and reviewed_by is null and requested_by = auth.uid()
    and exists (select 1 from public.jobs j where j.id = job_id and private.is_org_member(j.organization_id)));

create policy qualification_requirements_public_or_member_read on public.job_qualification_requirements for select to anon, authenticated
  using ((state = 'approved' and private.job_is_public(job_id)
      and private.source_url_matches_registry(source_registry_id, source_reference))
    or exists (select 1 from public.jobs j where j.id = job_id and private.is_org_member(j.organization_id))
    or private.is_privileged_session('moderator') or private.is_privileged_session('admin'));
create policy qualification_requirements_member_draft_insert on public.job_qualification_requirements for insert to authenticated
  with check (state = 'pending' and reviewed_by is null and exists (
    select 1 from public.jobs j where j.id = job_id and j.publication_state = 'draft' and private.is_org_member(j.organization_id)
  ));

create policy job_requests_owner_or_admin_read on public.job_requests for select to authenticated
  using (user_id = auth.uid() or private.is_privileged_session('moderator') or private.is_privileged_session('admin'));
create policy job_requests_owner_insert on public.job_requests for insert to authenticated
  with check (user_id = auth.uid() and state = 'new');

create policy official_notifications_public_read on public.official_notifications for select to anon, authenticated
  using (state = 'approved' and published_at <= now() and (expires_at is null or expires_at > now())
    and private.source_url_matches_registry(source_registry_id, source_reference));
create policy notification_preferences_owner_all on public.notification_preferences for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy notifications_owner_read on public.notifications for select to authenticated using (user_id = auth.uid());
create policy notifications_owner_mark_read on public.notifications for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy outbox_admin_read on public.notification_outbox for select to authenticated
  using (private.is_privileged_session('admin'));

create policy sponsorship_public_or_member_read on public.sponsorships for select to anon, authenticated
  using ((state = 'approved' and starts_at <= now() and ends_at > now() and private.application_link_is_public(job_id))
    or private.is_org_member(organization_id)
    or private.is_privileged_session('moderator') or private.is_privileged_session('admin'));
create policy sponsorship_member_submit on public.sponsorships for insert to authenticated
  with check (state = 'pending' and reviewed_by is null and private.is_org_member(organization_id)
    and exists (select 1 from public.jobs j where j.id = job_id and j.organization_id = organization_id));

create policy translations_public_or_member_read on public.job_translations for select to anon, authenticated
  using ((state = 'approved' and private.job_is_public(job_id))
    or exists (select 1 from public.jobs j where j.id = job_id and private.is_org_member(j.organization_id))
    or private.is_privileged_session('moderator') or private.is_privileged_session('admin'));
create policy translations_member_submit on public.job_translations for insert to authenticated
  with check (state = 'pending' and reviewer_id is null and exists (
    select 1 from public.jobs j where j.id = job_id and j.publication_state = 'draft' and private.is_org_member(j.organization_id)
  ));

create policy audit_admin_read on public.audit_events for select to authenticated
  using (private.is_privileged_session('admin'));

-- Narrow table/column grants. RLS remains authoritative even for granted columns.
grant select on public.categories, public.locations, public.qualification_frameworks, public.qualification_levels to anon, authenticated;
grant select (id, from_level_id, to_level_id, source_registry_id, source_reference, state, reviewed_at)
  on public.qualification_equivalencies to anon, authenticated;
grant select (id, display_name, public_website, country_code, created_at) on public.organizations to anon, authenticated;
grant insert (display_name, public_website, country_code, created_by) on public.organizations to authenticated;
grant select (organization_id, user_id, member_role, added_at, revoked_at) on public.organization_members to authenticated;
grant insert (organization_id, user_id, member_role) on public.organization_members to authenticated;
grant select (id, display_name, preferred_locale, created_at, updated_at) on public.profiles to authenticated;
grant update (display_name, preferred_locale) on public.profiles to authenticated;
grant select (user_id, role, granted_at, revoked_at) on public.user_roles to authenticated;

grant select (id, organization_id, slug, title, summary, description, location_id, work_mode, employment_type, publication_state, date_review_state, application_open_date, application_close_date, application_timezone, updated_highlight_until, created_at, updated_at)
  on public.jobs to anon, authenticated;
grant insert (organization_id, slug, title, summary, description, location_id, work_mode, employment_type, publication_state, date_review_state, application_open_date, application_close_date, application_timezone, created_by)
  on public.jobs to authenticated;
grant update (slug, title, summary, description, location_id, work_mode, employment_type, date_review_state, application_open_date, application_close_date, application_timezone)
  on public.jobs to authenticated;
grant select on public.job_categories to anon, authenticated;
grant insert on public.job_categories to authenticated;
grant select (id, job_id, source_registry_id, submitted_url, source_published_at, checked_at, content_digest, submitted_by, created_at)
  on public.job_sources to authenticated;
grant insert (job_id, source_registry_id, submitted_url, source_published_at, content_digest, submitted_by)
  on public.job_sources to authenticated;
grant select (id, job_id, qualification_level_id, requirement_text, source_reference, state, created_at)
  on public.job_qualification_requirements to anon, authenticated;
grant insert (job_id, qualification_level_id, requirement_text, source_reference, source_registry_id)
  on public.job_qualification_requirements to authenticated;
grant select (job_id, state, reviewed_at, valid_until) on public.job_verification_events to authenticated;
grant select (id, job_id, application_url, state, reviewed_at, valid_until, created_at) on public.job_application_links to anon, authenticated;
grant insert (job_id, source_registry_id, application_url, submitted_by) on public.job_application_links to authenticated;
grant select (id, job_id, requested_close_date, source_reference, reason, state, created_at) on public.job_date_extensions to authenticated;
grant insert (job_id, requested_close_date, source_registry_id, source_reference, reason, requested_by) on public.job_date_extensions to authenticated;
grant select (id, job_id, change_kind, source_registry_id, source_reference, reason, state, reviewed_at, created_at)
  on public.job_change_requests to authenticated;
grant insert (job_id, change_kind, requested_by, source_registry_id, source_reference, reason)
  on public.job_change_requests to authenticated;
grant select (id, category_slug, location_id, request_text, state, created_at, updated_at) on public.job_requests to authenticated;
grant insert (user_id, category_slug, location_id, request_text) on public.job_requests to authenticated;
grant select (id, source_registry_id, source_reference, locale, title, body, published_at, expires_at, created_at)
  on public.official_notifications to anon, authenticated;
grant insert (organization_id, submitted_by, decision, evidence_object_key) on public.employer_verification_events to authenticated;
grant select (id, source_kind, publisher_name, canonical_host, country_code, official_homepage, state, valid_until)
  on public.source_registry to authenticated;
grant select, insert, delete on public.saved_jobs to authenticated;
grant select (user_id, in_app_enabled, email_enabled, push_enabled, locale, updated_at)
  on public.notification_preferences to authenticated;
grant insert (user_id, in_app_enabled, email_enabled, push_enabled, locale)
  on public.notification_preferences to authenticated;
grant update (in_app_enabled, email_enabled, push_enabled, locale)
  on public.notification_preferences to authenticated;
grant select (id, channel, title, body, job_id, official_notification_id, read_at, created_at)
  on public.notifications to authenticated;
grant update (read_at) on public.notifications to authenticated;
grant select (id, job_id, organization_id, starts_at, ends_at, state, created_at)
  on public.sponsorships to anon, authenticated;
grant insert (job_id, organization_id, starts_at, ends_at) on public.sponsorships to authenticated;
grant select (id, job_id, locale, title, summary, description, state, created_at)
  on public.job_translations to anon, authenticated;
grant insert (job_id, locale, title, summary, description) on public.job_translations to authenticated;
grant select on public.audit_events to authenticated;

grant execute on function private.is_privileged_session(text) to anon, authenticated;
grant execute on function private.is_org_member(uuid) to anon, authenticated;
grant execute on function private.current_job_source_is_approved(uuid) to anon, authenticated;
grant execute on function private.public_job_provenance(uuid) to anon, authenticated;
grant execute on function private.job_is_public(uuid) to anon, authenticated;
grant execute on function private.application_link_is_public(uuid) to anon, authenticated;
grant execute on function private.organization_is_public(uuid) to anon, authenticated;
grant execute on function private.source_is_currently_approved(uuid) to anon, authenticated;
grant execute on function private.source_url_matches_registry(uuid, text) to anon, authenticated;

revoke all on all functions in schema private from public, anon, authenticated;
grant execute on function private.is_privileged_session(text) to anon, authenticated;
grant execute on function private.is_org_member(uuid) to anon, authenticated;
grant execute on function private.current_job_source_is_approved(uuid) to anon, authenticated;
grant execute on function private.public_job_provenance(uuid) to anon, authenticated;
grant execute on function private.job_is_public(uuid) to anon, authenticated;
grant execute on function private.application_link_is_public(uuid) to anon, authenticated;
grant execute on function private.organization_is_public(uuid) to anon, authenticated;
grant execute on function private.source_is_currently_approved(uuid) to anon, authenticated;
grant execute on function private.source_url_matches_registry(uuid, text) to anon, authenticated;

alter default privileges in schema public grant all on tables to service_role;
alter default privileges in schema public grant all on sequences to service_role;
grant usage on schema public to service_role;
grant all on all tables in schema public to service_role;
grant all on all sequences in schema public to service_role;

revoke all on function public.expire_published_jobs(timestamptz) from public, anon, authenticated;
revoke all on function public.admin_review_job(uuid, uuid, public.review_decision, text, timestamptz) from public, anon, authenticated;
revoke all on function public.admin_review_application_link(uuid, public.application_link_state) from public, anon, authenticated;
revoke all on function public.admin_approve_job_extension(uuid) from public, anon, authenticated;
revoke all on function public.admin_set_user_role(uuid, text, boolean) from public, anon, authenticated;
grant execute on function public.expire_published_jobs(timestamptz) to service_role;
grant execute on function public.admin_review_job(uuid, uuid, public.review_decision, text, timestamptz) to authenticated;
grant execute on function public.admin_review_application_link(uuid, public.application_link_state) to authenticated;
grant execute on function public.admin_approve_job_extension(uuid) to authenticated;
grant execute on function public.admin_set_user_role(uuid, text, boolean) to authenticated;
revoke all on function public.derive_job_status(public.job_publication_state, public.job_date_review_state, date, date, text, timestamptz, timestamptz)
  from public, anon, authenticated;
grant execute on function public.derive_job_status(public.job_publication_state, public.job_date_review_state, date, date, text, timestamptz, timestamptz)
  to anon, authenticated;

create view public.jobs_public
with (security_invoker = true)
as
select
  j.id,
  j.slug,
  j.title,
  j.summary,
  j.description,
  j.organization_id,
  o.display_name as organization_name,
  j.location_id,
  l.name as location_name,
  l.country_code,
  j.work_mode,
  j.employment_type,
  j.publication_state,
  status.status_label,
  status.status_color,
  status.recently_updated,
  status.update_badge_color,
  app.application_url,
  provenance.source_registry_id,
  provenance.publisher_name as source_publisher_name,
  provenance.canonical_host as source_canonical_host,
  provenance.checked_at as source_checked_at,
  exists (
    select 1 from public.sponsorships sponsorship
    where sponsorship.job_id = j.id
      and sponsorship.organization_id = j.organization_id
      and sponsorship.state = 'approved'
      and sponsorship.starts_at <= pg_catalog.statement_timestamp()
      and sponsorship.ends_at > pg_catalog.statement_timestamp()
      and private.application_link_is_public(j.id)
  ) as sponsored,
  j.created_at,
  j.updated_at
from public.jobs j
join public.organizations o on o.id = j.organization_id
left join public.locations l on l.id = j.location_id
cross join lateral public.derive_job_status(
  j.publication_state, j.date_review_state, j.application_open_date,
  j.application_close_date, j.application_timezone, j.updated_highlight_until,
  pg_catalog.statement_timestamp()
) status
left join lateral private.public_job_provenance(j.id) provenance on true
left join lateral (
  select al.application_url
  from public.job_application_links al
  where al.job_id = j.id and al.state = 'valid'
    and (al.valid_until is null or al.valid_until > pg_catalog.statement_timestamp())
    and private.application_link_is_public(j.id)
  order by al.reviewed_at desc, al.id desc
  limit 1
) app on true
where j.publication_state in ('published', 'expired', 'cancelled', 'withdrawn')
  and private.job_is_public(j.id);
grant select on public.jobs_public to anon, authenticated;

create view public.official_sources_public
with (security_barrier = true)
as
select id, source_kind, publisher_name, canonical_host, country_code, official_homepage
from public.source_registry
where state = 'approved'
  and (valid_until is null or valid_until > pg_catalog.statement_timestamp());
grant select on public.official_sources_public to anon, authenticated;

create view public.official_notifications_public
with (security_invoker = true)
as
select id, source_reference, locale, title, body, published_at, expires_at
from public.official_notifications
where state = 'approved' and published_at <= pg_catalog.statement_timestamp()
  and (expires_at is null or expires_at > pg_catalog.statement_timestamp())
  and private.source_url_matches_registry(source_registry_id, source_reference);
grant select on public.official_notifications_public to anon, authenticated;

create or replace function public.admin_review_employer(
  p_submission_event_id uuid,
  p_decision public.review_decision,
  p_reason text,
  p_valid_until timestamptz default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_submission public.employer_verification_events%rowtype;
  v_event_id uuid;
begin
  if v_actor is null or not private.is_privileged_session('admin') then
    raise exception 'MFA-protected admin role required' using errcode = '42501';
  end if;
  if p_decision not in ('verified', 'rejected', 'revoked') then
    raise exception 'invalid employer decision' using errcode = '22023';
  end if;
  if p_decision = 'verified' and p_valid_until is not null
     and p_valid_until <= pg_catalog.statement_timestamp() then
    raise exception 'verified employer validity must be in the future' using errcode = '23514';
  end if;
  select * into v_submission
  from public.employer_verification_events
  where id = p_submission_event_id and decision = 'pending'
  for update;
  if not found then raise exception 'pending employer submission not found' using errcode = 'P0002'; end if;
  if exists (
    select 1 from public.employer_verification_events
    where submission_event_id = p_submission_event_id
  ) then
    raise exception 'employer submission has already been reviewed' using errcode = '23505';
  end if;
  if v_submission.evidence_object_key is not null and not exists (
    select 1 from storage.objects
    where bucket_id = 'employer-verification-evidence'
      and name = v_submission.evidence_object_key
      and (storage.foldername(name))[1] = v_submission.submitted_by::text
  ) then
    raise exception 'evidence object does not exist in the submitting member private folder' using errcode = '23514';
  end if;
  insert into public.employer_verification_events(
    organization_id, submitted_by, submission_event_id, decision,
    evidence_object_key, reviewer_id, decision_reason, valid_until
  ) values (
    v_submission.organization_id, v_submission.submitted_by, p_submission_event_id,
    p_decision, v_submission.evidence_object_key, v_actor, left(p_reason, 2000), p_valid_until
  )
  returning id into v_event_id;
  return v_event_id;
end;
$$;
alter function public.admin_review_employer(uuid, public.review_decision, text, timestamptz) owner to postgres;
revoke all on function public.admin_review_employer(uuid, public.review_decision, text, timestamptz) from public, anon, authenticated;
grant execute on function public.admin_review_employer(uuid, public.review_decision, text, timestamptz) to authenticated;

create or replace function public.admin_get_employer_evidence_key(p_submission_event_id uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_evidence_key text;
  v_organization_id uuid;
begin
  if v_actor is null or not private.is_privileged_session('admin') then
    raise exception 'MFA-protected admin role required' using errcode = '42501';
  end if;
  select evidence_object_key, organization_id
  into v_evidence_key, v_organization_id
  from public.employer_verification_events
  where id = p_submission_event_id and decision = 'pending';
  if not found then raise exception 'pending employer submission not found' using errcode = 'P0002'; end if;
  if v_evidence_key is not null then
    insert into public.audit_events (actor_id, action, entity_type, entity_id, metadata)
    values (
      v_actor,
      'employer_evidence.accessed',
      'employer_verification_submission',
      p_submission_event_id::text,
      pg_catalog.jsonb_build_object('organization_id', v_organization_id)
    );
  end if;
  return v_evidence_key;
end;
$$;
alter function public.admin_get_employer_evidence_key(uuid) owner to postgres;
revoke all on function public.admin_get_employer_evidence_key(uuid) from public, anon, authenticated;
grant execute on function public.admin_get_employer_evidence_key(uuid) to authenticated;

create or replace function public.admin_review_source_registry(
  p_source_registry_id uuid,
  p_decision public.review_state,
  p_valid_until timestamptz default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
begin
  if v_actor is null or not private.is_privileged_session('admin') then
    raise exception 'MFA-protected admin role required' using errcode = '42501';
  end if;
  if p_decision not in ('approved', 'rejected', 'revoked') then
    raise exception 'invalid source registry decision' using errcode = '22023';
  end if;
  if p_decision = 'approved' and p_valid_until is not null
     and p_valid_until <= pg_catalog.statement_timestamp() then
    raise exception 'approved source validity must be in the future' using errcode = '23514';
  end if;
  update public.source_registry
  set state = p_decision, reviewed_by = v_actor,
      reviewed_at = pg_catalog.statement_timestamp(), valid_until = p_valid_until
  where id = p_source_registry_id;
  if not found then raise exception 'source registry entry not found' using errcode = 'P0002'; end if;
end;
$$;
alter function public.admin_review_source_registry(uuid, public.review_state, timestamptz) owner to postgres;

create or replace function public.admin_review_job_change_request(
  p_request_id uuid,
  p_decision public.extension_state
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_request public.job_change_requests%rowtype;
begin
  if v_actor is null or not (private.is_privileged_session('moderator') or private.is_privileged_session('admin')) then
    raise exception 'MFA-protected moderator or admin role required' using errcode = '42501';
  end if;
  if p_decision not in ('approved', 'rejected') then
    raise exception 'change request decision must be approved or rejected' using errcode = '22023';
  end if;
  select * into v_request
  from public.job_change_requests
  where id = p_request_id and state = 'pending'
  for update;
  if not found then raise exception 'pending change request not found' using errcode = 'P0002'; end if;
  if p_decision = 'approved'
     and not private.source_url_matches_registry(v_request.source_registry_id, v_request.source_reference) then
    raise exception 'change requires a reference hosted by a currently approved source' using errcode = '23514';
  end if;
  update public.job_change_requests
  set state = p_decision, reviewed_by = v_actor, reviewed_at = pg_catalog.statement_timestamp()
  where id = v_request.id;
  if p_decision = 'approved' then
    if v_request.change_kind = 'cancellation' then
      update public.jobs set publication_state = 'cancelled', updated_at = pg_catalog.statement_timestamp()
      where id = v_request.job_id;
    elsif v_request.change_kind = 'withdrawal' then
      update public.jobs set publication_state = 'withdrawn', updated_at = pg_catalog.statement_timestamp()
      where id = v_request.job_id;
    end if;
  end if;
end;
$$;
alter function public.admin_review_job_change_request(uuid, public.extension_state) owner to postgres;

create or replace function public.admin_review_official_notification(
  p_notification_id uuid,
  p_decision public.content_review_state,
  p_published_at timestamptz default pg_catalog.statement_timestamp(),
  p_expires_at timestamptz default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_notification public.official_notifications%rowtype;
begin
  if v_actor is null or not (private.is_privileged_session('moderator') or private.is_privileged_session('admin')) then
    raise exception 'MFA-protected moderator or admin role required' using errcode = '42501';
  end if;
  if p_decision not in ('approved', 'rejected') then
    raise exception 'notification decision must be approved or rejected' using errcode = '22023';
  end if;
  select * into v_notification from public.official_notifications where id = p_notification_id for update;
  if not found then raise exception 'notification not found' using errcode = 'P0002'; end if;
  if p_decision = 'approved' then
    if not private.source_url_matches_registry(v_notification.source_registry_id, v_notification.source_reference) then
      raise exception 'notification reference must match a currently approved official source' using errcode = '23514';
    end if;
    if p_expires_at is not null and p_expires_at <= p_published_at then
      raise exception 'notification expiry must follow publication time' using errcode = '23514';
    end if;
  end if;
  update public.official_notifications
  set state = p_decision,
      published_at = case when p_decision = 'approved' then p_published_at else null end,
      expires_at = case when p_decision = 'approved' then p_expires_at else null end,
      reviewed_by = v_actor, reviewed_at = pg_catalog.statement_timestamp()
  where id = p_notification_id;
end;
$$;
alter function public.admin_review_official_notification(uuid, public.content_review_state, timestamptz, timestamptz) owner to postgres;

create or replace function public.admin_review_qualification_equivalency(
  p_equivalency_id uuid,
  p_decision public.content_review_state
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_equivalency public.qualification_equivalencies%rowtype;
begin
  if v_actor is null or not private.is_privileged_session('admin') then
    raise exception 'MFA-protected admin role required' using errcode = '42501';
  end if;
  if p_decision not in ('approved', 'rejected') then
    raise exception 'equivalency decision must be approved or rejected' using errcode = '22023';
  end if;
  select * into v_equivalency from public.qualification_equivalencies where id = p_equivalency_id for update;
  if not found then raise exception 'qualification equivalency not found' using errcode = 'P0002'; end if;
  if p_decision = 'approved'
     and not private.source_url_matches_registry(v_equivalency.source_registry_id, v_equivalency.source_reference) then
    raise exception 'equivalency requires a currently approved official reference' using errcode = '23514';
  end if;
  update public.qualification_equivalencies
  set state = p_decision, reviewer_id = v_actor, reviewed_at = pg_catalog.statement_timestamp()
  where id = p_equivalency_id;
end;
$$;
alter function public.admin_review_qualification_equivalency(uuid, public.content_review_state) owner to postgres;

create or replace function public.admin_review_job_requirement(
  p_requirement_id uuid,
  p_decision public.content_review_state
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_requirement public.job_qualification_requirements%rowtype;
begin
  if v_actor is null or not (private.is_privileged_session('moderator') or private.is_privileged_session('admin')) then
    raise exception 'MFA-protected moderator or admin role required' using errcode = '42501';
  end if;
  if p_decision not in ('approved', 'rejected') then
    raise exception 'requirement decision must be approved or rejected' using errcode = '22023';
  end if;
  select * into v_requirement from public.job_qualification_requirements where id = p_requirement_id for update;
  if not found then raise exception 'qualification requirement not found' using errcode = 'P0002'; end if;
  if p_decision = 'approved'
     and not private.source_url_matches_registry(v_requirement.source_registry_id, v_requirement.source_reference) then
    raise exception 'requirement requires a currently approved official reference' using errcode = '23514';
  end if;
  update public.job_qualification_requirements
  set state = p_decision, reviewed_by = v_actor, reviewed_at = pg_catalog.statement_timestamp()
  where id = p_requirement_id;
end;
$$;
alter function public.admin_review_job_requirement(uuid, public.content_review_state) owner to postgres;

create or replace function public.admin_review_sponsorship(
  p_sponsorship_id uuid,
  p_decision public.sponsorship_state
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_sponsorship public.sponsorships%rowtype;
  v_employer_decision public.review_decision;
  v_employer_valid_until timestamptz;
begin
  if v_actor is null or not private.is_privileged_session('admin') then
    raise exception 'MFA-protected admin role required' using errcode = '42501';
  end if;
  if p_decision not in ('approved', 'rejected', 'paused', 'ended') then
    raise exception 'invalid sponsorship decision' using errcode = '22023';
  end if;
  select * into v_sponsorship from public.sponsorships where id = p_sponsorship_id for update;
  if not found then raise exception 'sponsorship not found' using errcode = 'P0002'; end if;
  if (v_sponsorship.state = 'pending' and p_decision not in ('approved', 'rejected'))
     or (v_sponsorship.state = 'approved' and p_decision not in ('paused', 'ended'))
     or v_sponsorship.state not in ('pending', 'approved') then
    raise exception 'invalid sponsorship state transition' using errcode = '23514';
  end if;
  if p_decision = 'approved' then
    if not exists (
      select 1 from public.jobs j
      where j.id = v_sponsorship.job_id
        and j.organization_id = v_sponsorship.organization_id
    ) then
      raise exception 'sponsorship organization must own the sponsored job' using errcode = '23514';
    end if;
    if v_sponsorship.ends_at <= pg_catalog.statement_timestamp()
       or not private.application_link_is_public(v_sponsorship.job_id) then
      raise exception 'sponsorship requires an active or upcoming reviewed job and a future window' using errcode = '23514';
    end if;
    select e.decision, e.valid_until
    into v_employer_decision, v_employer_valid_until
    from public.employer_verification_events e
    where e.organization_id = v_sponsorship.organization_id
    order by e.created_at desc, e.id desc
    limit 1;
    if v_employer_decision is distinct from 'verified'
       or (v_employer_valid_until is not null and v_employer_valid_until <= pg_catalog.statement_timestamp()) then
      raise exception 'sponsorship requires current employer verification' using errcode = '23514';
    end if;
  end if;
  update public.sponsorships
  set state = p_decision, reviewed_by = v_actor, reviewed_at = pg_catalog.statement_timestamp()
  where id = p_sponsorship_id;
end;
$$;
alter function public.admin_review_sponsorship(uuid, public.sponsorship_state) owner to postgres;

revoke all on function public.admin_review_source_registry(uuid, public.review_state, timestamptz)
  from public, anon, authenticated;
revoke all on function public.admin_review_job_change_request(uuid, public.extension_state)
  from public, anon, authenticated;
revoke all on function public.admin_review_official_notification(uuid, public.content_review_state, timestamptz, timestamptz)
  from public, anon, authenticated;
revoke all on function public.admin_review_qualification_equivalency(uuid, public.content_review_state)
  from public, anon, authenticated;
revoke all on function public.admin_review_job_requirement(uuid, public.content_review_state)
  from public, anon, authenticated;
revoke all on function public.admin_review_sponsorship(uuid, public.sponsorship_state)
  from public, anon, authenticated;
revoke all on function public.admin_review_job_extension(uuid, public.extension_state)
  from public, anon, authenticated;
grant execute on function public.admin_review_source_registry(uuid, public.review_state, timestamptz) to authenticated;
grant execute on function public.admin_review_job_change_request(uuid, public.extension_state) to authenticated;
grant execute on function public.admin_review_official_notification(uuid, public.content_review_state, timestamptz, timestamptz) to authenticated;
grant execute on function public.admin_review_qualification_equivalency(uuid, public.content_review_state) to authenticated;
grant execute on function public.admin_review_job_requirement(uuid, public.content_review_state) to authenticated;
grant execute on function public.admin_review_sponsorship(uuid, public.sponsorship_state) to authenticated;
grant execute on function public.admin_review_job_extension(uuid, public.extension_state) to authenticated;

-- Timestamp-maintenance triggers do not expose user-controlled role/status fields.
create trigger profiles_touch_updated_at before update on public.profiles
  for each row execute function private.touch_updated_at();
create trigger organizations_touch_updated_at before update on public.organizations
  for each row execute function private.touch_updated_at();
create trigger jobs_touch_updated_at before update on public.jobs
  for each row execute function private.touch_updated_at();
create trigger job_requests_touch_updated_at before update on public.job_requests
  for each row execute function private.touch_updated_at();
create trigger notification_preferences_touch_updated_at before update on public.notification_preferences
  for each row execute function private.touch_updated_at();

-- Audit table and security helpers are never directly writable by API roles.
revoke all on public.user_roles, public.source_registry, public.employer_verification_events,
  public.job_verification_events, public.notification_outbox, public.audit_events
  from anon, authenticated;
grant select on public.user_roles, public.job_verification_events, public.audit_events to authenticated;
grant select (id, organization_id, decision, decision_reason, valid_until, created_at)
  on public.employer_verification_events to authenticated;
