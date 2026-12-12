# Bismillah Constructions ERP — User Manual

A practical guide to running your construction business through the
app, written for the owner/operator. For engineering details, see
[TECHNICAL.md](TECHNICAL.md).

---

## 1. What this app is for

Bismillah is an offline accounting and project-management app for a
construction business that runs multiple sites. It records every rupee
that moves — money received from clients, material purchases, labour
payments, supplier settlements, owner draws — and turns those entries
into reports you can use to know:

- How much cash you actually have right now.
- Whether each project is making or losing money.
- Who you owe and who owes you.
- Where your money is being spent.

It's offline-first: your data lives on the phone and is automatically
backed up to a folder that survives uninstall on most Android devices.
Optional Supabase cloud sync (see §12) lets you use the same data on
multiple devices.

---

## 2. How projects work

Every project is treated the same — there's no contract model to pick
and no "close project" step. You know which jobs are labour-only and
which include material; the app just tracks the money:

- **Profit** = money received from the project − material − labour
  (− owner draws, across the business).
- **Receivable** = a project has cost more than it has paid you so far.
- **Payable** = you owe a supplier or worker.
- **Budget** is optional. If you set one, the app warns you when a
  project reaches 80% of it or goes over.

---

## 3. First launch

### 3.1 Fresh install

On first launch you'll see an empty home screen with all numbers
showing zero. Start by:

1. **Manage tab → Projects → New Project** — create your first project.
2. **Manage tab → Suppliers → New Supplier** — add the vendors you
   buy from.
3. **Manage tab → Wallets & Banks → New Bank** — add HBL, Meezan,
   Easypaisa, Cash safes etc. (Cash and Supervisor Float are pre-built.)
4. **Manage tab → Material Types** — define the categories you'll buy
   under (Cement, Brick, Sand, custom).
5. **Manage tab → Labour Types** — define the worker categories (Mason,
   Electrician, Plumber, etc.).

Once these are set up you can start posting transactions.

### 3.2 Reinstall on the same phone

If you previously used the app on the same phone and uninstalled it:

- The app starts up, finds the existing `solo_con_latest.db` in the
  Bismillah_Backups folder, and **silently restores it** — no dialog,
  no prompts, no spinner.
- You arrive on the home screen with all your data intact.

If the backup folder was wiped by Android during uninstall, the app
opens empty. In that case use **Settings → Import backup** to pick a
saved `.db` file from Downloads / WhatsApp / a USB drive.

---

## 4. Navigating the app

### 4.1 Bottom tabs

Four tabs along the **pill nav bar** at the bottom — the active tab
expands to a coloured pill with both icon and label; the rest collapse
to icon-only.

1. **Home** — the dashboard. Treasury, follow-ups, daily spend, loss
   warnings, recent activity.
2. **Manage** — entities: Projects, Suppliers, Wallets & Banks,
   Material Types, Labour Types.
3. **Reports** — every financial statement and chart.
4. **Settings** — appearance, backup, cloud sync, audit log, types
   catalogs, recent errors.

### 4.2 Switching tabs

- **Tap** a tab icon at the bottom — smooth pill expansion animation.
- **Swipe left/right** anywhere on the page — moves to the adjacent
  tab. Swiping inside a sub-screen (e.g. inside Income Statement) is
  inert — only the top-level tabs are swipeable.

### 4.3 Back button

The app remembers up to **4 tabs of history**. Pressing back walks
back through the tabs you visited:

> Example: Home → Settings → Manage → Home → Reports → Settings →
> Manage. Press back four times: Settings → Reports → Home → exit.

If you're inside a sub-screen (e.g. you tapped a tile in Reports),
back returns to that tab's landing page first; pressing back again
walks the tab history.

---

## 5. Recording transactions

The big floating **+** button at the bottom-right of the dashboard
opens the Transaction Picker. Each kind posts a balanced
double-entry pair so the books stay correct.

### 5.1 Material Buy

You took delivery of material.

- **Cash box unticked (default)** — bought on credit: Material Costs
  go up and the supplier's balance goes up (you owe them). Required:
  project, material, supplier, amount.
