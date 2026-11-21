-- OASIS Supabase hardening: least privilege, bounded telemetry, append-only events.
alter table public.oasis_status alter column root_path drop not null;

alter table public.oasis_status
    add constraint oasis_status_memory_percent_ck check (memory_used_percent between 0 and 100) not valid,
    add constraint oasis_status_memory_state_ck check (memory_state in ('Healthy','Warning','Danger','Critical')) not valid,
    add constraint oasis_status_memory_bounds_ck check (free_mib >= 0 and total_mib > 0 and free_mib <= total_mib) not valid;

alter table public.oasis_events
    add constraint oasis_events_domain_ck check (domain in ('Guardian','Sentinel','Bridge','Phoenix','Installer')) not valid,
    add constraint oasis_events_payload_object_ck check (jsonb_typeof(payload) = 'object') not valid,
    add constraint oasis_events_name_nonempty_ck check (length(trim(event_name)) > 0) not valid;

revoke all on table public.oasis_status from public, anon, authenticated;
revoke all on table public.oasis_events from public, anon, authenticated;
grant select, insert, update on table public.oasis_status to service_role;
grant select, insert on table public.oasis_events to service_role;

create or replace function public.reject_oasis_event_mutation()
returns trigger
language plpgsql
security invoker
set search_path = pg_catalog, public
as $$
begin
    raise exception 'oasis_events is append-only; UPDATE and DELETE are prohibited';
end;
$$;

drop trigger if exists oasis_events_append_only on public.oasis_events;
create trigger oasis_events_append_only
before update or delete on public.oasis_events
for each row execute function public.reject_oasis_event_mutation();

revoke all on function public.reject_oasis_event_mutation() from public, anon, authenticated;
grant execute on function public.reject_oasis_event_mutation() to service_role;
revoke all on function public.oasis_ping() from public, anon, authenticated;
grant execute on function public.oasis_ping() to service_role;