# Orientation for AI assistants

Short notes that complement [README.md](README.md), [TECHNICAL.md](TECHNICAL.md)
and [USER_MANUAL.md](USER_MANUAL.md). Read those first — this file
captures the load-bearing decisions and the things that look weird
but are deliberate.

> **This file alone is not a rebuild spec.** It is the *why* layer.
> To recreate the app from scratch you need, in order:
> [TECHNICAL.md](TECHNICAL.md) (data model, schema §12, account chart,
> recognition math), [README.md](README.md) (feature scope + stack),
> [USER_MANUAL.md](USER_MANUAL.md) (intended behaviour), and then this
> file to avoid re-introducing the bugs already designed out. Skip any
> one of them and you will rebuild the shape but miss the invariants.

---

## What this project is

A Flutter + SQLite double-entry construction-accounting app for a
**single operator** (no auth, no roles, no multi-tenant logic inside
the app). The whole user model is "one person running multiple
construction projects". Offline-first; optional Supabase cloud sync
for multi-device use.

**Repo layout:** the Flutter app lives at the **repository root** —
`lib/`, `android/`, `windows/`, `test/`, `pubspec.yaml` are all top-level.
Two shipped platforms now: **Android** (phone) and **Windows** (desktop).
`ios/`, `macos/`, `linux/`, `web/` are not present; `flutter create .
--platforms=…` regenerates any of them if ever needed.

**`lib/` is split by platform:**

- `lib/shared/` — platform-agnostic **`core/`**, **`data/`**, **`providers/`**.
  All business logic, the ledger, models, DB, sync, providers. Imported by
  both UIs. Pure Dart (no `package:flutter/*` in repositories).
- `lib/mobile/` — the **Android** UI: `app.dart` + `features/` (bottom-nav
  `HomeScreen`, the mobile screens). Entrypoint `lib/main.dart` (initialises
  Supabase + cloud sync).
- `lib/desktop/` — the **Windows** UI: `desktop_app.dart`, `desktop_shell.dart`
  (retractable left `NavigationRail` with the same five destinations as the
  phone: Dashboard, Transactions, Manage, Reports [admin], Settings),
  `desktop_theme.dart` (boxy Win-10 look), `tabs/` (one per rail
  destination, each a `TabScreenHost` whose sub-tabs wrap into an aligned
  grid and embed shared/mobile screens), `screens/` (desktop-only screens:
  the multi-row Material expense sheet), `widgets/`. Entrypoint
  `lib/main_desktop.dart` — **local-only: no Supabase, no cloud sync**
  (`SyncService` is inert because `SUPABASE_URL`/`ANON_KEY` aren't defined in
  the desktop build; `syncNow()` returns immediately).

The desktop UI **reuses** the shared providers and the mobile feature/report
screens (embedded inside the rail tabs), so business logic and reports have
one source of truth across both platforms.

**Imports are `package:` absolute** (`package:bismillah_constructions/…`),
enforced by the `always_use_package_imports` lint — so files can move between
`shared/ mobile/ desktop/` without churning `../../` relative paths.

Build the desktop app / installer via `scripts/build_windows.ps1`
(`flutter build windows --release --target lib/main_desktop.dart`, then Inno
Setup `installer/bismillah.iss`).

---

## Load-bearing invariants — break these and the app stops working

1. **Every ledger write goes through `LedgerRepository._post()`.** Two
   rows per transaction, sharing a `transaction_id`. Direct DB writes
   to `journal_entries` are forbidden. `_post` also writes the
   `change_log` "create" audit row (see invariant 6) inside the same
   transaction.
2. **`incomeFigures()` is the only source of truth for P&L.** The
   dashboard, Income Statement, BvA banner and Monthly P&L Trend all
   consume it. Changing recognition logic here changes the whole app.
