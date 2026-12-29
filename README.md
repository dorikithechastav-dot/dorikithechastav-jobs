# DORIKITHECHASTAV Jobs

**Powered by @dorikithechastav**

A responsive job-discovery interface prototype. This web app uses fictional sample listings only; it is not a source of real or verified vacancies.

## Available in this demo
- Responsive discovery UI with nearby and worldwide display modes.
- In-browser keyword, manual-location, education, and category filtering.
- Save and view sample jobs for the current page visit.
- Optional browser geolocation permission prompt. Coordinates are not used for distance ranking, stored, or sent anywhere.
- Notifications, requests, language, and settings areas that explain their current limitations.

Every sample job is labelled **DEMO**. The sponsored placement is also fictional and explicitly marked as a demo. No official notices, employers, vacancies, application links, or verification claims are provided.

## Not connected yet
There is no backend or live job feed. Official notifications, distance matching, request submission, accounts, persistent saved jobs, notification delivery, and translations are not implemented. The language selector does not translate page content.

## Versioned backend foundation (not connected)

The separate `supabase/` migrations and `api/openapi.yaml` describe a proposed backend foundation. They are not applied to a live project and the frontend does not call them. See [`docs/backend-foundation.md`](docs/backend-foundation.md) for what is present, security boundaries, validation steps, and remaining work. The OpenAPI file is a contract proposal, not a running API.

## Run locally
```sh
npm install
npm run dev
```

Create a production build with `npm run build`. Run foundation static checks with `npm run test:foundation`. Database behavior tests require a local Supabase stack and use synthetic, transaction-rolled-back fixtures only.
