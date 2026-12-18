# disciple.n api

## Supabase planner API

Initialize/link this project with the Supabase CLI if needed, then apply the
migrations with `supabase db push`. The schema exposes
`pages`, `cards`, `time_blocks`, and `timer_sessions` through Supabase's REST API.
Each table is protected by row-level security so signed-in users can only access
their own records. Use the user's Supabase access token and include `user_id` when
inserting rows.

Pages and cards include `sort_order` for stable vertical ordering. A card belongs
to a page; a time block belongs to a page and can optionally reference one of its
cards. Timer sessions can reference a time block. Only one running timer session
per user is allowed; its elapsed time can be displayed from `started_at`, and
`ended_at` plus `duration_seconds` are recorded when it is stopped.

New sign-ups and existing accounts receive sample `Today` and `Later` pages,
example cards, an active focused-work block, and a running timer. The migration
seeds existing accounts, and `supabase/seed.sql` can be used to seed them again
without duplicating existing planner data.

## Deployment

The GitHub Actions workflow applies pending migrations to one Supabase project
on every push to `main`. It can also be run from the Actions tab or with
`gh workflow run deploy-supabase.yml --ref main`. Manual deployments from other
branches are skipped. The workflow does not run `supabase/seed.sql`.

Configure these repository secrets under **Settings > Secrets and variables >
Actions** before deploying:

- `SUPABASE_ACCESS_TOKEN`: a Supabase personal access token with access to the project.
- `SUPABASE_PROJECT_REF`: the target project's reference ID.
- `SUPABASE_DB_PASSWORD`: the target project's database password.

The target database's migration history must match this repository. Back up
production and review migration SQL before merging; the initial migration also
adds sample planner data for existing users. Deployments are serialized and do
not automatically roll back.