3. **Soft delete via `is_deleted = 1`**, then mirror on
   `material_inventory` rows that share the `transaction_id` (v13
   linkage). The Material Price Trend and Budget vs Actual rely on
   that mirror. Since v17, `material_inventory.quantity` / `.rate`
   are nullable (a buy can be logged without a quantity); rows with
   a null quantity are excluded from the Material Price Trend.
4. **Time-of-day boundary handling.** Date filters use
   `created_at >= from` and `created_at < (to + 1 day)` everywhere —
   `<= to` would exclude everything after midnight on the `to` day.
   If you add a new windowed query, copy the pattern (see
   `accountBalance`).
5. **`postLabourPayment` smart settle (legacy).** Pays the outstanding
   wage credit first before booking a new direct labour cost. No UI
   creates labour entries any more, but editing a legacy labour entry
   still goes through it — don't "simplify" it.
6. **`change_log` records creation too, not just edits/deletes.**
   `_post` logs a `ChangeAction.create` for every transaction;
   `createProject/createSupplier/createBank` log one for the entity.
   The payload lives in `new_data`. The Activity Log screen decodes
   `original_data ?? new_data`. Any exhaustive `switch` over
   `ChangeAction` must handle `create` (there are three:
   `constants.dart` label, and `_iconFor`/`_tintFor` in
   `change_log_screen.dart`).

---

## Non-obvious design decisions

- **Every project is treated the same; profit = received − spent.** The
  With-Material / Labour-Rate split, the Labour-Rate service fee, and
  project close (Mark as Closed / Reconcile & Archive and its gates) were
  removed on request — the operator knows which job is which. Revenue is
  net Project Revenue credits; there are no customer deposits and no loss
  provision. What a project owes shows as a receivable (FIFO), what we owe
  suppliers as a payable. The budget is a planning figure that only drives
  the at-risk warning. `projects.model` / `projects.status` /
  `service_fee_*` columns still exist (NOT NULL locally and on Supabase);
  `Project.toMap` writes constants and nothing reads them. Legacy
  service-fee rows still count as income and can still be edited.
- **Net Worth balance sheet, no equity plug.** `Assets − Liabilities
  = Net Worth`. Cumulative recognized profit is a cross-check memo,
  not an equity line. Net Worth and Accumulated Profit can diverge
  while projects are in progress and converge as they close.
- **`agingProjectReceivables` is FIFO over the entire ledger**, not a
  per-invoice table. We walk costs and revenue credits in time order
  per project, banking prepayments to consume later costs before they
  queue as "owed". That's why dropping the Customer entity was viable.
- **Monthly P&L Trend uses cumulative deltas** of `incomeFigures(to:)`
  snapshots, so it always reconciles with the lifetime Income Statement.
- **Labour was removed on request; contractors are materials.** Labour
  is a lump sum agreed outside the app and paid weekly, so each payment
  is a cash Material Buy (counter purchase) of a material type named after
  the contractor; the Material Trial Balance then shows the total paid per
  contractor per project. No labour picker entry, no desktop Labour sheet,
  no Labour Types screen, no Labour Supplier Ledger. `TxnKind.labourPayment`
  / `labourCredit`, `Accounts.labourCosts`, `postLabour*`, the
  `labour_types` table and `incomeFigures().labCosts` all stay so legacy
  rows still count, render ("Labour Costs (legacy)", hidden when zero) and
  edit from History. Legacy labour payables are paid with a normal
  Supplier Payment (same `supplierPayables` account).
- **Supplier `category` is dead in the UI — never a ledger input.** With
  labour gone, every picker and the Supplier Ledger list every supplier,
  and the category selector was removed from the supplier sheet (an
  existing value is preserved on edit). The column still exists locally
  and on Supabase; `SupplierCategory` stays for decoding.
