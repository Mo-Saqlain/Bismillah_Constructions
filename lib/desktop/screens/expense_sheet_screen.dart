import 'dart:async';
import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bismillah_constructions/shared/core/constants.dart';
import 'package:bismillah_constructions/shared/core/formatters.dart';
import 'package:bismillah_constructions/shared/core/money_input.dart';
import 'package:bismillah_constructions/shared/data/models/labour_type_def.dart';
import 'package:bismillah_constructions/shared/data/models/material_type_def.dart';
import 'package:bismillah_constructions/shared/data/models/party.dart';
import 'package:bismillah_constructions/shared/data/models/project.dart';
import 'package:bismillah_constructions/shared/data/services/expense_sheet_service.dart';
import 'package:bismillah_constructions/shared/providers/providers.dart';
import 'package:bismillah_constructions/mobile/features/common/quick_add.dart';
import 'package:bismillah_constructions/mobile/features/common/searchable_dropdown.dart';

enum ExpenseSheetKind { material, labour }

/// Spreadsheet-style entry for one project: pick the project and date once,
/// then one row per purchase / wage line, all saved together.
///
/// Every row starts **on credit**. Ticking its Cash box means paid now, and
/// only then does the wallet picker appear:
///   * Material: Cash = counter purchase from the wallet (no supplier);
///     unticked = bought on credit from the supplier.
///   * Labour: Cash = Labour Payment from the wallet (settles wages already
///     owed first); unticked = Labour on Credit.
/// Supplier, material / labour type and wallet can each be quick-added
/// from their cell with the "+" button.
///
/// The sheet starts with one row; "Add row" appends another. Rows are never
/// added implicitly (ticking Cash or typing in the last row doesn't add
/// one). Rows left blank are ignored on save.
class ExpenseSheetScreen extends ConsumerStatefulWidget {
  const ExpenseSheetScreen({super.key, required this.kind});
  final ExpenseSheetKind kind;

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
  String? supplierId;

  /// Material type (material sheet) or labour type (labour sheet).
  String? item;

  /// Counter purchase (material) / paid now (labour).
  bool paid = false;
  Account? wallet;
  final memo = TextEditingController();
  final qty = TextEditingController();
  final amount = TextEditingController();

  double get amountValue =>
      double.tryParse(amount.text.replaceAll(',', '').trim()) ?? 0;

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
  final _formKey = GlobalKey<FormState>();
  final List<_SheetRow> _rows = [];
  String? _projectId;
  DateTime _date = DateTime.now();
  bool _saving = false;

  bool get _isMaterial => widget.kind == ExpenseSheetKind.material;

  /// Below this the grid scrolls sideways rather than crushing its columns.
  static const double _minGridWidth = 1180;
  static const double _gap = 6;

  List<_Col> get _cols => [
        const _Col('#', width: 34, center: true),
        _Col(_isMaterial ? 'Supplier' : 'Labour Provider', flex: 6),
        _Col(_isMaterial ? 'Material' : 'Labour Type', flex: 5),
        _Col(_isMaterial ? 'Qty' : 'Workers', flex: 2),
        const _Col('Amount', flex: 3),
        const _Col('Payment', flex: 6),
        const _Col('Memo', flex: 5),
        const _Col('', width: 40),
      ];

  @override
  void initState() {
    super.initState();
    _ensureOneRow();
  }

