-- Bismillah Constructions — schema migration 0009.
--
-- Local schema v24: every transaction carries the number the operator sees
-- in forms and ledgers (`voucher_no`), plus `voucher_id`, which groups the
-- transactions of one voucher (a desktop Material sheet saved in one go).
-- Each device numbers its own new transactions and repairs any clash after
-- a pull, so no server-side sequence is involved.
--
-- Apply this once via Supabase Dashboard → SQL Editor → New Query BEFORE the
-- next sync from an updated app build: until then the server rejects the new
-- columns and journal entries stop syncing. Idempotent — safe to re-run.
-- Every device must run the updated app, since an older build can't store
-- the new columns it pulls.

ALTER TABLE journal_entries
  ADD COLUMN IF NOT EXISTS voucher_no integer,
  ADD COLUMN IF NOT EXISTS voucher_id text;

CREATE INDEX IF NOT EXISTS idx_je_tenant_voucher_no
  ON journal_entries (tenant_id, voucher_no);