- **The desktop Material sheet posts row by row, not atomically.** It
  (`desktop/screens/expense_sheet_screen.dart`, logic in
  `shared/data/services/expense_sheet_service.dart`) replaces the single
  Material Buy form on desktop. Each row goes through the canonical
  `post*` method (so invariants 1 and 3 hold), but `_post` opens its own SQL transaction and sqflite can't nest
  them, so a sheet can't be one transaction. Instead every row is validated
  before anything posts, and on a mid-sheet failure the saved rows keep
  their transaction ids in the grid (and the sheet its `voucher_id`), so a
  retry updates them instead of double-posting. Rows get timestamps
  1 ms apart (clamped to the chosen day) so ledger order = sheet order,
  which FIFO aging depends on. Memo text comes
  from `shared/core/txn_memo.dart`, shared with the single form; editing
  reads the operator's note back out with `materialNoteFromMemo` so a
  re-save doesn't wrap the memo twice. A saved sheet is one voucher (one
  number); its record bar reopens it, and saving updates changed rows,
  soft-deletes removed ones and posts added ones under the same number.
  Editing a saved entry from History still opens the single form. Rows default to
  **on credit**; the wallet picker only appears once the row's Cash box is
  ticked. Supplier, material type and wallet can be quick-added from the
  row ("+").
- **Transaction numbers (v24) are per voucher, handed out per device.**
  `journal_entries.voucher_no` is the number the operator sees in forms,
  History and every ledger; `voucher_id` groups the transactions of one
  voucher (a desktop Material sheet; otherwise it equals `transaction_id`).
  `_post` assigns `MAX+1` inside its SQL transaction (or the voucher's
  existing number), `updateTransaction` keeps it, deletes leave gaps. There
  is no server sequence, so two offline devices can both hand out N:
  `repairVoucherNumbers()` runs after every pull and renumbers every
  voucher but the smallest `voucher_id` — the same choice on every device,
  and the bump trigger pushes the fix, so they converge. It also numbers
  rows pulled without one. Every form has an Access-style record bar
  (`common/record_navigator.dart`) stepping through its own kind
  (`voucherIndex()` + `txnFormFamily`); typing a number of another kind
  offers to open it in its own form. Opening balances and reversals are
  numbered but have no form.
- **Saved records open locked.** A form or Material sheet showing a saved
  transaction is read-only (`AbsorbPointer` + `ExcludeFocus`, so neither
  clicks nor Tab reach a field) until Edit is pressed, and saving an edit
  asks "Do you want to change…?" first. History asks the same before a soft
  delete or a reversal. Deliberate friction requested by the operator —
  don't streamline it away.
- **Wallet names come from `banks`, not the chart.** `Accounts.byId` only
  knows fixed accounts; `walletNamesProvider` registers user wallet names
  into it. A screen printing account names must watch that provider or it
  shows a wallet's raw id.
- **Material Buy's Cash box picks credit vs counter.** Unticked = on
  credit from the supplier; ticked = counter purchase from a wallet (no
  supplier). The form still handles legacy labour kinds for editing: its
  Cash box (locked when editing) maps `_k` to `labourPayment` /
  `labourCredit`. Quick-add dialogs live in
  `mobile/features/common/quick_add.dart`, shared with the desktop sheet.
- **WhatsApp-on-transaction is a deep link, not an API.** After a
  transaction saves, `_maybePromptWhatsApp` offers to open WhatsApp
  (`wa.me/<number>?text=…` via `url_launcher`) pre-filled to the
  **counterparty** — the supplier (its `phone`) for material /
  supplier-pay, or the project (its `whatsapp`) for a receipt. No
  counterparty (transfer, personal draw, counter purchase) → no
  prompt. No number on file → silently skipped (the number is
  *optional*, not mandatory). There is no WhatsApp Business API and no
  auto-send — the operator taps send in WhatsApp. Number normalization
  (`core/whatsapp.dart`) defaults to Pakistan (+92).
