-- Apply after 20261207000100_scan_history.sql. Safe to rerun.
-- No data deletion; RLS and Storage policies remain unchanged.
begin;
alter table public.scan_history
  drop constraint if exists scan_history_confidence_check;
alter table public.scan_history
  add constraint scan_history_confidence_check
  check (confidence >= 0.50 and confidence <= 1);
commit;
