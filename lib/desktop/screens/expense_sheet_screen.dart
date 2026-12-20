import 'dart:async';
import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bismillah_constructions/shared/core/constants.dart';
import 'package:bismillah_constructions/shared/core/formatters.dart';
import 'package:bismillah_constructions/shared/core/money_input.dart';
import 'package:bismillah_constructions/shared/core/txn_memo.dart';
import 'package:bismillah_constructions/shared/data/models/material_type_def.dart';
import 'package:bismillah_constructions/shared/data/models/party.dart';
import 'package:bismillah_constructions/shared/data/models/project.dart';
import 'package:bismillah_constructions/shared/data/services/expense_sheet_service.dart';
import 'package:bismillah_constructions/shared/providers/providers.dart';
import 'package:bismillah_constructions/mobile/features/common/quick_add.dart';
import 'package:bismillah_constructions/mobile/features/common/record_navigator.dart';
import 'package:bismillah_constructions/mobile/features/common/searchable_dropdown.dart';

/// Spreadsheet-style Material Buy entry for one project: pick the project
/// and date once, then one row per purchase, all saved together. Labour
/// contractors are recorded here too, as a material type named after them.
///
/// Every row starts **on credit** from the supplier. Ticking its Cash box
/// makes it a counter purchase paid now (no supplier), and only then does
/// the wallet picker appear. Supplier, material type and wallet can each be
/// quick-added from their cell with the "+" button.
///
/// The sheet starts with one row; "Add row" appends another. Rows are never
/// added implicitly (ticking Cash or typing in the last row doesn't add
/// one). Rows left blank are ignored on save.
///
/// A saved sheet is one voucher with one transaction number. The record bar
/// at the bottom (like the Access form's) steps through saved sheets and
/// reopens one for editing: changed rows are updated, removed rows deleted,
/// added rows posted under the same number.
class ExpenseSheetScreen extends ConsumerStatefulWidget {
  const ExpenseSheetScreen({super.key});

  @override
  ConsumerState<ExpenseSheetScreen> createState() => _ExpenseSheetScreenState();
}

class _SheetRow {
  _SheetRow(this._onEdited) {
    for (final c in [memo, qty, amount]) {
      c.addListener(_onEdited);
    }
  }

  final VoidCallback _onEdited;
  final key = UniqueKey();

  /// The saved transaction this row shows; null for a row not saved yet.
  String? txnId;

  /// [print] as last loaded or saved, so only changed rows are rewritten.
  String savedPrint = '';
  String? supplierId;

  /// Material type.
  String? item;

  /// Counter purchase paid now from [wallet].
  bool paid = false;
  Account? wallet;
  final memo = TextEditingController();
  final qty = TextEditingController();
  final amount = TextEditingController();

  double get amountValue =>
      double.tryParse(amount.text.replaceAll(',', '').trim()) ?? 0;

  String get print => [
        supplierId,
        item,
        paid,
        wallet?.id,
        memo.text.trim(),
        qty.text.trim(),
        amountValue,
      ].join('|');

  bool get changed => txnId == null ? !isBlank : print != savedPrint;

  bool get isBlank =>
      supplierId == null &&
      item == null &&
      !paid &&
      memo.text.trim().isEmpty &&
      qty.text.trim().isEmpty &&
      amount.text.trim().isEmpty;

  void dispose() {
    for (final c in [memo, qty, amount]) {
      c.removeListener(_onEdited);
      c.dispose();
    }
  }
}

/// A grid column: fixed [width], or a share of the remaining width ([flex]).
class _Col {
  const _Col(this.label, {this.flex = 1, this.width, this.center = false});
  final String label;
  final int flex;
  final double? width;
  final bool center;
}

class _ExpenseSheetScreenState extends ConsumerState<ExpenseSheetScreen> {
  var _formKey = GlobalKey<FormState>();
  final List<_SheetRow> _rows = [];
  String? _projectId;
  DateTime _date = DateTime.now();
  bool _saving = false;
  bool _loading = false;

  /// The voucher on screen. Null for a new sheet until something saves.
  String? _voucherId;
  int? _voucherNo;