- **Cloud sync is last-write-wins; Supabase is the source of truth.**
  Pull upserts by id: a new id inserts; an existing id is overwritten
  only when the server row's `updated_at` is strictly newer
  (`serverTimestampIsNewer` — parses both sides to instants because
  server rows use `+00:00`/micros and local rows use `Z`/millis). So
  edits and soft-deletes propagate across devices, and it's still fully
  offline-capable. `updated_at` is **client-authoritative** — the
  server-side auto-bump trigger is dropped (migration 0005) so a
  re-pushed pulled row can't ping-pong its timestamp. Trade-off: the
  same record edited on two devices while both are offline resolves to
  whichever syncs with the later timestamp (the other edit is lost) —
  acceptable for a single operator; bulletproofing would need per-field
  merge / a dirty flag, which is overkill here.
- **Pull is fault-tolerant AND self-healing per row.** A pulled child row
  whose FK parent isn't present locally (child synced before/without its
  parent — cross-device timing, or a parent that only ever lived on one
  device and never pushed) would otherwise throw and roll back the *entire*
  page transaction out of `syncNow`, so one orphan aborts a whole re-pull.
  `_pullTable` catches `SQLITE_CONSTRAINT_FOREIGNKEY` (787) per row (a
  caught constraint error rolls back only its own statement, so the rest
  commit) and **buffers the row in the local-only `pending_pull` table**
  (v20). Every `syncNow` runs `_flushPending()` *after* the pulls, so the
  moment the parent lands the child re-inserts automatically — no manual
  re-pull. Retries are bounded (`_maxOrphanAttempts`); a row that never
  resolves is dropped with a Recent-Errors note pointing at **Re-push
  everything**. Within a single pull, parents are always pulled before
  children (fixed `_kSyncTables` order), so the ONLY way to orphan is a
  parent absent from the server — fixed by re-pushing from the device that
  owns it (`SyncService.fullRepush()` → `resetPushCursors()`). Non-FK
  errors still propagate. `pending_pull` is never synced to Supabase.
- **Push completeness self-heals; the time cursor is a lossy optimization.**
  Push sends rows where `updated_at > pushCursor`, which silently misses a
  row created before sync started or under an old tenant (its `updated_at`
  is already behind the cursor) — that stranded row then orphans its
  children on other devices. Two automatic guards close this: (1)
  `ensureTenantId()` calls `resetPushCursors()` whenever the tenant
  *changes*, so every local row re-uploads under the new tenant; (2)
  `syncNow` runs a one-time-per-install backfill (`_ensurePushBackfill`,
  keyed by `_pushBackfillMarker` in `app_settings`) that resets push
  cursors once after upgrade. Both just force a full re-push; upserts are
  idempotent so it's safe. Bump `_pushBackfillMarker` to trigger a fresh
  one-time backfill on every install.
- **Duplicate suppliers merge, they don't delete.** Cross-device double
  entry can create two supplier rows for one real party.
  `mergeSuppliers(keepId, duplicateIds)` re-points every `journal_entries`
  / `material_inventory` row onto the kept id and archives the rest — no
  ledger recomputation because payables are scoped by `supplier_id`. UI:
  `parties/duplicate_suppliers_screen.dart`, reached from the Suppliers
  screen's merge-duplicates app-bar action.
- **Tenant identity is baked into the build (`SUPABASE_TENANT_ID`).**
  `ensureTenantId()` returns the build-time `SupabaseConfig.tenantId`
  when set, so **every install of the operator's APK shares one tenant**
  and sync works from first launch — no login, no per-install random
  tenant, no manual Tenant-ID copying. Only when the define is empty
  (e.g. tests) does it fall back to generate-a-random-UUID-once.
  Historically the random-per-install behaviour caused **tenant
  fragmentation** (reinstalling orphaned data under a new tenant) — the
  #1 support issue the baked tenant fixes. Settings → Cloud Sync → **Sync
  diagnostics** (`SyncService.diagnostics()`) shows per-table `local /
  cloud(this tenant) / all(every tenant)` counts to spot any legacy
  fragmentation, and **Re-pull everything** (`fullRepull()` →
  `resetPullCursors()`) safely re-downloads under the current tenant. To
  merge legacy fragmented data, re-tag every synced table's `tenant_id`
  on the server to the one baked value.
