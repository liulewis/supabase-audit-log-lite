-- supabase-audit-log-lite — 04_uninstall.sql
-- Removes everything the Lite installed, INCLUDING all recorded history.
-- Run only if you want a clean slate. The audit triggers on your tables
-- are dropped automatically (CASCADE), because they depend on
-- audit.log_change().
--
-- If you only want to stop auditing one table, use instead:
--   select audit.disable_tracking('public.your_table');

drop schema if exists audit cascade;
