# hotel-operations-platform

Hotel operations platform (tasks, checklists, shifts, handovers, fleet/buggy, courts, announcements).
Single hotel first, designed for future multi-hotel use. Turkish default, English optional.

## Status

Phase 2 (foundation), step 1 of 4:

- [x] Foundation database migration: tenancy, identity, roles, permissions, audit, RLS
- [x] RLS test suite for the foundation (20 checks)
- [x] CI workflow for database tests (app job activates once `package.json` exists)
- [ ] Next.js application scaffold (see CLAUDE.md, current task), design system, Turkish/English message catalogs
- [ ] Authentication (username + PIN, rate limiting) and tenant-aware authorization helpers
- [ ] Migration tooling skeleton (`migration/`) for the two legacy projects

## Repository layout

```
supabase/migrations/   ordered SQL migrations (source of truth for the schema)
supabase/tests/        RLS tests (plain SQL, run in CI)
docs/                  decisions and permission matrix
.github/workflows/     CI
```

## Rules

- No secrets in the repository. Copy `.env.example` to `.env.local` and fill it locally or in Vercel.
- The service-role key is server-only.
- Every new table: `hotel_id`, RLS enabled, explicit grants, composite foreign keys, tests.
- Every schema change is a new migration file. Never edit an applied migration.
- Never run anything against the legacy projects except read-only queries.
