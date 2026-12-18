-- Existing accounts are populated by the migration. New accounts are seeded on signup.
select private.seed_planner_data(id) from auth.users;