  /// Saved rows removed from the sheet; deleted on the next save.
  final List<String> _removedTxnIds = [];

  /// Project and date as loaded/saved: changing either rewrites every row.
  String _savedHeader = '';
  String get _headerPrint => '$_projectId|${fmtDate(_date)}';

  bool get _editing => _voucherNo != null;

  /// A saved sheet opens read-only, like the Access form. Edit unlocks it
  /// and saving asks for confirmation first.
  bool _locked = false;

  /// The sheet on screen was opened from the saved records (not a new sheet
  /// that is part-way saved after a failure), so saving changes it.
  bool _openedSaved = false;

  bool get _dirty =>
      _removedTxnIds.isNotEmpty ||
      _rows.any((r) => r.changed) ||
      (_editing && _headerPrint != _savedHeader);

  /// Below this the grid scrolls sideways rather than crushing its columns.
  static const double _minGridWidth = 1180;
  static const double _gap = 6;

  final _gridScroll = ScrollController();

  static const _cols = [
    _Col('#', width: 34, center: true),
    _Col('Supplier', flex: 6),
    _Col('Material', flex: 5),
    _Col('Qty', flex: 2),
    _Col('Amount', flex: 3),
    _Col('Payment', flex: 6),
    _Col('Memo', flex: 5),
    _Col('', width: 40),
  ];

  @override
  void initState() {
    super.initState();
    _ensureOneRow();
    _savedHeader = _headerPrint;
  }

  @override
  void dispose() {
    _gridScroll.dispose();
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  /// Rebuild only, for the footer totals and Save button count.
  void _onRowEdited() {
    if (!mounted) return;
    setState(() {});
  }

  /// The sheet is never empty: removing or saving the last row leaves one
  /// blank row to type into.
  void _ensureOneRow() {
    if (_rows.isEmpty) _rows.add(_SheetRow(_onRowEdited));
  }

  void _addRow() => setState(() => _rows.add(_SheetRow(_onRowEdited)));

  /// Controllers are disposed after the frame so the TextFields being
  /// unmounted in this rebuild never touch a disposed controller.
  void _removeRows(Iterable<_SheetRow> rows) {
    final gone = rows.toList();
    setState(() {
      for (final r in gone) {
        _rows.remove(r);
        if (r.txnId != null) _removedTxnIds.add(r.txnId!);
      }
      _ensureOneRow();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final r in gone) {
        r.dispose();
      }
    });
  }