- **Operational-memory layer (v14) sits beside the ledger, not in it.**
  `notes` and `follow_ups` never post journal entries — they never
  touch P&L or the balance sheet. `change_log` is backward-looking
  audit (now including creates).
- **Cash Runway is a derived signal, not a stored value.** `days =
  liquid cash ÷ average daily burn` over the active spending window;
  green ≥ 30d, yellow 15–30d, red < 15d. Recomputed live off
  `ledgerVersionProvider`.
- **OS text scale is clamped to 1.3×** in `app.dart`'s `MaterialApp.builder`
  so a phone set to a large font / display size can't blow fixed rows
  and cards out of shape. The New Transaction / Manage / Reports tiles
  are also intentionally single-line (no descriptive subtitle) for the
  same reason.

---

## Things that are deliberately missing

- **No customer entity.** v16 removed it. Projects are the only
  counterparty, and "receivables" means under-funded projects (FIFO
  over the cost queue), not customer invoices.
- **No user accounts / login.** Single operator. Supabase sync scopes
  data by a fixed `tenant_id` baked into the build (`SUPABASE_TENANT_ID`),
  not a per-user JWT. RLS is open; the APK's privacy is the security
  boundary. (A real login — Supabase Auth keyed to `auth.uid()` — is the
  upgrade path if data ever needs actual protection or multiple users.)
- **No automatic crash reporting.** `core/error_reporter.dart` keeps
  the last 100 errors in memory and surfaces them via Settings →
  Recent Errors. The user copy-pastes them into WhatsApp.
- **No invoicing / quotes / payslips.** This is an accounting app for
  the owner, not a customer-facing system. The WhatsApp prompt sends a
  plain-text confirmation, not a formatted invoice.

---

## Where things live

- **Chart of accounts** — `lib/shared/core/constants.dart` → `Accounts`.
  Also holds the `ChangeAction` enum.
- **Single ledger writer** — `lib/shared/data/repositories/ledger_repository.dart`.
- **Result classes** — same file's `part` — `ledger_repository_models.dart`.
- **Provider barrel** — `lib/shared/providers/providers.dart` re-exports every
  provider. Always import the barrel, not the split files.
- **AccountSummary** — `lib/shared/providers/account_summary.dart`. Every
  derived dashboard number.
- **Cash Runway** — `lib/shared/providers/cash_runway.dart`.
- **Entities + operational memory** — `entity_repository.dart` owns
  suppliers, banks, projects (incl. `whatsapp`), material (and legacy labour) type defs, counter entities,
  notes, follow-ups, the `change_log` writer (`logChange`), and the
  cloud-sync cursors (incl. `resetPullCursors` / `resetPushCursors`).
- **Searchable pickers** — `lib/mobile/features/common/searchable_dropdown.dart`
  (`SearchableDropdown<T>`, a type-ahead `DropdownMenu` wrapped in a
  `FormField` so `Form.validate()` still fires, with external-value sync)
  replaces every entity `DropdownButtonFormField`;
  `lib/mobile/features/common/searchable_list.dart` (`SearchableList<T>`) is the
  search-box-over-a-filtered-list used by the entity-management and
  ledger-picker screens. Always reach for these, not a bare dropdown/list.
- **Error reporting** — `lib/shared/core/error_reporter.dart`. Note the
  SnackBar's "Details" dialog opens through `ErrorReporter.navigatorKey`
  (wired to `MaterialApp.navigatorKey` in `app.dart`), **not** the
  ScaffoldMessenger context — the messenger sits above the Navigator, so
  `showDialog` off it throws "No Navigator widget found".
