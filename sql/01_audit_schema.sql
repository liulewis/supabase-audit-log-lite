-- supabase-audit-log-lite — 01_audit_schema.sql
-- Minimal, honest audit logging for Supabase Postgres.
-- Run in the Supabase SQL Editor (or psql) as the postgres role.
--
-- What it does: records every INSERT / UPDATE / DELETE on tables you
-- opt in to, with old/new row values (JSONB) and the acting user.
--
-- What it does NOT do (full kit): field-level diff, single-row restore,
-- retention/partitioning, tamper-resistance depth, admin UI.
--
-- Requires: Postgres 15+ (Supabase default). Tables need an `id` column
-- for the per-row history view to group by record.

-- 1. Isolated schema: keep the audit history out of the Data API.
create schema if not exists audit;

-- 2. The append-only log.
create table if not exists audit.audit_log (
  id           bigint generated always as identity primary key,
  table_schema text not null default 'public',
  table_name   text not null,
  record_id    text,               -- value of the row's `id` column, if any
  operation    text not null check (operation in ('INSERT', 'UPDATE', 'DELETE')),
  old_data     jsonb,              -- row before the change (NULL on INSERT)
  new_data     jsonb,              -- row after the change (NULL on DELETE)
  actor_id     uuid,               -- auth.uid() when the change came via PostgREST
  changed_at   timestamptz not null default now()
);

comment on table audit.audit_log is 'Append-only row-change history. Written only by the audit.log_change() trigger; never written by application code.';

-- 3. Indexes for the two questions people actually ask:
--    "what happened to this row?" and "what did this person do?"
create index if not exists audit_log_table_record_idx
  on audit.audit_log (table_schema, table_name, record_id, changed_at desc);
create index if not exists audit_log_actor_idx
  on audit.audit_log (actor_id, changed_at desc);
create index if not exists audit_log_changed_at_idx
  on audit.audit_log (changed_at desc);

-- 4. Lock it down: nobody writes through the API; authenticated users
--    can only read. (The full kit adds BEFORE UPDATE/DELETE + TRUNCATE
--    guards for tamper-resistance depth.)
alter table audit.audit_log enable row level security;
revoke all on audit.audit_log from anon, authenticated;
grant select on audit.audit_log to authenticated;

drop policy if exists audit_log_select on audit.audit_log;
create policy audit_log_select on audit.audit_log
  for select to authenticated using (true);
-- No INSERT / UPDATE / DELETE policies on purpose: the table is append-only
-- through RLS. Writes happen only inside the SECURITY DEFINER trigger below.

-- 5. The trigger function.
create or replace function audit.log_change()
returns trigger
language plpgsql
security definer
set search_path = audit, pg_temp
as $$
declare
  v_old jsonb := null;
  v_new jsonb := null;
  v_record_id text := null;
begin
  if (TG_OP = 'INSERT') then
    v_new := to_jsonb(NEW);
    v_record_id := v_new ->> 'id';
  elsif (TG_OP = 'UPDATE') then
    v_old := to_jsonb(OLD);
    v_new := to_jsonb(NEW);
    v_record_id := coalesce(v_new ->> 'id', v_old ->> 'id');
  elsif (TG_OP = 'DELETE') then
    v_old := to_jsonb(OLD);
    v_record_id := v_old ->> 'id';
  end if;

  insert into audit.audit_log
    (table_schema, table_name, record_id, operation, old_data, new_data, actor_id)
  values
    (TG_TABLE_SCHEMA, TG_TABLE_NAME, v_record_id, TG_OP, v_old, v_new, auth.uid());

  return coalesce(NEW, OLD);
end;
$$;

comment on function audit.log_change() is 'Row-level audit trigger. Attach with audit.enable_tracking(). actor_id is auth.uid() when the change comes through PostgREST as a signed-in user; it is NULL for service_role, Edge Functions, cron and direct SQL (the full kit adds per-transaction actor context).';

-- 6. Opt-in / opt-out helpers.
create or replace function audit.enable_tracking(p_table regclass)
returns void
language plpgsql
security definer
set search_path = audit, pg_temp
as $$
declare
  v_schema text;
  v_table  text;
begin
  select n.nspname, c.relname into v_schema, v_table
  from pg_class c join pg_namespace n on n.oid = c.relnamespace
  where c.oid = p_table;

  if v_schema = 'audit' then
    raise exception 'refusing to audit the audit schema itself (would recurse)';
  end if;

  execute format(
    'drop trigger if exists audit_log_trigger on %I.%I',
    v_schema, v_table);
  execute format(
    'create trigger audit_log_trigger
       after insert or update or delete on %I.%I
       for each row execute function audit.log_change()',
    v_schema, v_table);
end;
$$;

create or replace function audit.disable_tracking(p_table regclass)
returns void
language plpgsql
security definer
set search_path = audit, pg_temp
as $$
declare
  v_schema text;
  v_table  text;
begin
  select n.nspname, c.relname into v_schema, v_table
  from pg_class c join pg_namespace n on n.oid = c.relnamespace
  where c.oid = p_table;

  execute format(
    'drop trigger if exists audit_log_trigger on %I.%I',
    v_schema, v_table);
end;
$$;