  void _snack(String msg, {bool long = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      duration: Duration(seconds: long ? 8 : 4),
    ));
  }

  Future<void> _pickDate() async {
    // Backdating only, same rule as the single-entry form.
    final today = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date.isAfter(today) ? today : _date,
      firstDate: DateTime(2000),
      lastDate: today,
    );
    if (picked == null) return;
    final now = DateTime.now();
    setState(() => _date = DateTime(
        picked.year, picked.month, picked.day, now.hour, now.minute, now.second));
  }

  String? _memoOf(_SheetRow r) {
    final m = r.memo.text.trim();
    return m.isEmpty ? null : m;
  }

  MaterialSheetLine _lineOf(_SheetRow r, List<MaterialTypeDef> types) =>
      MaterialSheetLine(
        materialType: r.item ?? '',
        uom: types.firstWhereOrNull((t) => t.name == r.item)?.uom ?? '',
        amount: r.amountValue,
        supplierId: r.paid ? null : r.supplierId,
        quantity: r.qty.text.trim().isEmpty
            ? null
            : double.tryParse(r.qty.text.replaceAll(',', '').trim()),
        counter: r.paid,
        paidFrom: r.paid ? r.wallet : null,
        memo: _memoOf(r),
        transactionId: r.txnId,
      );

  Future<void> _save() async {
    if (_saving || _locked) return;
    final filled = _rows.where((r) => !r.isBlank).toList();
    if (!_dirty) {
      _snack(filled.isEmpty
          ? 'Nothing to save. Fill in at least one row.'
          : 'No changes to save.');
      return;
    }
    if (filled.isEmpty) {
      // Every row of a saved sheet was removed: that deletes the voucher.
      if (!_editing || !await _confirm(
          'Delete No. $_voucherNo?',
          'Every row was removed, so saving deletes all '
              '${_removedTxnIds.length} entries of this sheet.',
          'Delete')) {
        return;
      }
    }
    if (filled.isNotEmpty && !_formKey.currentState!.validate()) {
      _snack('Fix the highlighted fields first.');
      return;
    }
    if (filled.isNotEmpty &&
        _openedSaved &&
        !await _confirm(
            'Change this transaction?',
            'Do you want to change transaction No. $_voucherNo? The ledgers '
                'and balances will be updated.',
            'Yes, change it')) {
      return;
    }
    setState(() => _saving = true);
    try {
      final ledger = await ref.read(ledgerRepoProvider.future);
      final entities = await ref.read(entityRepoProvider.future);
      final svc = ExpenseSheetService(ledger, entities);

      final types = await ref.read(materialTypesProvider.future);
      final headerChanged = _headerPrint != _savedHeader;
      final res = await svc.postMaterialSheet(
        projectId: _projectId ?? '',
        date: _date,
        voucherId: _voucherId,
        removedTransactionIds: List.of(_removedTxnIds),
        unchangedLines: {
          for (var i = 0; i < filled.length; i++)
            if (!headerChanged && !filled[i].changed) i,
        },
        lines: [for (final r in filled) _lineOf(r, types)],
      );
      // Removals ran before any line (or nothing ran on a validation error).
      if (res.failedIndex == null || res.saved > 0 || res.voucherId != null) {
        _removedTxnIds.clear();
      }

      // Saved rows remember their transaction, so a retry after a partial
      // failure updates them instead of posting them twice.
      for (var i = 0; i < res.saved; i++) {
        filled[i].txnId = res.transactionIds[i];
        filled[i].savedPrint = filled[i].print;
      }
      _voucherId = res.voucherId ?? _voucherId;
      final savedTotal =
          filled.take(res.saved).fold<double>(0, (s, r) => s + r.amountValue);
      bumpLedger(ref);
      final sync = await ref.read(syncServiceFutureProvider.future);
      unawaited(sync.syncNow());
      if (!mounted) return;
      if (res.ok) {
        final wasEditing = _editing;
        final no = res.voucherNo ?? _voucherNo;
        if (filled.isEmpty) {
          _snack('No. $no deleted.');
          _newSheet();
        } else if (wasEditing) {
          _snack('No. $no updated · ${fmtMoney(savedTotal)}');
          await _loadVoucher(no!);
        } else {
          _snack('Saved as No. $no · ${res.saved} '
              '${res.saved == 1 ? 'entry' : 'entries'} · '
              '${fmtMoney(savedTotal)}');
          _newSheet();
        }
      } else {
        if (res.saved > 0) {
          setState(() {
            _voucherNo = res.voucherNo;
            _savedHeader = _headerPrint;
          });
        }
        final err = res.error is ArgumentError
            ? (res.error as ArgumentError).message
            : res.error;
        _snack(
          '${res.saved == 0 ? 'Nothing saved' : 'Saved ${res.saved} of ${filled.length}'}'
          '. Entry ${res.failedIndex! + 1} failed: $err. '
          'Fix it and Save again; saved rows will not be posted twice.',
          long: true,
        );
      }
    } catch (e) {
      if (mounted) _snack('Failed: $e', long: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<bool> _confirm(String title, String body, String ok) async {
    final res = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true), child: Text(ok)),
        ],
      ),
    );
    return res == true && mounted;
  }

  Future<void> _clearAll() async {
    if (_editing) {
      if (await _confirm('Undo changes?',
          'The sheet goes back to No. $_voucherNo as it was saved.', 'Undo')) {
        await _loadVoucher(_voucherNo!);
      }
      return;
    }
    if (await _confirm('Clear the sheet?',
        'All unsaved rows will be removed. Saved entries are not affected.',
        'Clear')) {
      _removeRows(List.of(_rows));
    }
  }

  /// Replaces every row (disposing the old ones after the frame).
  void _replaceRows(List<_SheetRow> rows) {
    final gone = List.of(_rows);
    _rows
      ..clear()
      ..addAll(rows);
    _ensureOneRow();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final r in gone) {
        r.dispose();
      }
    });
  }

  /// A blank sheet for a new voucher (the Access "new record").
  void _newSheet() {
    setState(() {
      _locked = false;
      _openedSaved = false;
      _replaceRows([]);
      _removedTxnIds.clear();
      _voucherId = null;
      _voucherNo = null;
      _date = DateTime.now();
      _savedHeader = _headerPrint;
      _formKey = GlobalKey<FormState>();
    });
  }

  Future<bool> _okToLeave() async {
    if (!_dirty) return true;
    return _confirm('Discard changes?',
        'This sheet has changes that are not saved yet.', 'Discard');
  }

  Future<void> _go(Future<void> Function() move) async {
    if (_saving || _loading) return;
    if (!await _okToLeave()) return;
    await move();
  }

  /// Opens saved sheet [no] for editing, one row per transaction.
  Future<void> _loadVoucher(int no) async {
    setState(() => _loading = true);
    try {
      final ledger = await ref.read(ledgerRepoProvider.future);
      final index = await ref.read(voucherIndexProvider.future);
      final types = await ref.read(materialTypesProvider.future);
      final wallets = await ref.read(cashLikeAccountsProvider.future);
      final txns = recordsOf(index, TxnKind.materialBuy)
          .where((t) => t.voucherNo == no)
          .toList();
      if (txns.isEmpty) {
        _snack('No. $no has no material entries left.');
        return;
      }
      final rows = <_SheetRow>[];
      String? projectId;
      DateTime? date;
      for (final t in txns) {
        final legs = await ledger.entriesForTransaction(t.transactionId);
        final dr = legs.firstWhereOrNull((e) => e.debit > 0);
        final cr = legs.firstWhereOrNull((e) => e.credit > 0);
        if (dr == null || cr == null) continue;
        final item = await ledger.materialItemForTransaction(t.transactionId);
        projectId ??= dr.projectId;
        date ??= dr.createdAt.toLocal();
        final r = _SheetRow(_onRowEdited)..txnId = t.transactionId;
        final wallet = wallets.firstWhereOrNull((w) => w.id == cr.accountId);
        r.paid = cr.accountId != Accounts.supplierPayables.id;
        r.wallet = r.paid ? wallet : null;
        r.supplierId = r.paid ? null : dr.supplierId;
        r.item = item?.materialType;
        if (item?.quantity != null) r.qty.text = trimZero(item!.quantity!);
        r.amount.text = trimZero(dr.debit);
        r.memo.text = (item == null
                ? dr.description
                : materialNoteFromMemo(
                    dr.description,
                    materialType: item.materialType,
                    uom: types
                            .firstWhereOrNull(
                                (x) => x.name == item.materialType)
                            ?.uom ??
                        '',
                    amount: dr.debit,
                    quantity: item.quantity,
                  )) ??
            '';
        r.savedPrint = r.print;
        rows.add(r);
      }
      if (!mounted) return;
      setState(() {
        _replaceRows(rows);
        _removedTxnIds.clear();
        _voucherId = txns.first.voucherId;
        _voucherNo = no;
        _locked = true;
        _openedSaved = true;
        _projectId = projectId;
        _date = date ?? DateTime.now();
        _savedHeader = _headerPrint;
        _formKey = GlobalKey<FormState>();
      });
    } catch (e) {
      if (mounted) _snack('Could not open No. $no: $e', long: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _recordBar() {
    final index = ref.watch(voucherIndexProvider).valueOrNull ?? const [];
    final numbers = <int>[];
    for (final t in recordsOf(index, TxnKind.materialBuy)) {
      if (numbers.isEmpty || numbers.last != t.voucherNo) {
        numbers.add(t.voucherNo);
      }
    }
    final pos = _voucherNo == null ? -1 : numbers.indexOf(_voucherNo!);
    final busy = _saving || _loading;
    void open(int i) => _go(() => _loadVoucher(numbers[i]));
    return RecordNavigatorBar(
      number: _voucherNo,
      position: pos < 0 ? null : pos + 1,
      count: numbers.length,
      noun: 'Material Buy',
      onFirst: busy || numbers.isEmpty || pos == 0 ? null : () => open(0),
      onPrevious: busy || numbers.isEmpty || pos == 0
          ? null
          : () => open(pos < 0 ? numbers.length - 1 : pos - 1),
      onNext: busy || pos < 0
          ? null
          : () => pos + 1 < numbers.length
              ? open(pos + 1)
              : _go(() async => _newSheet()),
      onLast: busy || numbers.isEmpty || pos == numbers.length - 1
          ? null
          : () => open(numbers.length - 1),
      onNew: busy || !_editing ? null : () => _go(() async => _newSheet()),
      onGoTo: busy
          ? null
          : (no) => _go(() => openTransactionNumber(
                context,
                ref,
                no,
                family: TxnKind.materialBuy,
                onSameForm: (t) => _loadVoucher(t.voucherNo),
              )),
    );
  }

  // ── Quick add ─────────────────────────────────────────────────────────

  Future<void> _addSupplier(_SheetRow r) async {
    final p = await quickAddSupplier(context, ref);
    if (p == null || !mounted) return;
    setState(() {
      r.supplierId = p.id;
      _ensureOneRow();
    });
  }

  Future<void> _addItemType(_SheetRow r) async {
    final name = await quickAddMaterialType(context, ref);
    if (name == null || !mounted) return;
    setState(() {
      r.item = name;
      _ensureOneRow();
    });
  }

  Future<void> _addWallet(_SheetRow r) async {
    final w = await quickAddWallet(context, ref);
    if (w == null || !mounted) return;
    setState(() => r.wallet = w);
  }

  Widget _withAdd(Widget field, String tooltip, VoidCallback? onAdd) =>
      WithQuickAdd(
        compact: true,
        tooltip: tooltip,
        onAdd: _saving ? null : onAdd,
        child: field,
      );

  // ── Layout ────────────────────────────────────────────────────────────

  Widget _gridRow(List<Widget> cells, {CrossAxisAlignment align = CrossAxisAlignment.start}) {
    final cols = _cols;
    return Row(
      crossAxisAlignment: align,
      children: [
        for (var i = 0; i < cols.length; i++) ...[
          if (i > 0) const SizedBox(width: _gap),
          if (cols[i].width != null)
            SizedBox(width: cols[i].width, child: cells[i])
          else
            Expanded(flex: cols[i].flex, child: cells[i]),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final projectsAsync = ref.watch(activeProjectsProvider);
    final suppliersAsync = ref.watch(suppliersProvider);
    final walletsAsync = ref.watch(cashLikeAccountsProvider);
    final materialAsync = ref.watch(materialTypesProvider);

    final firstError = [
      projectsAsync,
      suppliersAsync,
      walletsAsync,
      materialAsync,
    ].firstWhereOrNull((a) => a.hasError && !a.hasValue);
    if (firstError != null) {
      return Scaffold(
          body: Center(child: Text('Could not load data: ${firstError.error}')));
    }
    final projects = projectsAsync.valueOrNull;
    final suppliers = suppliersAsync.valueOrNull;
    final wallets = walletsAsync.valueOrNull;
    final materialTypes = materialAsync.valueOrNull;
    if (projects == null ||
        suppliers == null ||
        wallets == null ||
        materialTypes == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final parties = suppliers;

    final filled = _rows.where((r) => !r.isBlank).toList();
    final total = filled.fold<double>(0, (s, r) => s + r.amountValue);
    final paidNow =
        filled.where((r) => r.paid).fold<double>(0, (s, r) => s + r.amountValue);

    final dense = theme.inputDecorationTheme.copyWith(
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
    );

    return Scaffold(
      bottomNavigationBar: _recordBar(),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Theme(
        data: theme.copyWith(
          inputDecorationTheme: dense,
          dropdownMenuTheme: theme.dropdownMenuTheme
              .copyWith(inputDecorationTheme: dense),
        ),
        child: Form(
          key: _formKey,
          // Only the grid scrolls sideways. The banner and footer hold Edit and
          // Save, which must stay on screen however narrow the window is.
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_locked) _lockedBanner(scheme),
              LayoutBuilder(
                builder: (context, c) => ExcludeFocus(
                  excluding: _locked,
                  child: AbsorbPointer(
                    absorbing: _locked,
                    child: _header(
                        scheme, projects, c.maxWidth < _minGridWidth),
                  ),
                ),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, c) => Scrollbar(
                    controller: _gridScroll,
                    thumbVisibility: true,
                    child: SingleChildScrollView(
                      controller: _gridScroll,
                      scrollDirection: Axis.horizontal,
                      child: SizedBox(
                        width: math.max(c.maxWidth, _minGridWidth),
                        height: c.maxHeight,
                        child: _grid(
                            scheme, parties, wallets, materialTypes),
                      ),
                    ),
                  ),
                ),
              ),
              _footer(scheme, filled.length, total, paidNow),
            ],
          ),
        ),
      ),
    );
  }

  Widget _grid(
    ColorScheme scheme,
    List<Party> parties,
    List<Account> wallets,
    List<MaterialTypeDef> materialTypes,
  ) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _columnHeader(scheme),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
              itemCount: _rows.length + 1,
              itemBuilder: (_, i) => i == _rows.length
                  ? Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        onPressed: _saving || _locked ? null : _addRow,
                        icon: const Icon(Icons.add),
                        label: const Text('Add row'),
                      ),
                    )
                  : KeyedSubtree(
                      key: _rows[i].key,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        // Per row, so the list still scrolls when locked.
                        child: ExcludeFocus(
                          excluding: _locked,
                          child: AbsorbPointer(
                            absorbing: _locked,
                            child: _rowView(
                                i, _rows[i], parties, wallets, materialTypes),
                          ),
                        ),
                      ),
                    ),
            ),
          ),
        ],
      );

  static const _help =
      'Rows are on credit unless you tick Cash — then pick the '
      'wallet it was paid from. Use + to add a missing '
      'supplier, material or wallet. Pay a labour contractor by '
      'picking their name as the material and ticking Cash.';

  Widget _header(ColorScheme scheme, List<Project> projects, bool narrow) {
    if (_projectId != null && !projects.any((p) => p.id == _projectId)) {
      _projectId = null;
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: InputDecorator(
              decoration: const InputDecoration(labelText: 'No.'),
              child: Text(
                _voucherNo?.toString() ?? 'New',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: _voucherNo == null ? scheme.onSurfaceVariant : null,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 3,
            child: SearchableDropdown<String>(
              value: _projectId,
              items: projects.map((p) => p.id).toList(),
              labelOf: (id) => projects.firstWhere((p) => p.id == id).name,
              labelText: 'Project *',
              hintText: 'Search projects…',
              onChanged: (v) => setState(() => _projectId = v),
              validator: (v) => v == null ? 'Pick the project' : null,
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 200,
            child: InkWell(
              onTap: _pickDate,
              child: InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Date (tap to backdate)',
                  suffixIcon: Icon(Icons.calendar_today, size: 18),
                ),
                child: Text(fmtDate(_date),
                    style: const TextStyle(fontWeight: FontWeight.w600)),
              ),
            ),
          ),
          const SizedBox(width: 16),
          // Wrapped into a narrow window the help would squeeze out the rows.
          if (narrow)
            const Padding(
              padding: EdgeInsets.only(top: 10),
              child: Tooltip(message: _help, child: Icon(Icons.info_outline)),
            )
          else
            Expanded(
              flex: 2,
              child: Padding(
                padding: const EdgeInsets.only(top: 6),
                child:
                    Text(_help, style: Theme.of(context).textTheme.bodySmall),
              ),
            ),
        ],
      ),
    );
  }

  Widget _columnHeader(ColorScheme scheme) {
    final style = TextStyle(
      color: scheme.onPrimary,
      fontWeight: FontWeight.w700,
      fontSize: 13,
    );
    return Container(
      color: scheme.primary,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: _gridRow(
        [
          for (final col in _cols)
            Text(col.label,
                style: style,
                textAlign: col.center ? TextAlign.center : TextAlign.start),
        ],
        align: CrossAxisAlignment.center,
      ),
    );
  }

  void _setPaid(_SheetRow r, bool paid, List<Account> wallets) {
    setState(() {
      r.paid = paid;
      if (paid) {
        r.wallet ??= wallets.firstOrNull;
        r.supplierId = null;
      } else {
        r.wallet = null;
      }
      _ensureOneRow();
    });
  }

  Widget _rowView(
    int index,
    _SheetRow r,
    List<Party> parties,
    List<Account> wallets,
    List<MaterialTypeDef> materialTypes,
  ) {
    final scheme = Theme.of(context).colorScheme;
    // Validators only bite on rows the user has started; the trailing blank
    // row (and any other untouched row) is skipped on save.
    String? req(bool missing, String msg) =>
        !r.isBlank && missing ? msg : null;

    if (r.supplierId != null && !parties.any((p) => p.id == r.supplierId)) {
      r.supplierId = null;
    }
    if (r.wallet != null && !wallets.any((w) => w.id == r.wallet!.id)) {
      r.wallet = null;
    }

    final supplierDisabled = r.paid;

    final supplierCell = SearchableDropdown<String>(
      value: r.supplierId,
      items: parties.map((p) => p.id).toList(),
      labelOf: (id) => parties.firstWhere((p) => p.id == id).name,
      searchOf: (id) => parties.firstWhere((p) => p.id == id).phone ?? '',
      labelText: '',
      hintText: supplierDisabled ? 'Counter — no supplier' : 'Search…',
      enabled: !supplierDisabled,
      onChanged: (v) => setState(() {
        r.supplierId = v;
        _ensureOneRow();
      }),
      validator: (v) => req(!supplierDisabled && v == null, 'Required'),
    );

    final memoCell = TextFormField(
      controller: r.memo,
      decoration: const InputDecoration(hintText: 'Optional note'),
    );

    final types = materialTypes;
    final itemCell = SearchableDropdown<String>(
      value: types.any((t) => t.name == r.item) ? r.item : null,
      items: types.map((t) => t.name).toList(),
      labelOf: (n) => n,
      labelText: '',
      hintText: types.isEmpty ? 'Add with +' : 'Search…',
      onChanged: (v) => setState(() {
        r.item = v;
        _ensureOneRow();
      }),
      validator: (v) => req(v == null, 'Required'),
    );

    final qtyCell = TextFormField(
      controller: r.qty,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
      ],
      decoration: const InputDecoration(hintText: 'Opt.'),
      validator: (v) {
        final t = (v ?? '').trim();
        if (r.isBlank || t.isEmpty) return null;
        final n = double.tryParse(t);
        return n == null || n <= 0 ? 'Invalid' : null;
      },
    );

    final walletPicker = _withAdd(
      SearchableDropdown<Account>(
        value: r.wallet,
        items: wallets,
        labelOf: (a) => a.name,
        labelText: '',
        hintText: 'Paid from…',
        onChanged: (v) => setState(() => r.wallet = v),
        validator: (v) => req(r.paid && v == null, 'Pick wallet'),
      ),
      'New wallet / bank',
      () => _addWallet(r),
    );

    final onCredit = Container(
      height: 40,
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        'On credit',
        style: TextStyle(
            color: scheme.onSurfaceVariant, fontStyle: FontStyle.italic),
      ),
    );

    final paymentCell = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Tooltip(
          message:
              'Cash: counter purchase paid now from a wallet (no supplier). '
              'Unticked = bought on credit from the supplier.',
          child: InkWell(
            borderRadius: BorderRadius.circular(4),
            onTap: () => _setPaid(r, !r.paid, wallets),
            child: SizedBox(
              height: 40,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Checkbox(
                    value: r.paid,
                    visualDensity: VisualDensity.compact,
                    onChanged: (v) => _setPaid(r, v ?? false, wallets),
                  ),
                  const Text('Cash'),
                  const SizedBox(width: 8),
                ],
              ),
            ),
          ),
        ),
        Expanded(child: r.paid ? walletPicker : onCredit),
      ],
    );

    final amountCell = TextFormField(
      controller: r.amount,
      textAlign: TextAlign.end,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [ThousandsSeparatorInputFormatter()],
      decoration: const InputDecoration(hintText: '0'),
      validator: (v) {
        if (r.isBlank) return null;
        final n = double.tryParse((v ?? '').replaceAll(',', '').trim());
        return n == null || n <= 0 ? 'Required' : null;
      },
    );

    final lonelyBlank = _rows.length == 1 && r.isBlank;
    final deleteCell = lonelyBlank
        ? const SizedBox.shrink()
        : IconButton(
            tooltip: 'Remove row',
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.close, size: 18, color: scheme.error),
            onPressed: () => _removeRows([r]),
          );

    final number = Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Text(
        '${index + 1}',
        textAlign: TextAlign.center,
        style: TextStyle(
            color: scheme.onSurfaceVariant, fontWeight: FontWeight.w600),
      ),
    );

    return _gridRow([
      number,
      _withAdd(
        supplierCell,
        'New supplier',
        supplierDisabled ? null : () => _addSupplier(r),
      ),
      _withAdd(
        itemCell,
        'New material',
        () => _addItemType(r),
      ),
      qtyCell,
      amountCell,
      paymentCell,
      memoCell,
      deleteCell,
    ]);
  }

  Widget _lockedBanner(ColorScheme scheme) => Container(
        color: scheme.secondaryContainer,
        padding: const EdgeInsets.fromLTRB(16, 6, 12, 6),
        child: Row(
          children: [
            Icon(Icons.lock_outline,
                size: 18, color: scheme.onSecondaryContainer),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Saved sheet No. $_voucherNo, read only. Click Edit to change '
                'it.',
                style: TextStyle(color: scheme.onSecondaryContainer),
              ),
            ),
            TextButton.icon(
              onPressed: () => setState(() => _locked = false),
              icon: const Icon(Icons.edit, size: 18),
              label: const Text('Edit'),
            ),
          ],
        ),
      );

  Widget _stat(String label, String value, TextStyle ls, TextStyle vs) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [Text(label, style: ls), Text(value, style: vs)],
      );

  Widget _footer(ColorScheme scheme, int count, double total, double paidNow) {
    final label = TextStyle(color: scheme.onSurfaceVariant, fontSize: 13);
    const value = TextStyle(fontWeight: FontWeight.w700, fontSize: 14);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Row(
        children: [
          // Wraps rather than overflowing when the amounts get long.
          Expanded(
            child: Wrap(
              spacing: 24,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _stat('Entries: ', '$count', label, value),
                _stat('On credit: ',
                    fmtMoney(total - paidNow), label, value),
                _stat('Paid in cash: ',
                    fmtMoney(paidNow), label, value),
                _stat('Total: ', fmtMoney(total), label,
                    value.copyWith(color: scheme.primary, fontSize: 16)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          if (_locked)
            FilledButton.icon(
              onPressed: () => setState(() => _locked = false),
              icon: const Icon(Icons.edit),
              label: const Text('Edit'),
            )
          else ...[
          // Unlocked but untouched: Cancel just locks it again.
          if (_openedSaved && !_dirty)
            OutlinedButton.icon(
              onPressed: _saving ? null : () => setState(() => _locked = true),
              icon: const Icon(Icons.close),
              label: const Text('Cancel'),
            )
          else
            OutlinedButton.icon(
              onPressed: _saving || (_editing ? !_dirty : count == 0)
                  ? null
                  : _clearAll,
              icon: Icon(_editing ? Icons.undo : Icons.clear_all),
              label: Text(_editing ? 'Undo changes' : 'Clear'),
            ),
          const SizedBox(width: 10),
          FilledButton.icon(
            onPressed: _saving || !_dirty ? null : _save,
            icon: _saving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.save_outlined),
            label: Text(_editing
                ? 'Save changes'
                : count == 0
                    ? 'Save all'
                    : 'Save all ($count)'),
          ),
          ],
        ],
      ),
    );
  }
}
