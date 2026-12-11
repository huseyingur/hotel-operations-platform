# Decisions

| Topic | Decision |
|---|---|
| Rebuild | Complete rebuild, new repo, new Supabase project; old projects untouched until cutover is approved |
| Languages | Turkish default, English optional per user; identifiers in English |
| Shifts | A 08-16, B 16-24, C 24-08 (core: tasks, handovers); D 12-20, E 09-18, F 10-18, M 18-02 (staffing). Overtime = two assignments (A+D, D+B, A+F). Handovers only at A/B/C boundaries |
| Scope v1 | Tasks, checklists, shifts (manual + Excel import), handovers, announcements, people/permissions, reports, fleet (buggy), courts, lightweight leave requests |
| Deferred | BEO groups, operations board, reservations data module (data archived), onboarding, wiki, training |
| Dropped | Task level / staff "power" and plan-based auto-assignment |
| Identity | One identity per person across hotel and buggy apps; hotel PIN is used everywhere |
| Roles | A member can hold several roles (e.g. staff + buggy_driver); permissions come from roles |
| Hosting | Hobby project: GitHub Codespaces + cloud Supabase, Vercel for the app; recurrence and dispatch jobs run in pg_cron |
| Cutover | No date; scheduled only after validation passes |