- **WhatsApp deep-link helper** — `lib/shared/core/whatsapp.dart`
  (`normalizeWhatsAppNumber`, `launchWhatsApp`). The post-transaction
  prompt lives in `transaction_form_screen.dart`.
- **Backup / restore** — `lib/shared/data/services/backup_service.dart`; UI in
  `settings/backups_list_screen.dart` and `common/restore_gateway.dart`.
- **Migrations** — `lib/shared/data/db/local_db.dart` `_migrate`. v1..v24
  (v20 = the local-only `pending_pull` orphan-retry buffer; v23 = ISO `updated_at` on insert;
  v24 = transaction numbers `voucher_no` / `voucher_id`, backfilled in ledger order).
- **Cloud sync** — `lib/shared/data/sync/sync_service.dart` (`syncNow`,
  `fullRepull`, `fullRepush`, `diagnostics`, `SyncTableDiag`, plus the
  `pending_pull` buffer helpers `_bufferOrphans` / `_flushPending`).
  Settings UI (incl. Re-pull / Re-push everything) in
  `settings/settings_screen.dart`.
- **Supabase schema** — `supabase/migrations/` (`0001_initial.sql` +
  `0002_material_quantity_optional.sql` + `0003_service_fee_fixed.sql`
  + `0004_project_whatsapp.sql` … `0009_transaction_numbers.sql`); apply
  order matters. 0009 must be applied before an app with schema v24 syncs,
  and every device must run that version (an older build can't store the
  pulled `voucher_no` column).
- **Run-with-cloud helper** — `scripts/run_with_supabase.ps1` injects
  the Supabase URL/key as `--dart-define`s (from `secrets/dart_defines.json`).

---

## Coding conventions

- Repositories never import `package:flutter/*`. Pure Dart so they run
  under `sqflite_common_ffi` in tests with no mocks.
- Comments reserved for the *why*. Don't document what the code does.
- Money is stored as `REAL` (double), formatted via `fmtMoney` /
  `fmtSignedMoney` / `fmtCompactMoney`. PKR, no decimals in the UI.
- Times stored as ISO-8601 UTC; displayed via `fmtDate` / `fmtDateTime`
  in local time.
- Positive/negative colouring uses `BalanceColors.signed(context, value)`
  — never hard-coded `Colors.green` / `Colors.red`.
- After any mutation, `bumpLedger(ref)` invalidates the
  `ledgerVersionProvider` so dependent screens refetch.

---

## Test-running notes

- `flutter test` runs everything (currently 176 tests).
- Tests use `sqflite_common_ffi` with an in-memory or temp-file DB.
  Schema is applied via `LocalDb.applySchemaForTests` so production
  migrations are exercised on every run.
- `flutter analyze --no-fatal-infos` is expected to come back clean.
- No mocks. If a test reaches for one, prefer a real fixture.

---

## When changing recognition logic

1. Decide whether to put it in `incomeFigures()` (one source of truth)
   or layer on top. Almost always: in `incomeFigures()`.
2. Add a test in `business_logic_test.dart` that pins the new
   behaviour with explicit numbers.
3. Check Monthly P&L Trend: cumulative deltas mean a change flows
   automatically — but verify the trend chart still looks sane.
4. Update the Income Statement narrative if the user-visible story
   changed.

---

## When changing the schema

1. Bump the `version: N` constant in `local_db.dart` **and** the
   `applySchemaForTests` argument.
2. Add a migration block to `_migrate` covering N-1 → N.
3. Update `_onCreate` so a fresh install gets the new state in one
   shot — don't rely on migrations being walked on first launch.
4. If the table is synced, add a **new** numbered file under
   `supabase/migrations/` (don't edit `0001_initial.sql`) and remember
   the user must apply it in their Supabase project (SQL Editor) before
   the next sync — the app never runs DDL against Supabase.
5. Add the version to TECHNICAL.md §12.