- **Cash box ticked** — paid at the counter: Material Costs go up and
  the chosen wallet goes down. No supplier is needed. The wallet
  picker only appears once you tick Cash.
- **Use this** every time you take delivery of material, whether or
  not you've paid yet.
- Missing a supplier, material or wallet? Tap **+** next to it to add
  one without leaving the form.

### 5.2 Labour

Wages for workers on a project. One form covers both cases:

- **Cash box unticked (default)** — wages owed, not yet paid: Labour
  Costs go up and the worker's balance goes up. Common when you record
  a day's wages in the evening but pay weekly.
- **Cash box ticked** — you paid the worker from a wallet. What it
  books depends on what the worker is already owed:
  - Nothing owed → a fresh Labour Cost.
  - Owed `X`, you pay ≤ `X` → settles the existing wages, **no new
    cost line** (the cost was booked when you recorded the credit).
  - Owed `X`, you pay > `X` → settles the `X` and books the excess as
    a fresh Labour Cost.
- **Required**: project, worker (labour provider), amount; plus the
  wallet when Cash is ticked. Labour type and number of workers are
  optional.
- When editing a saved labour entry the Cash box is locked — delete
  and re-enter it to switch between paid and on credit.

### 5.3 Desktop: Material and Labour sheets

On Windows, Material Buy and Labour are spreadsheets: pick the project
and date once, then enter one row per purchase or wage line (tap
**+ Add row** for the next one) and press **Save all**. Each row has the same Cash box (unticked = on credit),
and **+** buttons to add a supplier, material / labour type or wallet.

### 5.4 Supplier / Worker Payment

A direct payment to settle an outstanding payable (material or
labour).

- **Effect**: the supplier's balance goes down; cash/bank goes down.
- **Required**: supplier, paid-from account, amount.

### 5.5 Receive from Project

Money received from the client.

- **Effect**: cash/bank goes up; Project Revenue goes up.
- **Required**: project, received-into account, amount.
- It counts as income straight away, and reduces what the project
  owes you (its receivable).

### 5.6 Wallet Transfer

Move money between your own accounts (Cash → Bank, Bank → Supervisor
Float, etc.).

- **Effect**: source goes down by the amount, destination goes up.
- **Required**: source ≠ destination, both cash-like.

### 5.7 Personal / Owner Draw

You took money for personal use (not project-related).

- **Effect**: cash/bank goes down; Personal Draw expense goes up.
- **Required**: paid-from account, amount.

---

## 6. Project lifecycle

### 6.1 Create

**Manage → Projects → New Project**. Fill:

- Name (required)
- Client name (optional, free-text)
- Site address (optional)
- **Budget** (optional): a planning figure used only for the budget
  warnings.
- Project manager (optional)
- Client WhatsApp number (optional)
- Opening balance (optional): negative if the project already owes you,
  positive for an advance already received.

### 6.2 Spend & receive (active phase)

Throughout the project life, post transactions as they happen. The
dashboard's Treasury card stays accurate without any extra effort:

- **Net Profit** = everything received from projects minus everything
  spent on them (and owner draws).
- **Receivables** shows projects that have cost more than they've paid.
- **Payables** shows what you still owe suppliers and workers.

### 6.3 Loss warnings

If a project's costs approach or exceed its budget you'll see:

- **Budget vs Actual** screen: the summary card turns red, the
  progress bar fills past 100%, and an "Over Budget" line shows the
  overrun.
- **Income Statement**: an at-risk banner appears at the top listing
  every project ≥ 80% of budget, with over-budget jobs flagged in red.
- **Dashboard**: a "Projects at Risk" card appears under Treasury
  showing the worst offenders.

These are warnings only — going over budget doesn't add any extra
cost to your profit figures.

### 6.4 Unarchive

Projects are never closed. If you have projects that were archived in
an older version, **Projects → archive icon (top right)** lists them;
tap one → **Unarchive** to bring it back. All historical data is
preserved.

### 6.5 Site Snapshot

Each project's detail screen has a **Site Snapshot** tab — a one-page
summary tailored to a contractor on a noisy site:

