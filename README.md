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
