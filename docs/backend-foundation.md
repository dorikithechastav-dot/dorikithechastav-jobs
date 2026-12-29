# Backend foundation

**DORIKITHECHASTAV Jobs**  
**Powered by @dorikithechastav**

This repository contains a version-controlled Supabase/PostgreSQL foundation. It is not connected to a Supabase project. Applying the migrations is deliberately outside this phase.

## What is and is not implemented

The migrations define the database model, RLS, a private employer-evidence bucket, reviewed source and link records, safe public views, role-gated review RPCs, expiry logic, audit events, and reference category/qualification labels. They contain no vacancy fixtures and create no user accounts or credentials.

The React app remains a demo-only frontend. It does not call Supabase. Authentication, live listings, saved-job synchronization, employer submission, official notices, notifications, sponsorship management, translation delivery, GPS-based discovery, and the admin workflow are not available in the running product. The OpenAPI document is a proposed contract, not a deployed API.

## Data and review rules

- Every public job must have a current approved source registry entry, the submitted source URL must match that registry host (or a subdomain), and the latest non-expired verification event must be `verified`. Expired, cancelled, and withdrawn records remain historical; their visible status is red.
- Source provenance is recorded in `job_sources` and append-only `job_verification_events`. Only reviewed, approved-source hosts may produce a valid application link. The database checks the URL host against the reviewed source; it does not fetch URLs. No SSRF-prone link preview is implemented.
- `derive_job_status` uses the job's IANA timezone and inclusive calendar days. Apply Open is gold; expired/cancelled/withdrawn is red; upcoming is green; missing or uncertain dates are silver. A recent reviewed update is a separate green badge and does not override the primary status. Cancellation wins over date windows. Extensions require an official source and explicit moderator review; they can reopen an expired job only. No automatic equivalency or date-extension inference is performed.
- `expire_published_jobs` is callable only by `service_role`; no cron schedule is configured. A future deployment must schedule it and monitor failures.
- Qualification labels are taxonomy only, not jurisdictional equivalencies. No equivalencies are seeded. Every cross-country equivalency must be sourced, reviewed, and approved by a human. Job requirements remain published as official text and must not automatically exclude applicants with a higher qualification.
- The location hierarchy supports country, admin-1, admin-2, locality, postal area, and other nodes. Location centroids are reference geography, not a user's location.
- The optional nearby endpoint in the contract accepts coordinates only for one request. Do not persist them, put them in query strings, analytics, traces, or application logs. No current frontend or API sends GPS coordinates.
- Audit entries retain state/action metadata, not evidence contents, precise coordinates, passwords, tokens, or request bodies. Employer evidence is private; its bucket is restricted to the submitting user's UUID path and MFA-protected administrators. Evidence retention/deletion policy must be approved before live use.

## Authorization and operational model

Supabase Auth owns credentials and sessions; application tables reference `auth.users` and do not store passwords. User-editable profile data is limited to display name and locale. RLS is enabled for every public domain table. Public reads use narrow views/grants; private data is owner- or organization-scoped. No client receives a service-role key.

Only moderator/admin roles are elevated. Role grants/revocations use `admin_set_user_role`; moderator/admin RPCs and administrative read policies require an authenticated `aal2` session. Role changes are not self-service. Provision an initial admin only through a separately approved, audited operator procedure; no bootstrap credentials or default admin are included here.

The service-role key is a server secret, never a Vite variable, mobile setting, browser storage value, support message, or phone clipboard. Server-side jobs use narrowly scoped Edge Functions and validate JWTs, request schemas, rate limits, and idempotency before accessing privileged data.

The private evidence bucket restricts object access but does not scan file contents. Treat uploads as untrusted; content/malware scanning, safe preview/download handling, and a retention schedule are still required before launch.

Before live connection, configure the Supabase API to expose only `public` and the standard `graphql_public` schema (never `private` or `storage`), set strict Auth redirect/origin rules, enable MFA for administrators, review backups/retention, set storage limits, and validate RLS with separate `anon`, ordinary user, organization member, moderator AAL1/AAL2, admin AAL1/AAL2, and service-role sessions.

## Smartphone-friendly administration (future)

No mobile admin application exists. The intended workflow is a small allow-list of trained administrators using Supabase's official dashboard in a trusted, updated browser with MFA, device lock, and no shared sessions. Prefer narrow review RPCs through a future admin Edge Function over raw table editing. Use separate moderator and admin accounts; reserve the admin role for role management and employer evidence. Review provenance before approval, record concise reason codes, and use audit records for periodic access review. Do not put service keys on phones. Dashboard mobile usability and any future phone-first review UI must be tested before representing administration as smartphone-ready.

## Local checks

- `npm run build` validates only the existing frontend.
- `npm run test:foundation` checks static safety invariants and required schema objects without needing a database.
- `supabase/tests/database/backend_foundation.test.sql` contains pgTAP behavior and authorization tests. Run with `supabase test db` in a local Supabase stack after installing the CLI and Docker prerequisites. No cloud project is needed for that local test.
- Migrations include Supabase Auth and Storage dependencies and PostGIS. A plain PostgreSQL instance is not an equivalent validation target.

## Outstanding before live use

Apply and test migrations on a disposable local Supabase stack; review SQL with an independent database/security review; define evidence retention, account-erasure, and moderation procedures; implement and integration-test the Edge Functions in `api/openapi.yaml`; configure notifications and the expiry scheduler; load only reviewed location/source/qualification reference data; complete a privacy impact assessment; and obtain approval before connecting a live Supabase project.