- Budget / spent / received / projected remaining cost / projected
  cash gap / projected final profit.
- An owner-entered **completion%** slider drives the projection — set
  it as you visit the site.
- A **risk band** (green / amber / red) reflects how the projected
  final cost compares to budget.

### 6.6 Notes

The detail screen for any project or supplier carries a **Notes**
panel — free-text, pinnable. Use it for site instructions, customer
preferences, payment reminders the ledger can't capture.

### 6.7 Follow-Ups

**Manage → Follow-Ups** (and the dashboard's Overdue Follow-Ups
tile) tracks recovery / billing reminders: title, expected date,
priority, status, optional amount estimate. Mark resolved when done.

---

## 7. The dashboard explained

Each card on the home screen, top to bottom:

### 7.1 Treasury Overview (purple card)

Three derived numbers in one row:

- **Net Liquidity** = liquid cash − supplier payables. This is the
  cash you actually have *after* paying everyone you owe.
- **Net Position** = counter receivables − (payables + counter
  payables). External assets minus liabilities outside the books.
- **Net Worth** = liquid cash + net position. Total of everything
  the business has.

Below the divider, a **Profit Illusion insight**: if your liquid
cash is greater than your real profit, it explains how much of that
cash is actually earmarked for unpaid bills.

### 7.2 Wallets & Banks

A grid of tiles — one for Cash, one for each bank/wallet you defined
in Manage. Tap a bank tile to open its ledger. The Cash tile is a
display-only summary. Together these add up to **Liquid Cash**.

### 7.3 Payables / Receivables

Two summary tiles: total money owed to suppliers (red) and total
money owed to you (green).

### 7.4 Projects at Risk (only when applicable)

Yellow / red banner listing the up to 4 projects where costs ≥ 80%
of budget. Over-budget projects appear first in red; approaching-
budget ones in orange.

### 7.5 Cash Runway

A traffic-light card showing how many days of cash you have left at
your current burn rate:

- **Green** (≥ 30 days): healthy.
- **Yellow** (15–30 days): caution.
- **Red** (< 15 days): critical, act now.

The burn rate is the average daily spend across **active days only**
in the last 30 days (days where you actually spent money). This way a
single big spend day yields a meaningful daily figure immediately —
not diluted to near-zero by 29 idle days.

### 7.6 7-Day Spending

A bar chart showing material + labour costs for the last 7 days. The
peak day is highlighted in the tertiary accent color.

### 7.7 Overdue Follow-Ups (only when applicable)

A small tile listing any recovery / billing follow-ups whose
expected date has passed without being marked resolved. Tap to jump
into the follow-ups list.

### 7.8 Recent Activity

The latest transactions, grouped by date. The "See all" button opens
the full transaction history with date headers.

---

## 8. Reports

The Reports tab groups all financial statements into four sections.

### 8.1 Financial Statements

- **Income Statement (P&L)** — Received from projects, material and
  labour costs (with breakdowns), owner draws, net profit, and an
  at-risk banner for projects near or over budget. CSV + PDF export.
- **Balance Sheet** — **Net Worth model**: Assets − Liabilities. No
  equity plug. Assets include cash, banks, counter receivables,
  project receivables (under-funded projects) and supplier advances.
  Liabilities are supplier payables and counter payables. Cumulative
  profit appears below as a cross-check memo — it differs from net
  worth by the receivables still to collect and payables still to pay.
  CSV + PDF export.
- **Cash Flow Statement** — Operating, financing and net cash
  movement across all projects. 12-month bar chart.
- **Monthly P&L Trend** — income (money received), costs and net
  profit per month over the last 12 months. Same rules as the Income
  Statement. Line chart + monthly breakdown table; CSV export.

### 8.2 Ledgers

- **Material Supplier Ledger** — every transaction with a single
  material supplier; running balance.
- **Labour Supplier Ledger (Wage Register)** — per-worker statement
  of every wage charged (paid + on credit), date-filterable.
- **Bank / Wallet Ledger** — every transaction through a specific
  bank or wallet account.