  @override
  void dispose() {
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

  Future<void> _save() async {
    if (_saving) return;
    final filled = _rows.where((r) => !r.isBlank).toList();
    if (filled.isEmpty) {
      _snack('Nothing to save. Fill in at least one row.');
      return;
    }
    if (!_formKey.currentState!.validate()) {
      _snack('Fix the highlighted fields first.');
      return;
    }
    setState(() => _saving = true);
    try {
      final ledger = await ref.read(ledgerRepoProvider.future);
      final entities = await ref.read(entityRepoProvider.future);
      final svc = ExpenseSheetService(ledger, entities);

      final SheetPostResult res;
      if (_isMaterial) {
        final types = await ref.read(materialTypesProvider.future);
        res = await svc.postMaterialSheet(
          projectId: _projectId!,
          date: _date,
          lines: [
            for (final r in filled)
              MaterialSheetLine(
                materialType: r.item!,
                uom: types.firstWhereOrNull((t) => t.name == r.item)?.uom ?? '',
                amount: r.amountValue,
                supplierId: r.paid ? null : r.supplierId,
                quantity: r.qty.text.trim().isEmpty
                    ? null
                    : double.tryParse(r.qty.text.replaceAll(',', '').trim()),
                counter: r.paid,
                paidFrom: r.paid ? r.wallet : null,
                memo: _memoOf(r),
              ),
          ],
        );
      } else {
        res = await svc.postLabourSheet(
          projectId: _projectId!,
          date: _date,
          lines: [
            for (final r in filled)
              LabourSheetLine(
                supplierId: r.supplierId!,
                amount: r.amountValue,
                labourType: r.item,
                workers: r.qty.text.trim().isEmpty
                    ? null
                    : int.tryParse(r.qty.text.trim()),
                paid: r.paid,
                paidFrom: r.paid ? r.wallet : null,
                memo: _memoOf(r),
              ),
          ],
        );
      }

      // Saved lines leave the sheet immediately so a retry after a partial
      // failure can never post them twice.
      final saved = filled.take(res.saved).toList();
      final savedTotal = saved.fold<double>(0, (s, r) => s + r.amountValue);
      if (saved.isNotEmpty) {
        _removeRows(saved);
        bumpLedger(ref);
        final sync = await ref.read(syncServiceFutureProvider.future);
        unawaited(sync.syncNow());
      }
      if (!mounted) return;
      if (res.ok) {
        _snack('Saved ${res.saved} ${res.saved == 1 ? 'entry' : 'entries'} '
            '· ${fmtMoney(savedTotal)}');
      } else {
        final err = res.error is ArgumentError
            ? (res.error as ArgumentError).message
            : res.error;
        _snack(
          '${res.saved == 0 ? 'Nothing saved' : 'Saved ${res.saved} of ${filled.length}'}'
          '. Entry ${res.failedIndex! + 1} failed: $err. '
          'Unsaved rows are still in the sheet; fix them and Save again.',
          long: true,
        );
      }
    } catch (e) {
      if (mounted) _snack('Failed: $e', long: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _clearAll() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear the sheet?'),
        content: const Text(
            'All unsaved rows will be removed. Saved entries are not affected.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Clear')),
        ],
      ),
    );
    if (ok == true && mounted) _removeRows(List.of(_rows));
  }

  // ── Quick add ─────────────────────────────────────────────────────────

  Future<void> _addSupplier(_SheetRow r) async {
    final p = await quickAddSupplier(context, ref,
        _isMaterial ? SupplierCategory.material : SupplierCategory.labor);
    if (p == null || !mounted) return;
    setState(() {
      r.supplierId = p.id;
      _ensureOneRow();
    });
  }

  Future<void> _addItemType(_SheetRow r) async {
    final name = _isMaterial
        ? await quickAddMaterialType(context, ref)
        : await quickAddLabourType(context, ref);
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
    final labourAsync = ref.watch(labourTypesProvider);

    final firstError = [
      projectsAsync,
      suppliersAsync,
      walletsAsync,
      if (_isMaterial) materialAsync else labourAsync,
    ].firstWhereOrNull((a) => a.hasError && !a.hasValue);
    if (firstError != null) {
      return Scaffold(
          body: Center(child: Text('Could not load data: ${firstError.error}')));
    }
    final projects = projectsAsync.valueOrNull;
    final suppliers = suppliersAsync.valueOrNull;
    final wallets = walletsAsync.valueOrNull;
    final materialTypes = materialAsync.valueOrNull;
    final labourTypes = labourAsync.valueOrNull;
    if (projects == null ||
        suppliers == null ||
        wallets == null ||
        (_isMaterial ? materialTypes == null : labourTypes == null)) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    // A `null`/uncategorised party matches either side (legacy); `both`
    // matches both — see SupplierCategory.suppliesLabour/suppliesMaterial.
    final parties = suppliers
        .where((s) =>
            s.category == null ||
            (_isMaterial
                ? s.category!.suppliesMaterial
                : s.category!.suppliesLabour))
        .toList();

    final filled = _rows.where((r) => !r.isBlank).toList();
    final total = filled.fold<double>(0, (s, r) => s + r.amountValue);
    final paidNow =
        filled.where((r) => r.paid).fold<double>(0, (s, r) => s + r.amountValue);

    final dense = theme.inputDecorationTheme.copyWith(
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
    );

    return Scaffold(
      body: Theme(
        data: theme.copyWith(
          inputDecorationTheme: dense,
          dropdownMenuTheme: theme.dropdownMenuTheme
              .copyWith(inputDecorationTheme: dense),
        ),
        child: Form(
          key: _formKey,
          child: LayoutBuilder(builder: (context, c) {
            final width = math.max(c.maxWidth, _minGridWidth);
            final body = SizedBox(
              width: width,
              height: c.maxHeight,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _header(scheme, projects),
                  _columnHeader(scheme),
                  Expanded(
                    child: ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
                      itemCount: _rows.length + 1,
                      itemBuilder: (_, i) => i == _rows.length
                          ? Align(
                              alignment: Alignment.centerLeft,
                              child: OutlinedButton.icon(
                                onPressed: _saving ? null : _addRow,
                                icon: const Icon(Icons.add),
                                label: const Text('Add row'),
                              ),
                            )
                          : KeyedSubtree(
                        key: _rows[i].key,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: _rowView(i, _rows[i], parties, wallets,
                              materialTypes, labourTypes),
                        ),
                      ),
                    ),
                  ),
                  _footer(scheme, filled.length, total, paidNow),
                ],
              ),
            );
            return width > c.maxWidth
                ? SingleChildScrollView(
                    scrollDirection: Axis.horizontal, child: body)
                : body;
          }),
        ),
      ),
    );
  }

  Widget _header(ColorScheme scheme, List<Project> projects) {
    if (_projectId != null && !projects.any((p) => p.id == _projectId)) {
      _projectId = null;
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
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
          Expanded(
            flex: 2,
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Rows are on credit unless you tick Cash — then pick the '
                'wallet it was paid from. Use + to add a missing '
                '${_isMaterial ? 'supplier, material' : 'provider, labour type'}'
                ' or wallet.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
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
        if (_isMaterial) r.supplierId = null;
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
    List<MaterialTypeDef>? materialTypes,
    List<LabourTypeDef>? labourTypes,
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

    final supplierDisabled = _isMaterial && r.paid;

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

    final Widget itemCell;
    if (_isMaterial) {
      final types = materialTypes!;
      itemCell = SearchableDropdown<String>(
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
    } else {
      final types = labourTypes!;
      itemCell = SearchableDropdown<String?>(
        value: types.any((t) => t.name == r.item) ? r.item : null,
        items: [null, ...types.map((t) => t.name)],
        labelOf: (n) => n ?? '— None —',
        labelText: '',
        hintText: 'Optional',
        onChanged: (v) => setState(() {
          r.item = v;
          // Same convenience as the single form: prefill the type's daily
          // rate when no amount has been typed yet.
          final rate =
              types.firstWhereOrNull((t) => t.name == v)?.defaultDailyRate;
          if (rate != null && r.amount.text.trim().isEmpty) {
            r.amount.text = moneyInputText(rate);
          }
          _ensureOneRow();
        }),
      );
    }

    final qtyCell = TextFormField(
      controller: r.qty,
      keyboardType: TextInputType.numberWithOptions(decimal: _isMaterial),
      inputFormatters: [
        FilteringTextInputFormatter.allow(
            _isMaterial ? RegExp(r'[0-9.]') : RegExp(r'[0-9]')),
      ],
      decoration: const InputDecoration(hintText: 'Opt.'),
      validator: (v) {
        final t = (v ?? '').trim();
        if (r.isBlank || t.isEmpty) return null;
        final n = _isMaterial ? double.tryParse(t) : int.tryParse(t);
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
          message: _isMaterial
              ? 'Cash: counter purchase paid now from a wallet (no supplier). '
                  'Unticked = bought on credit from the supplier.'
              : 'Cash: paid now from a wallet. Unticked = wages owed on credit.',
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
        _isMaterial ? 'New supplier' : 'New labour provider',
        supplierDisabled ? null : () => _addSupplier(r),
      ),
      _withAdd(
        itemCell,
        _isMaterial ? 'New material' : 'New labour type',
        () => _addItemType(r),
      ),
      qtyCell,
      amountCell,
      paymentCell,
      memoCell,
      deleteCell,
    ]);
  }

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
          OutlinedButton.icon(
            onPressed: _saving || count == 0 ? null : _clearAll,
            icon: const Icon(Icons.clear_all),
            label: const Text('Clear'),
          ),
          const SizedBox(width: 10),
          FilledButton.icon(
            onPressed: _saving || count == 0 ? null : _save,
            icon: _saving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.save_outlined),
            label: Text(count == 0 ? 'Save all' : 'Save all ($count)'),
          ),
        ],
      ),
    );
  }
}
