create schema if not exists private;
revoke all on schema private from public, anon, authenticated;

create table public.pages (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  title text not null check (length(btrim(title)) > 0),
  slug text not null check (length(btrim(slug)) > 0),
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, id),
  unique (user_id, slug)
);

create table public.cards (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  page_id uuid not null,
  title text not null check (length(btrim(title)) > 0),
  body text not null default '',
  kind text not null default 'task' check (kind in ('task', 'note')),
  status text not null default 'todo' check (status in ('todo', 'in_progress', 'done')),
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, id),
  unique (user_id, page_id, id),
  foreign key (user_id, page_id) references public.pages (user_id, id) on delete cascade
);

create table public.time_blocks (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  page_id uuid not null,
  card_id uuid,
  title text not null check (length(btrim(title)) > 0),
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  status text not null default 'planned'
    check (status in ('planned', 'in_progress', 'completed', 'cancelled')),
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, id),
  check (ends_at > starts_at),
  foreign key (user_id, page_id) references public.pages (user_id, id) on delete cascade,
  foreign key (user_id, page_id, card_id) references public.cards (user_id, page_id, id) on delete set null (card_id)
);

create table public.timer_sessions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  time_block_id uuid,
  status text not null default 'running' check (status in ('running', 'completed', 'cancelled')),
  started_at timestamptz not null default now(),
  ended_at timestamptz,
  duration_seconds integer,
  created_at timestamptz not null default now(),
  check (
    (status = 'running' and ended_at is null and duration_seconds is null)
    or (
      status <> 'running'
      and ended_at is not null
      and duration_seconds is not null
      and duration_seconds >= 0
    )
  ),
  check (ended_at is null or ended_at >= started_at),
  foreign key (user_id, time_block_id) references public.time_blocks (user_id, id) on delete set null (time_block_id)
);

create index pages_user_order_idx on public.pages (user_id, sort_order);
create index cards_page_order_idx on public.cards (user_id, page_id, sort_order);
create index time_blocks_page_start_idx on public.time_blocks (user_id, page_id, starts_at);
create index timer_sessions_user_created_idx on public.timer_sessions (user_id, created_at desc);
create unique index timer_sessions_one_running_per_user_idx
  on public.timer_sessions (user_id)
  where status = 'running';

create function private.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

create trigger pages_set_updated_at
before update on public.pages
for each row execute function private.set_updated_at();

create trigger cards_set_updated_at
before update on public.cards
for each row execute function private.set_updated_at();

create trigger time_blocks_set_updated_at
before update on public.time_blocks
for each row execute function private.set_updated_at();

alter table public.pages enable row level security;
alter table public.cards enable row level security;
alter table public.time_blocks enable row level security;
alter table public.timer_sessions enable row level security;

create policy "Users manage their pages"
  on public.pages for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

create policy "Users manage their cards"
  on public.cards for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

create policy "Users manage their time blocks"
  on public.time_blocks for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

create policy "Users manage their timer sessions"
  on public.timer_sessions for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

grant select, insert, update, delete on public.pages to authenticated;
grant select, insert, update, delete on public.cards to authenticated;
grant select, insert, update, delete on public.time_blocks to authenticated;
grant select, insert, update, delete on public.timer_sessions to authenticated;

create function private.seed_planner_data(p_user_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_today_page_id uuid;
  v_later_page_id uuid;
  v_priority_card_id uuid;
  v_start timestamptz := now() - interval '30 minutes';
  v_end timestamptz := now() + interval '30 minutes';
  v_time_block_id uuid;
begin
  if exists (select 1 from public.pages where user_id = p_user_id) then
    return;
  end if;

  insert into public.pages (user_id, title, slug, sort_order)
  values (p_user_id, 'Today', 'today', 0)
  returning id into v_today_page_id;

  insert into public.pages (user_id, title, slug, sort_order)
  values (p_user_id, 'Later', 'later', 1)
  returning id into v_later_page_id;

  insert into public.cards (user_id, page_id, title, body, kind, status, sort_order)
  values (
    p_user_id, v_today_page_id, 'Choose one priority',
    'Keep the day focused by starting with the most important task.',
    'task', 'in_progress', 0
  )
  returning id into v_priority_card_id;

  insert into public.cards (user_id, page_id, title, body, kind, status, sort_order)
  values
    (p_user_id, v_today_page_id, 'Plan a short break', 'Step away between focused work blocks.', 'note', 'todo', 1),
    (p_user_id, v_later_page_id, 'Capture your next idea', 'Add tasks and notes here when they come up.', 'note', 'todo', 0);

  insert into public.time_blocks (
    user_id, page_id, card_id, title, starts_at, ends_at, status, sort_order
  )
  values (
    p_user_id, v_today_page_id, v_priority_card_id, 'Focused work',
    v_start, v_end, 'in_progress', 0
  )
  returning id into v_time_block_id;

  insert into public.timer_sessions (
    user_id, time_block_id, status, started_at
  )
  values (p_user_id, v_time_block_id, 'running', now() - interval '5 minutes');
end;
$$;

revoke all on function private.seed_planner_data(uuid) from public, anon, authenticated;

create function private.seed_planner_data_for_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform private.seed_planner_data(new.id);
  return new;
end;
$$;

revoke all on function private.seed_planner_data_for_new_user() from public, anon, authenticated;

create trigger seed_planner_data_on_signup
after insert on auth.users
for each row execute function private.seed_planner_data_for_new_user();

select private.seed_planner_data(id) from auth.users;