- **Project Ledger** — every transaction for a single project; running
  balance. Includes a **trial-balance header** (opening / debits /
  credits / closing) plus per-supplier and per-material spend
  breakdowns.

Every ledger screen carries the same trial-balance header above the
entries — same numbers you'd compute by hand, computed for you.

### 8.3 Aging

- **Aging — Payables** — outstanding supplier payables bucketed
  0–30 / 31–60 / 61–90 / 90+ days.
- **Aging — Receivables** — money owed to you (project under-funding
  + supplier overpayments).

### 8.4 Operations

- **Supplier-wise Spending** — horizontal-bar breakdown of every
  supplier ranked by total spend (material + labour combined).
  Filter: All Time / 90 days / 30 days.

### 8.5 Project Analysis

- **Budget vs Actual (BvA)** — pick a project and see:
  - Summary card with budget / actual / remaining and a progress bar.
  - **Budget Allocation pie**: orange (material) / blue (labour) /
    green (remaining).
  - **Material Breakdown pie**: spend split by material type.
  - **Spending Over Time bar**: Day / Week / Month toggle. Y-axis
    labelled with compact money (Rs 1.5L, Rs 250k); tap a bar for the
    exact amount.
  - Category data table.
- **Project Profitability** — every project ranked by net profit.
  Per-project bar chart with green above zero (profit) and red below
  (loss), bold zero line.

---

## 9. Backup & Restore

This is the area to understand best — your data depends on it.

### 9.1 Where backups live

On Android: `Android/data/com.bismillah_constructions/files/Documents/Bismillah_Backups/`

On most devices this folder is preserved when you uninstall the app
("don't delete app data" is the default behavior). Some newer
Android versions and OEMs (Xiaomi, Samsung One UI 6+, Android 14+
strict mode) wipe this folder on uninstall regardless. If that
happens on your device, you'll need to share the backup file off-
device first (see §9.5).

The folder contains:

- `solo_con_<timestamp>.db` — historical snapshots, up to 30 retained.
- `solo_con_latest.db` — always overwrites, the one used for sharing
  and auto-restore.

### 9.2 Automatic backups

- **Cold-boot trigger**: every time you launch the app, if the last
  backup is older than 6 hours, a fresh backup is written silently.
- **Atomic copy**: the file is written to `<dest>.tmp` first, then
  renamed. If the app crashes during the copy, you're left with a
  stray `.tmp` and an intact previous backup — never a corrupted
  destination.
- **Retention**: the last 30 timestamped snapshots are kept; older
  ones are pruned automatically. The latest pointer is protected
  from deletion.

### 9.3 Manual backup

**Settings → Backup & Export → Run backup now**. Writes a fresh
snapshot regardless of how recent the last one was.

### 9.4 Verify backup folder access

**Settings → Backup folder → bug-report icon**. Writes a tiny probe
file to the folder and deletes it. SnackBar confirms write
permission. Use this if you suspect storage permission issues.

### 9.5 Sharing a backup off-device

**Settings → Share latest backup**. Opens the system share sheet —
pick WhatsApp, Gmail, Drive, or any installed share target. The
backup file (`solo_con_latest.db`) is sent as an attachment. Save it
somewhere safe.

### 9.6 Importing a backup

**Settings → Import backup → pick `.db` file**. The app:

1. Validates the SQLite header — rejects non-database files
   (e.g. text files renamed to `.db`) with a clear message.
2. Saves the current DB as `solo_con.before_import` — your safety
   net.
3. Atomically replaces the live DB with the imported file.
4. Shows "Restart the app to load the new database."

After the restart your data matches the imported backup. The
pre-import data is preserved in `solo_con.before_import`.

### 9.7 Undo last import

If the imported backup wasn't what you wanted: **Settings → Undo
last import**. This:

1. Saves the current (imported) DB as `solo_con.before_rollback`
   — in case you want to undo the undo.
2. Copies `solo_con.before_import` back into place.
3. Asks you to restart.

After restart the pre-import data is back.

### 9.8 Auto-restore on reinstall

If you uninstall and reinstall the app on the same device, the
backup folder is the bridge. On first launch after reinstall:

