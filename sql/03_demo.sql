-- supabase-audit-log-lite — 03_demo.sql
-- A 2-minute demo on throwaway data. Run after 01 + 02.
-- It answers the question the kit exists for: "who deleted this row?"
--
-- NOTE: actor_id will be NULL here, because the SQL Editor runs as
-- postgres, not as a signed-in app user. In your app, changes made
-- through PostgREST by a logged-in user record their auth.uid().

-- A demo table.
create table if not exists public.demo_customers (
  id    bigint generated always as identity primary key,
  name  text not null,
  email text not null,
  plan  text not null default 'free'
);

-- Turn auditing on for it.
select audit.enable_tracking('public.demo_customers');

-- Make some changes, as your app would.
insert into public.demo_customers (name, email, plan)
values ('Ada Lovelace', 'ada@example.com', 'pro');

update public.demo_customers
set plan = 'team'
where email = 'ada@example.com';

delete from public.demo_customers
where email = 'ada@example.com';

-- "Who deleted this row?"
select
  changed_at,
  operation,
  actor_id,
  old_data,
  new_data
from audit.v_row_history
where table_name = 'demo_customers'
order by changed_at desc;

-- Clean up the demo table (keeps the audit history, so you can
-- keep querying it). To remove everything, run 04_uninstall.sql.
drop table if exists public.demo_customers;
