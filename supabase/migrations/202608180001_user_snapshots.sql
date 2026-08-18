create table if not exists public.user_snapshots (
  user_id uuid primary key references auth.users(id) on delete cascade,
  payload jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);

alter table public.user_snapshots enable row level security;

drop policy if exists "users can read their own nutrition data" on public.user_snapshots;
drop policy if exists "users can create their own nutrition data" on public.user_snapshots;
drop policy if exists "users can update their own nutrition data" on public.user_snapshots;
drop policy if exists "users can delete their own nutrition data" on public.user_snapshots;

create policy "users can read their own nutrition data"
on public.user_snapshots for select
to authenticated
using ((select auth.uid()) = user_id);

create policy "users can create their own nutrition data"
on public.user_snapshots for insert
to authenticated
with check ((select auth.uid()) = user_id);

create policy "users can update their own nutrition data"
on public.user_snapshots for update
to authenticated
using ((select auth.uid()) = user_id)
with check ((select auth.uid()) = user_id);

create policy "users can delete their own nutrition data"
on public.user_snapshots for delete
to authenticated
using ((select auth.uid()) = user_id);

grant select, insert, update, delete on public.user_snapshots to authenticated;
