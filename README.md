# Supabase Audit Log Lite

A minimal, honest audit log for Supabase Postgres: know **who changed what, when** — including *who deleted this row*.

## Why this exists

Supabase's official audit extension, `supa_audit`, is **archived and unmaintained** (verified November 2026: GitHub shows "Public archive", 670 stars, 45 forks). The remaining built-in options don't answer the question:

- **pgAudit** logs *which SQL ran* — it does not store old/new row values.
- **Auth Audit Logs** record logins and sign-ups, not data changes.
- **Platform Audit Logs** record Dashboard actions, not app data changes.

So when a customer asks "who deleted my order?", or you need to prove what changed for compliance, there is no maintained, ready-made answer. This Lite is the smallest correct piece of one.

## Quickstart (5 minutes)

Run these in the Supabase SQL Editor, in order:

1. `sql/01_audit_schema.sql` — creates the `audit` schema, the append-only `audit_log` table, the trigger function, and `enable_tracking()`.
2. `sql/02_views.sql` — two query views: history of one row, activity of one person.
3. Turn auditing on for the tables you care about:

```sql
select audit.enable_tracking('public.customers');
select audit.enable_tracking('public.orders');
```

4. See it work:

```sql
-- Who changed this row, and what did it look like before?
select changed_at, operation, actor_id, old_data, new_data
from audit.v_row_history
where table_name = 'customers' and record_id = '42'
order by changed_at desc;
```

Or run `sql/03_demo.sql` for a 2-minute demo on throwaway data.

## What Lite records

Every `INSERT`, `UPDATE` and `DELETE` on a tracked table writes one row to `audit.audit_log` with: table, record id, operation, `old_data` / `new_data` as JSONB, the acting user's `auth.uid()`, and a timestamp. The table lives in its own `audit` schema (not exposed through the Data API), RLS is on, and authenticated users get `SELECT` only — there is deliberately no write policy, so the log is append-only through the API.

## Honest limitations — what Lite does NOT do

- **No field-level diff.** Lite stores the full old/new row; the full kit shows only the fields that changed.
- **No single-row restore.** Restoring a deleted row correctly (foreign keys, unique keys, concurrency) is the hardest part and is not in Lite.
- **No retention management.** The log only grows. Watch your 500 MB free-tier database; the full kit adds partitioning and scheduled cleanup.
- **No tamper-resistance depth.** Lite relies on RLS + no write policy. It does *not* include `BEFORE UPDATE/DELETE` guards, `TRUNCATE` protection, or the audit-schema isolation hardening of the full kit.
- **No admin UI.** You query with SQL; the full kit ships a small dashboard.
- **No actor for non-app writes.** `actor_id` is `auth.uid()` when the change comes through PostgREST as a signed-in user. Writes from `service_role`, Edge Functions, cron or direct SQL record `NULL` in Lite; the full kit adds per-transaction actor context.
- **TRUNCATE is not captured.** Row-level triggers don't fire on `TRUNCATE`.
- **Tables need an `id` column** for per-row history grouping.
- **High-write tables need care.** Every change costs one extra insert; the archived `supa_audit` README warned against enabling it on tables above ~3k ops/sec, and the same applies here — exclude event streams and chat messages, or sample them.

## Full kit (presale)

The full **Supabase Postgres Audit Log Kit** adds diff views, single-row restore, retention governance, tamper-resistance depth, the admin UI, and actor context for background jobs.

> **Presale — $29 (launch price, then $39):** [Supabase Postgres Audit Log Kit (Presale) on Gumroad](https://franklinlewis711.gumroad.com/l/audit-log-kit)

## Uninstall

`sql/04_uninstall.sql` removes everything, including all recorded history. To stop auditing one table only: `select audit.disable_tracking('public.your_table');`

## License

MIT. See [LICENSE](LICENSE).
