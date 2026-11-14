-- supabase-audit-log-lite — 02_views.sql
-- Two read views: history of one row, and activity of one person.
-- Run after 01_audit_schema.sql.
--
-- security_invoker = true matters: without it, a view owned by postgres
-- would bypass RLS on audit.audit_log. With it, the querying user's
-- permissions apply, so the SELECT-only policy is enforced.

create or replace view audit.v_row_history
with (security_invoker = true) as
select
  id,
  table_schema,
  table_name,
  record_id,
  operation,
  actor_id,
  changed_at,
  old_data,
  new_data
from audit.audit_log;

create or replace view audit.v_actor_activity
with (security_invoker = true) as
select
  actor_id,
  table_schema,
  table_name,
  operation,
  count(*) as change_count,
  min(changed_at) as first_change,
  max(changed_at) as last_change
from audit.audit_log
group by actor_id, table_schema, table_name, operation;

grant select on audit.v_row_history, audit.v_actor_activity to authenticated;

-- Examples:
--
-- Who changed this row, and what did it look like before?
--   select changed_at, operation, actor_id, old_data, new_data
--   from audit.v_row_history
--   where table_name = 'customers' and record_id = '42'
--   order by changed_at desc;
--
-- What did one person do today?
--   select table_name, operation, change_count, last_change
--   from audit.v_actor_activity
--   where actor_id = '00000000-0000-0000-0000-000000000000'
--     and last_change >= now() - interval '1 day'
--   order by last_change desc;
