import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import test from 'node:test';

const migration = await readFile(
  new URL('../supabase/migrations/20261229000100_backend_foundation.sql', import.meta.url),
  'utf8',
);
const taxonomy = await readFile(
  new URL('../supabase/migrations/20261229000200_reference_taxonomy.sql', import.meta.url),
  'utf8',
);
const api = await readFile(new URL('../api/openapi.yaml', import.meta.url), 'utf8');

test('all public domain tables have row-level security enabled', () => {
  const tables = [...migration.matchAll(/create table public\.([a-z_]+)/g)].map((match) => match[1]);
  const enabled = new Set(
    [...migration.matchAll(/alter table public\.([a-z_]+) enable row level security/g)].map(
      (match) => match[1],
    ),
  );

  assert.ok(tables.length > 0, 'migration defines public tables');
  assert.deepEqual(tables.filter((table) => !enabled.has(table)), []);
});

test('privileged SQL functions and private helpers are not executable by default', () => {
  assert.match(migration, /revoke all on all functions in schema private from public, anon, authenticated/i);
  for (const functionName of [
    'expire_published_jobs',
    'admin_review_job',
    'admin_review_application_link',
    'admin_approve_job_extension',
    'admin_review_job_extension',
    'admin_set_user_role',
    'admin_review_employer',
    'admin_review_source_registry',
    'admin_review_official_notification',
    'admin_review_sponsorship',
    'admin_review_qualification_equivalency',
  ]) {
    assert.match(
      migration,
      new RegExp(`revoke all on function public\\.${functionName}\\(`, 'i'),
      `${functionName} has an explicit execute revocation`,
    );
  }
  assert.match(migration, /auth\.jwt\(\) ->> 'aal'\) = 'aal2'/);
});

test('saved jobs are persistent per-user data protected by ownership policies', () => {
  assert.match(migration, /create table public\.saved_jobs\s*\([\s\S]*?primary key \(user_id, job_id\)/i);
  assert.match(migration, /alter table public\.saved_jobs enable row level security/i);
  assert.match(migration, /create policy saved_jobs_owner_select[\s\S]*?using \(user_id = auth\.uid\(\)\)/i);
  assert.match(migration, /create policy saved_jobs_owner_insert[\s\S]*?with check \(user_id = auth\.uid\(\)/i);
  assert.match(migration, /create policy saved_jobs_owner_delete[\s\S]*?using \(user_id = auth\.uid\(\)\)/i);
});

test('application links are exposed only for active, upcoming reviewed jobs', () => {
  assert.match(migration, /status\.status_label in \('Apply Open', 'Upcoming'\)/i);
  assert.match(migration, /private\.application_link_is_public\(job_id\)/i);
  assert.match(migration, /and private\.application_link_is_public\(j\.id\)/i);
  assert.match(migration, /private\.source_url_matches_registry\(/i);
});

test('employer evidence is owner-scoped and admin access is MFA-gated and audited', () => {
  assert.match(migration, /submitted_by = auth\.uid\(\)/i);
  assert.match(migration, /employer_evidence_owner_upload[\s\S]*?storage\.foldername\(name\)\)\[1\] = auth\.uid\(\)::text/i);
  assert.match(migration, /admin_get_employer_evidence_key[\s\S]*?private\.is_privileged_session\('admin'\)/i);
  assert.match(migration, /employer_evidence\.accessed/i);
  assert.match(migration, /employer_verification_submission_review_once_uq/i);
});

test('reference taxonomy covers requested categories and qualification labels only', () => {
  for (const slug of [
    'government',
    'private',
    'cooperative',
    'international',
    'research-science',
    'ai-technology',
    'healthcare',
    'education',
    'ngos-nonprofits',
    'skilled-unskilled',
    'all-jobs',
  ]) {
    assert.match(taxonomy, new RegExp(`\\('${slug}',`));
  }
  for (const level of ['nursery', 'lkg', 'ukg', 'class-1', 'class-12', 'iti', 'diploma', 'bachelors', 'masters', 'phd', 'professional']) {
    assert.match(taxonomy, new RegExp(`\\('${level}',`));
  }
  assert.match(taxonomy, /not an equivalency framework/i);
  assert.doesNotMatch(taxonomy, /insert into public\.(jobs|job_sources|source_registry)/i);
});

test('GPS API contract explicitly forbids persistence and logging', () => {
  assert.match(api, /x-location-data: transient-only/);
  assert.match(api, /do not persist, log, place in URLs, analytics, traces, or error reports/i);
  assert.match(api, /x-implementation-status: contract-only/);
});
