# CLAUDE.md — instructions for AI coding sessions in this repository

Hotel operations platform for a 5-star hotel (Turkish default, English optional). Single hotel first,
multi-hotel-ready. The owner is not a professional developer and works without a local machine
(GitHub Codespaces / hosted tools). Explain decisions briefly, keep changes small and verifiable.

## Stack
Next.js (App Router) + React + TypeScript, Tailwind CSS, shadcn/ui, Lucide, Supabase (Postgres, Auth,
Realtime, Storage), Zod, React Hook Form, Vitest, Playwright, GitHub Actions, Vercel.
No separate backend, no Redis, no new paid dependency without asking the owner first.

## Non-negotiable rules
1. Never commit secrets or real credentials. `.env*` stays out of git (only `.env.example`).
2. The service-role key is server-only. Never reference it from client code.
3. Frontend visibility is not authorization. Every rule is enforced in the database (RLS + functions).
4. Every new business table: `hotel_id`, RLS enabled, explicit grants only (no default grants), composite
   foreign keys that include `hotel_id`, and RLS tests in `supabase/tests/`.
5. State changes (assign, claim, complete, cancel, ...) are Postgres functions that check permission and
   stamp server-controlled fields. The UI only calls them.
6. Schema changes are new migration files in `supabase/migrations/`. Never edit an applied migration.
7. Legacy projects (old hotel app, buggy app) are READ-ONLY sources. Never write to them, never run
   destructive SQL, never copy their data into this repo.
8. Never mark a feature done without tests (unit, RLS and/or e2e as relevant) and a green CI run.
9. Work on feature branches, small logical commits, open a pull request, keep `main` green.
10. Never delete operational records or silently drop migration data; log and report instead.

## Conventions
- Feature folders under `features/<name>/` (components, actions, queries, schemas, tests).
- Zod schemas are the single validation source; types come from the database types.
- Server Components by default; client components only for interaction.
- All user-facing text goes through message catalogs (`tr` default, `en`). Identifiers stay English.
- Time: store `timestamptz`; hotel timezone and operational-day start come from `hotel_settings`.
- Shifts are data (`shift_definitions`), never constants. Core shifts A/B/C carry tasks and handovers.

## Commands (once the app exists)
`npm run lint`, `npm run typecheck`, `npm test`, `npm run build`, `npm run e2e`.
Database tests: `supabase start` then run `supabase/tests/*.sql` (see `.github/workflows/ci.yml`).

## Where things are decided
`docs/DECISIONS.md` (owner decisions), `docs/PERMISSIONS.md` (role matrix). Phase plan: foundation,
core operations, department workflows (fleet/buggy, courts), management, migration, launch.

## Current task: Phase 2, step 2 — application scaffold
Branch `feat/app-scaffold`. Do, in order, with a commit per item:
1. Create the Next.js + TypeScript + Tailwind app at the repo root (keep `supabase/`, `docs/`, `.github/`).
   Pin dependency versions. Add scripts: lint, typecheck, test, build, e2e.
2. Security headers in `next.config` (CSP, frame-ancestors, referrer, nosniff); no service-role key in client.
3. Supabase clients (browser, server, middleware/proxy session refresh) using `@supabase/ssr`.
4. i18n scaffolding: `tr` default, `en`, per-user locale from `profiles.locale`, fallback to hotel default.
5. shadcn/ui setup and a minimal design system (tokens, typography, empty/loading/error components).
6. Login page: username + PIN. A server action resolves hotel + username to the synthetic auth email,
   rate-limits attempts, and never reveals whether the username exists.
7. Authorization helpers (`getSessionMember`, `requirePermission`) backed by the database functions.
8. Vitest unit tests for helpers; one Playwright smoke test (login page renders in Turkish).
9. Extend CI so the `app` job runs; open a pull request and report CI results.
Stop after the pull request and wait for owner review. Do not build feature modules yet.