- App opens its (empty) database.
- Detects the empty state.
- Looks for `solo_con_latest.db` in `Bismillah_Backups/`.
- If found → silently copies it over, restarts the providers, opens
  Home with all your data.
- If not found → opens empty (no dialog, no prompt).

A guard flag prevents the restore from looping if the backup file is
corrupt — at most one auto-restore attempt per launch.

### 9.9 Backup history

**Settings → Backup history**. Shows every backup file in the
folder with size and modified date. Tap a file to:

- Share it (off-device save)
- Import it (replace current DB)
- Delete it (the latest pointer is protected)

---

## 9A. Cloud sync (optional)

If your APK was built with Supabase credentials, the **Cloud Sync**
section in Settings lights up. When it's not configured, the section
explains that cloud sync is opt-in and how to enable it; nothing
leaves the device until you do.

### 9A.1 What gets synced

Every domain row — projects, suppliers, banks, journal entries,
material inventory, material/labour types, notes, follow-ups. Cash
balances and reports are not synced directly; they're recomputed on
each device from the synced rows.

### 9A.2 How it works

- **Push** — every time you save a transaction the app uploads it to
  Supabase within a few seconds.
- **Pull** — on app start (and from the Settings screen) the app
  pulls anything new from the server since the last sync.
- **No overwrites** — if a row already exists on this device, the
  server's version is skipped. The cloud is a mirror of every
  device's writes; your local data is never destroyed.
- **Tenant id** — your install gets a unique tenant id on first
  sync. Bringing a second device into the same tenant (by importing
  a backup with that tenant id) is how two devices share one set of
  books.

### 9A.3 Multi-device setup

1. **Phone A** — install the APK, use the app for a few days, let
   sync push everything up.
2. **Settings → Share latest backup** on phone A → send the `.db`
   file to phone B.
3. **Phone B** — install the APK, then **Settings → Import backup**
   → pick the file. This carries the tenant id over.
4. From now on both phones push to the same cloud table and pull each
   other's changes.

### 9A.4 Force pull / status

**Settings → Cloud Sync**:

- Connection status (configured / not configured / last error).
- Last successful sync timestamp.
- **Pull now** button — force-fetch every table from the server.

---

## 10. Settings

### 10.1 Appearance

- **System default** — follows the device dark-mode toggle.
- **Light** — Indigo theme on a cool gray background.
- **Dark** — Indigo theme on a soft indigo-tinted dark background
  (not pitch black — easier on the eyes).

In both themes, the AppBar is deep navy. Buttons are indigo.
Positive financial values are emerald, negative are rose.

### 10.2 Backup & Export

Run backup now, view history, share, import, undo, test folder
permissions, copy folder path. All explained in §9.

### 10.3 Cloud Sync

Connection status and last-sync timestamp; force-pull from server.
Only visible when the APK was built with Supabase credentials. See
§9A.

### 10.4 Audit

- **Change Log** — every soft-delete, archive, and edit recorded
  with timestamps, original/new values, the user note, and the
  device id. CSV export available.
- **Recent Errors** — in-app log of every framework, async, or
  widget-build error caught during the current session. Each entry
  has the timestamp, source label, full message, and stack trace.
  Long-press / tap to expand; "Copy full report" sends the whole
  thing to your clipboard for forwarding via WhatsApp. Cleared on
  cold start (in-memory only).

### 10.5 Catalogs

- **Material Types** — add / edit / delete categories that appear in
  the Material Buy form (Brick, Cement, Sand, custom). Procurement
  metadata: unit of measure, coverage rate, waste factor, lead time.
- **Labour Types** — add / edit / delete worker categories (Mason,
  Electrician, Plumber, etc.) with optional default daily rate.

---

## 11. Common scenarios

### 11.1 "I bought material on credit and need to pay later"

1. + → **Material Buy (Credit)** → fill project, supplier, amount.
2. Later, when paying: + → **Supplier / Worker Payment** → pick the
   same supplier, paid-from account, amount.

The supplier balance goes up at step 1 and down at step 2.

### 11.2 "I paid a daily wage today"

