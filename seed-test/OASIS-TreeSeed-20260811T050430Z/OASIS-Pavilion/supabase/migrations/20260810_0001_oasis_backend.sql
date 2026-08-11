create extension if not exists pgcrypto;

create table if not exists public.oasis_status (
    machine_name text primary key,
    root_path text not null,
    collected_utc timestamptz not null,
    updated_utc timestamptz not null default now(),
    memory_used_percent numeric(5,2) not null,
    memory_state text not null,
    free_mib integer not null,
    total_mib integer not null,
    guardian_verdict text,
    sentinel_verdict text,
    bridge_verdict text
);

create table if not exists public.oasis_events (
    id uuid primary key default gen_random_uuid(),
    machine_name text not null,
    domain text not null,
    event_name text not null,
    payload jsonb not null,
    created_utc timestamptz not null default now()
);

create index if not exists oasis_events_machine_created_idx on public.oasis_events (machine_name, created_utc desc);

alter table public.oasis_status enable row level security;
alter table public.oasis_events enable row level security;

drop policy if exists "service role manages oasis status" on public.oasis_status;
create policy "service role manages oasis status"
on public.oasis_status
for all
using (auth.role() = 'service_role')
with check (auth.role() = 'service_role');

drop policy if exists "service role manages oasis events" on public.oasis_events;
create policy "service role manages oasis events"
on public.oasis_events
for all
using (auth.role() = 'service_role')
with check (auth.role() = 'service_role');

create or replace function public.oasis_ping()
returns table (status text, live_utc timestamptz)
language sql
stable
as $$
    select 'ok'::text, now();
$$;