1. + → **Labour Payment** → fill project, worker, paid-from, amount.

Single transaction. No credit phase needed.

### 11.3 "I recorded weekly wages but pay on Saturday"

1. Each work day: + → **Labour on Credit** → project, worker,
   amount. Builds up the worker's balance.
2. Saturday: + → **Labour Payment** (or **Supplier / Worker
   Payment**) → same worker, total amount.

The Labour Payment route is smart — it'll settle the existing credit
first and only book a new cost if you pay more than is owed.

### 11.4 "Customer paid an advance before any work started"

1. + → **Receive from Project** → project, account, amount.
2. It counts as income right away, so profit goes up by the advance.
3. As you spend on the project, costs bring profit back down. If you
   spend more than you've received, the difference shows as a
   receivable.

### 11.5 "I need to send last month's books to my accountant"

1. **Reports → Income Statement** → date range: last month → CSV
   button → share via WhatsApp / email.
2. **Reports → Balance Sheet** → CSV.
3. **Reports → Project Profitability** → CSV.
4. **Settings → Change Log** → CSV (audit trail).

### 11.6 "Switching to a new phone"

1. On the old phone: **Settings → Share latest backup** → send to
   yourself via WhatsApp / Gmail.
2. On the new phone: install the APK.
3. Save the received `.db` file to Downloads.
4. **Settings → Import backup** → pick the file.
5. Restart the app.

All your data is on the new phone.

### 11.7 "The app crashed / something is wrong"

1. **Settings → Audit → Recent Errors**.
2. Find the entry, tap to expand, tap **Copy full report**.
3. Paste into WhatsApp / email and forward.

---

## 12. FAQ / troubleshooting

**Q: Profit looks high even though the project isn't finished.**

Profit is money received minus money spent so far. An advance shows
as profit until you spend it on the job. Check **Payables** for
bills you still owe — they are costs already booked but not yet paid.

**Q: Where did "close project" / "archive" go?**

It was removed: projects stay open and simply show what they owe you
and what you owe on them. Old archived projects can still be found
and unarchived from the Projects screen.

**Q: My Cash Runway shows 1700 days. Is that real?**

It depends on how much spending data you have. Cash Runway = liquid
cash ÷ average daily burn. The burn is averaged across the days you
actually spent money in the last 30 days. If you've only spent on
one day, that single day's spend is your "average". Once you have a
few weeks of regular activity, the number becomes meaningful.

**Q: I uninstalled the app and now my data is gone.**

If your device wipes `Android/data/<package>/` on uninstall (some
Xiaomi, Samsung One UI 6+, and stricter Android 14+ devices do this),
the backup folder went with it. Going forward: always **Settings →
Share latest backup** to send a copy off-device before uninstalling.

**Q: I imported a backup and now things look wrong.**

**Settings → Undo last import**. Restart the app. Your pre-import
data comes back.

**Q: I see Recent Errors entries — should I worry?**

The trial week's purpose is to catch these. Open the entry, tap
"Copy full report", and forward it for fixing. The app keeps running
even when errors are caught — none of these crash the app.

---

## 13. Keyboard shortcuts (desktop)

Desktop builds inherit Flutter's standard navigation:
`Ctrl+W` closes the window, `Ctrl+R` (in dev) hot-reloads. There are
no custom shortcuts at this stage.

---

## 14. Privacy

- All data is stored locally on the device.
- Local backups are written to user-visible storage on the same
  device.
- Cloud sync (see §9A) is **opt-in** — only active when the APK was
  built with Supabase credentials. Without those, the app stays
  fully offline and no data leaves the device.
- The Share Backup feature is also opt-in: data only leaves the
  device when you explicitly use it.
- No analytics, no telemetry, no crash reporting service.

---

## 15. Getting help

For bug reports during the trial week:

1. **Settings → Recent Errors** → copy the relevant report.
2. Note your Android version + phone model.
3. If the issue is data-shaped: **Settings → Share latest backup**
   so the data state can be inspected.
4. Send all of the above via WhatsApp.

---

© Bismillah Constructions. Internal use.
