import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bismillah_constructions/shared/core/constants.dart';
import 'package:bismillah_constructions/shared/core/formatters.dart';
import 'package:bismillah_constructions/shared/core/money_input.dart';
import 'package:bismillah_constructions/shared/core/txn_memo.dart';
import 'package:bismillah_constructions/shared/core/whatsapp.dart';
import 'package:bismillah_constructions/shared/data/models/labour_type_def.dart';
import 'package:bismillah_constructions/shared/data/models/party.dart';
import 'package:bismillah_constructions/shared/data/models/project.dart';
import 'package:bismillah_constructions/shared/data/models/txn_classify.dart';
import 'package:bismillah_constructions/shared/data/repositories/ledger_repository.dart';
import 'package:bismillah_constructions/shared/providers/providers.dart';
import 'package:bismillah_constructions/mobile/features/common/async_view.dart';
import 'package:bismillah_constructions/mobile/features/common/quick_add.dart';
import 'package:bismillah_constructions/mobile/features/common/record_navigator.dart';
import 'package:bismillah_constructions/mobile/features/common/searchable_dropdown.dart';

class TransactionFormScreen extends ConsumerStatefulWidget {
  const TransactionFormScreen({
    super.key,
    required this.kind,
    this.editingTxnId,
    this.onSaved,
  });
  final TxnKind kind;
  final String? editingTxnId;

  /// When provided (desktop embeds the form as an inline sub-tab rather than
  /// a pushed route), this is called after a successful save INSTEAD of
  /// popping the route — so the host can reset the form for another entry
  /// instead of closing it. Null on mobile → the form pops itself as before.
  final VoidCallback? onSaved;

  @override
  ConsumerState<TransactionFormScreen> createState() =>
      _TransactionFormScreenState();
}

class _TransactionFormScreenState
    extends ConsumerState<TransactionFormScreen> {
  /// Replaced on every record change so the fields rebuild from scratch
  /// (validation errors and picker state from the previous record go away).
  var _formKey = GlobalKey<FormState>();

  /// The transaction on screen; null = a new, unsaved record. Starts as
  /// [TransactionFormScreen.editingTxnId] and moves with the record bar.
  late String? _editingTxnId = widget.editingTxnId;

  /// [_fingerprint] when the record was opened, to warn before the record
  /// bar throws away unsaved typing.
  String _cleanPrint = '';
  final _amountCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _workerCountCtrl = TextEditingController();
  final _quantityCtrl = TextEditingController();

  String? _projectId;
  String? _supplierId;
  Account? _cashLike;
  Account? _transferTo;
  String? _materialType;
  String? _labourTypeName;
  DateTime _selectedDate = DateTime.now();
  String? _existingDrAccountId;
  bool _saving = false;
  bool _loadingTxn = false;

  /// A saved record opens read-only, like the Access form; Edit unlocks it
  /// and saving asks for confirmation first.
  late bool _locked = widget.editingTxnId != null;

  /// Material Buy "Cash" box. Unticked (default) = bought on credit from
  /// the supplier (`postMaterialBuy`); ticked = counter purchase paid from a
  /// wallet (`postMaterialCounter`), no supplier, and only then is the
  /// wallet asked for.
  bool _counterPurchase = false;

  /// Labour "Cash" box. Labour Payment and Labour on Credit are one form:
  /// unticked (default) = wages owed (Labour on Credit); ticked = Labour
  /// Payment from a wallet (smart-settles wages already owed first).
  /// Locked when editing, since that would change what the entry is.
  late bool _labourPaid = widget.kind == TxnKind.labourPayment;

  @override
  void initState() {
    super.initState();
    if (_editingTxnId != null) {
      _loadExistingTxn();
    } else {
      _cleanPrint = _fingerprint();
    }
  }

  TxnKind get _family => txnFormFamily(widget.kind);

  String _fingerprint() => [
        _amountCtrl.text,
        _descCtrl.text,
        _quantityCtrl.text,
        _workerCountCtrl.text,
        _projectId,
        _supplierId,
        fmtDate(_selectedDate),
      ].join('|');

  bool get _isDirty => !_loadingTxn && _fingerprint() != _cleanPrint;

  void _clearFields() {
    for (final c in [
      _amountCtrl,
      _descCtrl,
      _workerCountCtrl,
      _quantityCtrl,
    ]) {
      c.clear();
    }
    _projectId = null;
    _supplierId = null;
    _cashLike = null;
    _transferTo = null;
    _materialType = null;
    _labourTypeName = null;
    _selectedDate = DateTime.now();
    _existingDrAccountId = null;
    _counterPurchase = false;
    _labourPaid = widget.kind == TxnKind.labourPayment;
  }

  /// Show another record ([txnId]) or a blank new one (null), the way the
  /// Access form's record bar does. Asks first when typing would be lost.
  Future<void> _openRecord(String? txnId, {bool force = false}) async {
    if (_saving) return;
    if (!force && _isDirty) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Discard changes?'),
          content: const Text(
              'This record has changes that are not saved yet.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Keep editing')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Discard')),
          ],
        ),
      );
      if (discard != true || !mounted) return;
    }
    setState(() {
      _clearFields();
      _formKey = GlobalKey<FormState>();
      _editingTxnId = txnId;
      _locked = txnId != null;
    });
    if (txnId != null) {
      await _loadExistingTxn();
    } else {
      _cleanPrint = _fingerprint();
    }
  }

  Future<void> _loadExistingTxn() async {
    setState(() => _loadingTxn = true);
    try {
      final ledger = await ref.read(ledgerRepoProvider.future);
      final entries = await ledger.entriesForTransaction(_editingTxnId!);
      if (entries.isEmpty) return;

      final dr = entries.firstWhereOrNull((e) => e.debit > 0) ?? entries.first;
      final cr = entries.firstWhereOrNull((e) => e.credit > 0) ?? entries.last;

      if (_isLabourTxn) {
        _labourPaid = cr.accountId != Accounts.supplierPayables.id;
      }

      final drAcct = Accounts.byId(dr.accountId);
      final crAcct = Accounts.byId(cr.accountId);

      _amountCtrl.text =
          dr.debit % 1 == 0 ? dr.debit.toInt().toString() : dr.debit.toString();
      _descCtrl.text = dr.description ?? '';
      _projectId = dr.projectId;
      _supplierId = dr.supplierId;
      _selectedDate = dr.createdAt.toLocal();
      _existingDrAccountId = dr.accountId;

      final cashLikeIds = await ledger.cashLikeAccountIds();

      if (cashLikeIds.contains(crAcct.id)) {
        _cashLike = crAcct;
      } else if (cashLikeIds.contains(drAcct.id)) {
        _cashLike = drAcct;
      }

      if (_isWalletTransfer) {
        if (cashLikeIds.contains(drAcct.id)) _transferTo = drAcct;
        if (cashLikeIds.contains(crAcct.id)) _cashLike = crAcct;
      }

      if (_isMaterialBuy) {
        final matItem = await ledger.materialItemForTransaction(_editingTxnId!);
        if (matItem != null) {
          _materialType = matItem.materialType;
          if (matItem.quantity != null) {
            _quantityCtrl.text = trimZero(matItem.quantity!);
          }
          final types = await ref.read(materialTypesProvider.future);
          _descCtrl.text = materialNoteFromMemo(
                dr.description,
                materialType: matItem.materialType,
                uom: types
                        .firstWhereOrNull((t) => t.name == matItem.materialType)
                        ?.uom ??
                    '',
                amount: dr.debit,
                quantity: matItem.quantity,
              ) ??
              '';
        }
        if (_supplierId == null && _cashLike != null) {
          _counterPurchase = true;
        }
      }
    } finally {
      if (mounted) {
        setState(() => _loadingTxn = false);
        _cleanPrint = _fingerprint();
      }
    }
  }

  TxnKind get _k => switch (widget.kind) {
        TxnKind.labourPayment || TxnKind.labourCredit =>
          _labourPaid ? TxnKind.labourPayment : TxnKind.labourCredit,
        final k => k,
      };
  bool get _isMaterialBuy => _k == TxnKind.materialBuy;
  bool get _isWalletTransfer => _k == TxnKind.walletTransfer;
  bool get _isPersonalDraw => _k == TxnKind.personalDraw;
  bool get _isLabourCredit => _k == TxnKind.labourCredit;
  bool get _isLabourPayment => _k == TxnKind.labourPayment;
  bool get _isLabourTxn => _isLabourCredit || _isLabourPayment;

  bool get _needsProject => switch (_k) {
        TxnKind.materialBuy ||
        TxnKind.labourPayment ||
        TxnKind.labourCredit ||
        TxnKind.receiveFromProject ||
        TxnKind.serviceFee =>
          true,
        _ => false,
      };

  bool get _needsOptionalProject => _k == TxnKind.supplierPay;

  bool get _needsSupplier {
    // Counter purchases skip the supplier — no credit relationship.
    if (_isMaterialBuy && _counterPurchase) return false;
    return switch (_k) {
      TxnKind.materialBuy ||
      TxnKind.supplierPay ||
      TxnKind.labourPayment ||
      TxnKind.labourCredit =>
        true,
      _ => false,
    };
  }

  bool get _needsCashLike {
    // Counter purchases pay directly from cash/bank — ask for the source.
    if (_isMaterialBuy && _counterPurchase) return true;
    return switch (_k) {
      TxnKind.labourPayment ||
      TxnKind.supplierPay ||
      TxnKind.receiveFromProject ||
      TxnKind.walletTransfer ||
      TxnKind.personalDraw ||
      TxnKind.serviceFee =>
        true,
      _ => false,
    };
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _descCtrl.dispose();
    _workerCountCtrl.dispose();
    _quantityCtrl.dispose();
    super.dispose();
  }

  /// The number of the record on screen, for messages.
  String get _recordLabel {
    final no = ref
        .read(voucherIndexProvider)
        .valueOrNull
        ?.firstWhereOrNull((t) => t.transactionId == _editingTxnId)
        ?.voucherNo;
    return no == null ? 'this transaction' : 'transaction No. $no';
  }

  Future<bool> _confirmChange() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.edit_note),
        title: const Text('Change this transaction?'),
        content: Text('Do you want to change $_recordLabel? The ledgers and '
            'balances will be updated.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('No')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Yes, change it')),
        ],
      ),
    );
    return ok == true && mounted;
  }

  Future<void> _save() async {
    if (_locked) return;
    if (!_formKey.currentState!.validate()) return;
    if (_editingTxnId != null && !await _confirmChange()) return;
    if (_isWalletTransfer &&
        _cashLike != null &&
        _cashLike!.id == _transferTo?.id) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Source and destination must differ.')));
      return;
    }
    setState(() => _saving = true);
    try {
      final ledger = await ref.read(ledgerRepoProvider.future);
      final desc =
          _descCtrl.text.trim().isEmpty ? null : _descCtrl.text.trim();
      final amount = double.parse(_amountCtrl.text.replaceAll(',', ''));

      String txnId;
      switch (_k) {
        case TxnKind.materialBuy:
          if (_materialType == null) {
            throw StateError('Pick a material type first.');
          }
          final types = await ref.read(materialTypesProvider.future);
          final selType =
              types.firstWhereOrNull((t) => t.name == _materialType);
          final uom = selType?.uom ?? '';
          // Quantity is optional. When given, it feeds the price-trend
          // report and is echoed into the memo as "qty @ unit price".
          // When omitted, the buy is tracked by its memo alone.
          final qtyText = _quantityCtrl.text.trim();
          final qty = qtyText.isEmpty ? null : double.tryParse(qtyText);
          final fullMemo = buildMaterialMemo(
            materialType: _materialType!,
            uom: uom,
            amount: amount,
            quantity: qty,
            description: desc,
          );

          // Branch on the counter-purchase toggle. Both paths book the
          // cost against Material Costs + log the inventory row with the
          // quantity / per-unit rate the user entered. The difference is
          // just the credit side: Supplier Payables (credit) vs Cash/Bank
          // (counter purchase).
          if (_editingTxnId != null) {
            final drAcct = Accounts.materialCosts;
            final crAcct =
                _counterPurchase ? _cashLike! : Accounts.supplierPayables;
            await ledger.updateTransaction(
              transactionId: _editingTxnId!,
              debitAccount: drAcct,
              creditAccount: crAcct,
              amount: amount,
              projectId: _projectId,
              supplierId: _counterPurchase ? null : _supplierId,
              description: fullMemo,
              createdAt: _selectedDate,
              materialType: _materialType,
              quantity: qty,
              unit: selType?.uom != null
                  ? MaterialUnitX.fromDb(selType!.uom!)
                  : null,
            );
            txnId = _editingTxnId!;
          } else {
            if (_counterPurchase) {
              txnId = await ledger.postMaterialCounter(
                  amount: amount,
                  projectId: _projectId!,
                  paidFrom: _cashLike!,
                  description: fullMemo,
                  createdAt: _selectedDate);
            } else {
              txnId = await ledger.postMaterialBuy(
                  amount: amount,
                  projectId: _projectId!,
                  supplierId: _supplierId!,
                  description: fullMemo,
                  createdAt: _selectedDate);
            }
            final entityRepo = await ref.read(entityRepoProvider.future);
            await entityRepo.logMaterialPurchase(
              projectId: _projectId!,
              supplierId: _counterPurchase ? null : _supplierId,
              transactionId: txnId,
              materialType: _materialType!,
              price: amount,
              quantity: qty,
              unit: selType?.uom != null
                  ? MaterialUnitX.fromDb(selType!.uom!)
                  : null,
              createdAt: _selectedDate,
            );
          }
        case TxnKind.materialCounter:
          throw StateError(
              'Use Material Buy with the Cash box ticked.');
        case TxnKind.labourPayment:
          final fullDesc = buildLabourMemo(
              labourType: _labourTypeName,
              workers: int.tryParse(_workerCountCtrl.text.trim()),
              description: desc);
          if (_editingTxnId != null) {
            final drAcct = _existingDrAccountId == Accounts.supplierPayables.id
                ? Accounts.supplierPayables
                : Accounts.labourCosts;
            await ledger.updateTransaction(
              transactionId: _editingTxnId!,
              debitAccount: drAcct,
              creditAccount: _cashLike!,
              amount: amount,
              projectId: _projectId,
              supplierId: _supplierId,
              description: fullDesc,
              createdAt: _selectedDate,
            );
            txnId = _editingTxnId!;
          } else {
            txnId = await ledger.postLabourPayment(
                amount: amount,
                projectId: _projectId!,
                supplierId: _supplierId!,
                paidFrom: _cashLike!,
                description: fullDesc,
                createdAt: _selectedDate);
          }
        case TxnKind.labourCredit:
          final n = int.tryParse(_workerCountCtrl.text.trim());
          final fullDesc = buildLabourMemo(
              labourType: _labourTypeName, workers: n, description: desc);
          if (_editingTxnId != null) {
            await ledger.updateTransaction(
              transactionId: _editingTxnId!,
              debitAccount: Accounts.labourCosts,
              creditAccount: Accounts.supplierPayables,
              amount: amount,
              projectId: _projectId,
              supplierId: _supplierId,
              description: fullDesc,
              createdAt: _selectedDate,
            );
            txnId = _editingTxnId!;
          } else {
            txnId = await ledger.postLabourCredit(
                amount: amount,
                projectId: _projectId!,
                supplierId: _supplierId!,
                description: fullDesc,
                createdAt: _selectedDate);
          }
        case TxnKind.supplierPay:
          if (_editingTxnId != null) {
            await ledger.updateTransaction(
              transactionId: _editingTxnId!,
              debitAccount: Accounts.supplierPayables,
              creditAccount: _cashLike!,
              amount: amount,
              projectId: _projectId,
              supplierId: _supplierId,
              description: desc,
              createdAt: _selectedDate,
            );
            txnId = _editingTxnId!;
          } else {
            txnId = await ledger.postSupplierPay(
                amount: amount,
                supplierId: _supplierId!,
                paidFrom: _cashLike!,
                projectId: _projectId,
                description: desc,
                createdAt: _selectedDate);
          }
        case TxnKind.receiveFromProject:
          if (_editingTxnId != null) {
            await ledger.updateTransaction(
              transactionId: _editingTxnId!,
              debitAccount: _cashLike!,
              creditAccount: Accounts.projectRevenue,
              amount: amount,
              projectId: _projectId,
              description: desc,
              createdAt: _selectedDate,
            );
            txnId = _editingTxnId!;
          } else {
            txnId = await ledger.postReceiveFromProject(
                amount: amount,
                projectId: _projectId!,
                receivedInto: _cashLike!,
                description: desc,
                createdAt: _selectedDate);
          }
        case TxnKind.walletTransfer:
          if (_editingTxnId != null) {
            await ledger.updateTransaction(
              transactionId: _editingTxnId!,
              debitAccount: _transferTo!,
              creditAccount: _cashLike!,
              amount: amount,
              description:
                  desc ?? 'Transfer ${_cashLike!.name} → ${_transferTo!.name}',
              createdAt: _selectedDate,
            );
            txnId = _editingTxnId!;
          } else {
            txnId = await ledger.postWalletTransfer(
                amount: amount,
                from: _cashLike!,
                to: _transferTo!,
                description: desc,
                createdAt: _selectedDate);
          }
        case TxnKind.personalDraw:
          if (_editingTxnId != null) {
            await ledger.updateTransaction(
              transactionId: _editingTxnId!,
              debitAccount: Accounts.personalDraw,
              creditAccount: _cashLike!,
              amount: amount,
              description: desc,
              createdAt: _selectedDate,
            );
            txnId = _editingTxnId!;
          } else {
            txnId = await ledger.postPersonalDraw(
                amount: amount,
                paidFrom: _cashLike!,
                description: desc,
                createdAt: _selectedDate);
          }
        case TxnKind.serviceFee:
          if (_editingTxnId != null) {
            await ledger.updateTransaction(
              transactionId: _editingTxnId!,
              debitAccount: _cashLike!,
              creditAccount: Accounts.serviceFeeIncome,
              amount: amount,
              projectId: _projectId,
              description: desc,
              createdAt: _selectedDate,
            );
            txnId = _editingTxnId!;
          } else {
            txnId = await ledger.postServiceFee(
                amount: amount,
                projectId: _projectId!,
                receivedInto: _cashLike!,
                description: desc,
                createdAt: _selectedDate);
          }
      }
      assert(txnId.isNotEmpty);
      final wasEditing = _editingTxnId != null;
      final no = (await ledger.entriesForTransaction(txnId))
          .firstOrNull
          ?.voucherNo;

      bumpLedger(ref);
      final svc = await ref.read(syncServiceFutureProvider.future);
      // ignore: unawaited_futures
      svc.syncNow();
      if (!mounted) return;
      final noText = no == null ? '' : ' No. $no';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            wasEditing
                ? '${_k.label}$noText updated'
                : '${_k.label} saved as$noText',
          ),
        ),
      );
      // Offer to WhatsApp a confirmation to the counterparty (supplier for
      // material/labour/supplier-pay, the project's client for receipts).
      // Silently skipped when that party has no number on file.
      await _maybePromptWhatsApp(amount: amount, description: desc);
      if (!mounted) return;
      final openedToEdit =
          widget.editingTxnId != null && widget.onSaved == null;
      if (wasEditing && !openedToEdit) {
        // Reached with the record bar: stay on the record, like Access.
        await _openRecord(txnId, force: true);
      } else if (widget.onSaved != null) {
        widget.onSaved!();
      } else {
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// After a save, if the transaction's counterparty has a WhatsApp number,
  /// offer to open WhatsApp with a pre-filled confirmation. Counterparty =
  /// the supplier for material/labour/supplier-pay, or the project's client
  /// for a receipt. Transfers, personal draws and counter purchases have no
  /// counterparty, so nothing is prompted. Missing number → skipped.
  Future<void> _maybePromptWhatsApp({
    required double amount,
    String? description,
  }) async {
    final entityRepo = await ref.read(entityRepoProvider.future);

    final supplierFacing = (_isMaterialBuy && !_counterPurchase) ||
        _k == TxnKind.labourPayment ||
        _k == TxnKind.labourCredit ||
        _k == TxnKind.supplierPay;

    String? number;
    String? recipientName;
    if (supplierFacing && _supplierId != null) {
      final s = await entityRepo.supplier(_supplierId!);
      number = s?.phone;
      recipientName = s?.name;
    } else if (_k == TxnKind.receiveFromProject && _projectId != null) {
      final p = await entityRepo.project(_projectId!);
      number = p?.whatsapp;
      recipientName = p?.name;
    }
    if (number == null || number.trim().isEmpty) return; // skip if missing

    String? projectName;
    if (_projectId != null) {
      projectName = (await entityRepo.project(_projectId!))?.name;
    }
    final msg = _whatsAppMessage(
        amount: amount, description: description, projectName: projectName);

    if (!mounted) return;
    final send = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.chat, color: Color(0xFF25D366)),
        title: Text('Send WhatsApp to ${recipientName ?? 'contact'}?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('To: $number'),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Theme.of(ctx).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(msg),
            ),
            const SizedBox(height: 8),
            Text(
              'Opens WhatsApp with this message pre-filled — you tap send there.',
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Skip')),
          FilledButton.icon(
              onPressed: () => Navigator.pop(ctx, true),
              icon: const Icon(Icons.send),
              label: const Text('Send')),
        ],
      ),
    );
    if (send == true) {
      final ok = await launchWhatsApp(number: number, message: msg);
      if (!ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Could not open WhatsApp on this device.')));
      }
    }
  }

  String _whatsAppMessage({
    required double amount,
    String? description,
    String? projectName,
  }) {
    final lines = <String>[
      'Bismillah Constructions',
      '',
      '${_k.label}: ${fmtMoney(amount)}',
      if (projectName != null) 'Project: $projectName',
      'Date: ${fmtDate(_selectedDate)}',
      if (description != null && description.isNotEmpty) description,
    ];
    return lines.join('\n');
  }

  Future<void> _quickAddSupplier() async {
    final p = await quickAddSupplier(context, ref);
    if (p != null && mounted) setState(() => _supplierId = p.id);
  }

  Future<void> _quickAddWallet() async {
    final w = await quickAddWallet(context, ref);
    if (w != null && mounted) setState(() => _cashLike = w);
  }

  Widget _recordBar() {
    final index = ref.watch(voucherIndexProvider).valueOrNull ?? const [];
    final records = recordsOf(index, _family);
    final pos = _editingTxnId == null
        ? null
        : records.indexWhere((r) => r.transactionId == _editingTxnId);
    final current = pos == null || pos < 0 ? null : records[pos];
    // A multi-row voucher (desktop Material sheet) opens here one line at a
    // time; say which line so the number isn't mistaken for a duplicate.
    final lines = current == null
        ? const <VoucherTxn>[]
        : records.where((r) => r.voucherNo == current.voucherNo).toList();
    final busy = _saving || _loadingTxn;
    void go(int i) => _openRecord(records[i].transactionId);
    return RecordNavigatorBar(
      number: current?.voucherNo,
      position: current == null ? null : pos! + 1,
      count: records.length,
      noun: _family.label,
      note: lines.length > 1
          ? 'line ${lines.indexOf(current!) + 1} of ${lines.length}'
          : null,
      onFirst: busy || records.isEmpty || pos == 0 ? null : () => go(0),
      onPrevious: busy || records.isEmpty || pos == 0
          ? null
          : () => go(current == null ? records.length - 1 : pos! - 1),
      onNext: busy || current == null
          ? null
          : () => pos! + 1 < records.length
              ? go(pos + 1)
              : _openRecord(null),
      onLast: busy || records.isEmpty || pos == records.length - 1
          ? null
          : () => go(records.length - 1),
      onNew: busy || _editingTxnId == null ? null : () => _openRecord(null),
      onGoTo: busy
          ? null
          : (no) => openTransactionNumber(
                context,
                ref,
                no,
                family: _family,
                onSameForm: (t) => _openRecord(t.transactionId),
              ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final projects = ref.watch(activeProjectsProvider);
    final suppliers = ref.watch(suppliersProvider);
    final cashLike = ref.watch(cashLikeAccountsProvider);
    final materialTypes = ref.watch(materialTypesProvider);
    final labourTypes = ref.watch(labourTypesProvider);

    final titleText = _editingTxnId != null
        ? 'Edit ${_k.label}'
        : (_isLabourTxn ? 'Labour' : _k.label);

    return Scaffold(
      appBar: AppBar(title: Text(titleText)),
      bottomNavigationBar: _recordBar(),
      body: _loadingTxn
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_locked) ...[
                _LockedBanner(onEdit: () => setState(() => _locked = false)),
                const SizedBox(height: 12),
              ],
              // Read-only while locked: neither taps nor Tab reach a field.
              ExcludeFocus(
                excluding: _locked,
                child: AbsorbPointer(
                absorbing: _locked,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
              _RoutingSummary(
                  kind: _isMaterialBuy && _counterPurchase
                      ? TxnKind.materialCounter
                      : _k),
              const SizedBox(height: 16),

              // ── Entry Date (Backdating) ──────────────────────────────────
              InkWell(
                onTap: () async {
                  // Backdating only: a future-dated entry would sit outside
                  // every "as of today" balance until that day arrives. An
                  // already-future txn being edited stays selectable so
                  // initialDate <= lastDate holds.
                  final today = DateTime.now();
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _selectedDate,
                    firstDate: DateTime(2000),
                    lastDate: _selectedDate.isAfter(today) ? _selectedDate : today,
                  );
                  if (picked != null) {
                    setState(() {
                      final now = DateTime.now();
                      _selectedDate = DateTime(
                        picked.year,
                        picked.month,
                        picked.day,
                        now.hour,
                        now.minute,
                        now.second,
                      );
                    });
                  }
                },
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Entry Date (Tap to backdate)',
                    suffixIcon: Icon(Icons.calendar_today),
                    helperText: 'Tap to select a previous transaction date',
                  ),
                  child: Text(
                    fmtDate(_selectedDate),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // ── Material type + quantity ──────────────────────────────────
              if (_isMaterialBuy) ...[
                _MaterialTypePicker(
                  current: _materialType,
                  onChanged: (v) => setState(() => _materialType = v),
                ),
                const SizedBox(height: 12),
                // Quantity is optional — when given it feeds the price-trend
                // report (which needs a real per-unit rate); when left blank
                // the buy is tracked by its memo alone. The label adapts to
                // the selected type's unit of measure.
                materialTypes.when(
                  loading: () => const SizedBox.shrink(),
                  error: (e, st) => const SizedBox.shrink(),
                  data: (types) {
                    final sel = types.firstWhereOrNull(
                        (t) => t.name == _materialType);
                    final uom = sel?.uom;
                    final hasUom = uom != null && uom.isNotEmpty;
                    return TextFormField(
                      controller: _quantityCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                          decimal: true),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(
                            RegExp(r'[0-9.]')),
                      ],
                      decoration: InputDecoration(
                        labelText: hasUom
                            ? 'Quantity ($uom)'
                            : 'Quantity',
                        helperText: hasUom
                            ? 'Optional — how many $uom purchased '
                              '(enables price trend)'
                            : 'Optional — set a unit of measure in '
                              'Manage → Material Types to track price trend',
                      ),
                      validator: (v) {
                        // Optional: blank is fine. Only a non-empty value
                        // must parse to a positive number.
                        if (v == null || v.trim().isEmpty) return null;
                        final n = double.tryParse(v.trim());
                        if (n == null || n <= 0) {
                          return 'Must be greater than zero';
                        }
                        return null;
                      },
                    );
                  },
                ),
                const SizedBox(height: 12),
              ],

              // ── Labour type ───────────────────────────────────────────────
              if (_isLabourTxn) ...[
                _LabourTypePicker(
                  current: _labourTypeName,
                  labourTypes: labourTypes,
                  onChanged: (name, type) => setState(() {
                    _labourTypeName = name;
                    // Pre-fill amount hint when a default rate is set.
                    if (type?.defaultDailyRate != null &&
                        _amountCtrl.text.isEmpty) {
                      _amountCtrl.text = fmtMoney(type!.defaultDailyRate!);
                    }
                  }),
                ),
                const SizedBox(height: 12),
              ],

              // ── Worker count (labour) ─────────────────────────────────────
              if (_isLabourTxn) ...[
                TextFormField(
                  controller: _workerCountCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                  ],
                  decoration: const InputDecoration(
                    labelText: 'Number of Workers (optional)',
                    helperText:
                        'How many labourers showed up for this period',
                  ),
                ),
                const SizedBox(height: 12),
              ],

              // ── Amount ───────────────────────────────────────────────────
              TextFormField(
                controller: _amountCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                  const ThousandsSeparatorInputFormatter(),
                ],
                style: const TextStyle(
                    fontSize: 28, fontWeight: FontWeight.w600),
                decoration: const InputDecoration(
                  labelText: 'Amount (Rs)',
                  prefixText: 'Rs ',
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return 'Enter an amount';
                  final n = double.tryParse(v.replaceAll(',', ''));
                  if (n == null || n <= 0) return 'Must be a positive number';
                  return null;
                },
              ),

              const SizedBox(height: 16),

              if (_needsProject)
                AsyncView<List<Project>>(
                  value: projects,
                  data: (list) => SearchableDropdown<String>(
                    value: _projectId,
                    items: list.map((p) => p.id).toList(),
                    labelOf: (id) =>
                        list.firstWhere((p) => p.id == id).name,
                    labelText: 'Project *',
                    hintText: 'Search projects…',
                    onChanged: (v) => setState(() => _projectId = v),
                    validator: (v) =>
                        v == null ? 'Project is required' : null,
                  ),
                ),

              if (_needsOptionalProject) ...[
                const SizedBox(height: 12),
                AsyncView<List<Project>>(
                  value: projects,
                  data: (list) => SearchableDropdown<String?>(
                    value: _projectId,
                    items: [null, ...list.map((p) => p.id)],
                    labelOf: (id) => id == null
                        ? '— None —'
                        : list.firstWhere((p) => p.id == id).name,
                    labelText:
                        'Project (optional — links payment to project)',
                    hintText: 'Search projects…',
                    onChanged: (v) => setState(() => _projectId = v),
                  ),
                ),
              ],

              if (_needsSupplier) ...[
                const SizedBox(height: 12),
                AsyncView<List<Party>>(
                  value: suppliers,
                  data: (list) {
                    // Every supplier, whatever its legacy category: labour
                    // was removed, so the category no longer splits pickers.
                    // Labour kinds are only reachable when editing an old
                    // labour entry.
                    final isLabourPick = _isLabourTxn;
                    final filtered = list;
                    if (_supplierId != null &&
                        !filtered.any((s) => s.id == _supplierId)) {
                      _supplierId = null;
                    }
                    return WithQuickAdd(
                      tooltip: isLabourPick
                          ? 'New labour provider'
                          : 'New supplier',
                      onAdd: _quickAddSupplier,
                      child: SearchableDropdown<String>(
                        value: _supplierId,
                        items: filtered.map((s) => s.id).toList(),
                        labelOf: (id) =>
                            filtered.firstWhere((s) => s.id == id).name,
                        searchOf: (id) =>
                            filtered.firstWhere((s) => s.id == id).phone ??
                            '',
                        labelText: isLabourPick
                            ? 'Labour Provider *'
                            : 'Supplier *',
                        hintText: filtered.isEmpty
                            ? 'None yet — add with +'
                            : 'Search by name or phone…',
                        onChanged: (v) => setState(() => _supplierId = v),
                        validator: (v) =>
                            v == null ? 'Select a supplier' : null,
                      ),
                    );
                  },
                ),
              ],

              if (_isMaterialBuy || _isLabourTxn) ...[
                const SizedBox(height: 12),
                _CashBox(
                  value: _isMaterialBuy ? _counterPurchase : _labourPaid,
                  enabled: _isMaterialBuy || _editingTxnId == null,
                  creditText: _isMaterialBuy
                      ? 'On credit — owed to the supplier'
                      : 'On credit — wages owed to the worker',
                  cashText: _isMaterialBuy
                      ? 'Paid in cash at the counter — no supplier credit'
                      : 'Paid now — clears any wages already owed first',
                  onChanged: (v) => setState(() {
                    if (_isMaterialBuy) {
                      _counterPurchase = v;
                      // Counter purchases have no supplier.
                      if (v) _supplierId = null;
                    } else {
                      _labourPaid = v;
                    }
                    // Back on credit: drop the wallet so stale state can't
                    // leak into _save().
                    if (!v) _cashLike = null;
                  }),
                ),
              ],

              if (_needsCashLike) ...[
                const SizedBox(height: 12),
                AsyncView<List<Account>>(
                  value: cashLike,
                  data: (accounts) {
                    // A loaded entry's wallet comes from the chart lookup;
                    // swap in the picker's own item (same id, real name) so
                    // the field shows the wallet's name.
                    _cashLike = _cashLike == null
                        ? accounts.firstOrNull
                        : accounts.firstWhereOrNull(
                            (a) => a.id == _cashLike!.id);
                    return WithQuickAdd(
                      tooltip: 'New wallet / bank',
                      onAdd: _quickAddWallet,
                      child: SearchableDropdown<Account>(
                        value: _cashLike,
                        items: accounts,
                        labelOf: (a) => a.name,
                        labelText: switch (_k) {
                          TxnKind.receiveFromProject => 'Receive Into',
                          TxnKind.serviceFee => 'Receive Into',
                          TxnKind.walletTransfer => 'From Wallet',
                          _ => 'Pay From',
                        },
                        hintText: 'Search wallets…',
                        onChanged: (v) =>
                            setState(() => _cashLike = v ?? _cashLike),
                        validator: (v) => v == null ? 'Pick a wallet' : null,
                      ),
                    );
                  },
                ),
              ],

              if (_isWalletTransfer) ...[
                const SizedBox(height: 12),
                AsyncView<List<Account>>(
                  value: cashLike,
                  data: (accounts) {
                    if (accounts.length < 2) {
                      return const Text(
                          'Add at least 2 banks/wallets to transfer between them.');
                    }
                    _transferTo = (_transferTo == null
                            ? null
                            : accounts.firstWhereOrNull(
                                (a) => a.id == _transferTo!.id)) ??
                        accounts.firstWhere((a) => a.id != _cashLike?.id,
                            orElse: () => accounts.first);
                    return SearchableDropdown<Account>(
                      value: _transferTo,
                      items: accounts,
                      labelOf: (a) => a.name,
                      labelText: 'To Wallet',
                      hintText: 'Search wallets…',
                      onChanged: (v) =>
                          setState(() => _transferTo = v ?? _transferTo),
                    );
                  },
                ),
                const SizedBox(height: 8),
                Text(
                  'Note: Inter-wallet movement does not reduce supplier payables.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],

              if (_isPersonalDraw) ...[
                const SizedBox(height: 8),
                Text(
                  'Recorded as a Personal/Daily Draw. Project liabilities remain intact.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],

              const SizedBox(height: 12),
              TextFormField(
                controller: _descCtrl,
                decoration: const InputDecoration(
                  labelText: 'Description / Memo (optional)',
                ),
                maxLines: 3,
                minLines: 2,
              ),
                  ],
                ),
              ),
              ),
              const SizedBox(height: 24),
              if (_locked)
                FilledButton.icon(
                  onPressed: () => setState(() => _locked = false),
                  icon: const Icon(Icons.edit),
                  label: const Text('Edit'),
                )
              else
                Row(
                  children: [
                    if (_editingTxnId != null) ...[
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _saving
                              ? null
                              : () => _openRecord(_editingTxnId),
                          icon: const Icon(Icons.close),
                          label: const Text('Cancel'),
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      flex: 2,
                      child: FilledButton.icon(
                        onPressed: _saving ? null : _save,
                        icon: _saving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.check),
                        label: Text(
                          _saving
                              ? 'Saving…'
                              : (_editingTxnId != null
                                  ? 'Update Transaction'
                                  : 'Save Transaction'),
                        ),
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: 12),
              const _OfflineNote(),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoutingSummary extends StatelessWidget {
  const _RoutingSummary({required this.kind});
  final TxnKind kind;

  ({String dr, String cr}) _route() => switch (kind) {
        TxnKind.materialBuy => (
            dr: Accounts.materialCosts.name,
            cr: Accounts.supplierPayables.name
          ),
        TxnKind.materialCounter => (
            dr: Accounts.materialCosts.name,
            cr: 'Cash / Bank'
          ),
        TxnKind.labourPayment => (
            dr: Accounts.labourCosts.name,
            cr: 'Cash / Bank'
          ),
        TxnKind.labourCredit => (
            dr: Accounts.labourCosts.name,
            cr: Accounts.supplierPayables.name
          ),
        TxnKind.supplierPay => (
            dr: Accounts.supplierPayables.name,
            cr: 'Cash / Bank'
          ),
        TxnKind.receiveFromProject => (
            dr: 'Cash / Bank',
            cr: Accounts.projectRevenue.name
          ),
        TxnKind.walletTransfer => (
            dr: 'Destination Wallet',
            cr: 'Source Wallet'
          ),
        TxnKind.personalDraw => (
            dr: Accounts.personalDraw.name,
            cr: 'Cash / Bank'
          ),
        TxnKind.serviceFee => (
            dr: 'Cash / Bank',
            cr: Accounts.serviceFeeIncome.name
          ),
      };

  @override
  Widget build(BuildContext context) {
    final r = _route();
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Posting',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
          const SizedBox(height: 4),
          Text('Dr  ${r.dr}'),
          Text('     Cr  ${r.cr}'),
        ],
      ),
    );
  }
}

/// Shown above a saved record while it is read-only.
class _LockedBanner extends StatelessWidget {
  const _LockedBanner({required this.onEdit});
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(Icons.lock_outline,
              size: 18, color: scheme.onSecondaryContainer),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Saved record, read only. Tap Edit to change it.',
              style: TextStyle(color: scheme.onSecondaryContainer),
            ),
          ),
          TextButton.icon(
            onPressed: onEdit,
            icon: const Icon(Icons.edit, size: 18),
            label: const Text('Edit'),
          ),
        ],
      ),
    );
  }
}

class _OfflineNote extends ConsumerWidget {
  const _OfflineNote();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Text(
      'Saved locally first. Cloud sync runs automatically when online.',
      textAlign: TextAlign.center,
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant),
    );
  }
}

/// Dropdown of every material category from `material_types`, plus a
/// "+ Manage…" button to add new types without leaving the form.
class _MaterialTypePicker extends ConsumerWidget {
  const _MaterialTypePicker({required this.current, required this.onChanged});

  final String? current;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final typesAsync = ref.watch(materialTypesProvider);
    return typesAsync.when(
      loading: () => const LinearProgressIndicator(),
      error: (e, _) => Text('Could not load material types: $e'),
      data: (types) {
        if (types.isEmpty) {
          return _EmptyTypes(
            onAdd: () async {
              final name = await quickAddMaterialType(context, ref);
              if (name != null) onChanged(name);
            },
          );
        }
        final selected =
            types.any((t) => t.name == current) ? current : types.first.name;
        if (selected != current) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            onChanged(selected);
          });
        }
        return Row(
          children: [
            Expanded(
              child: SearchableDropdown<String>(
                value: selected,
                items: types.map((t) => t.name).toList(),
                labelOf: (name) => name,
                labelText: 'Material Type *',
                hintText: 'Search material types…',
                onChanged: onChanged,
                validator: (v) =>
                    v == null || v.isEmpty ? 'Pick a material type' : null,
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              tooltip: 'New material',
              icon: const Icon(Icons.add),
              onPressed: () async {
                final name = await quickAddMaterialType(context, ref);
                if (name != null) onChanged(name);
              },
            ),
          ],
        );
      },
    );
  }
}

/// Dropdown of labour types, only for editing a legacy labour entry (labour
/// was removed, so no new types can be added).
class _LabourTypePicker extends ConsumerWidget {
  const _LabourTypePicker({
    required this.current,
    required this.labourTypes,
    required this.onChanged,
  });

  final String? current;
  final AsyncValue<List<LabourTypeDef>> labourTypes;
  final void Function(String? name, LabourTypeDef? type) onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return labourTypes.when(
      loading: () => const LinearProgressIndicator(),
      error: (e, _) => Text('Could not load labour types: $e'),
      data: (types) {
        if (types.isEmpty) return const SizedBox.shrink();
        final selType =
            types.firstWhereOrNull((t) => t.name == current);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: SearchableDropdown<String?>(
                    value: current,
                    items: [null, ...types.map((t) => t.name)],
                    labelOf: (name) => name ?? '— None —',
                    labelText: 'Labour Type (optional)',
                    hintText: 'Search labour types…',
                    onChanged: (v) {
                      final t = types.firstWhereOrNull((t) => t.name == v);
                      onChanged(v, t);
                    },
                  ),
                ),
              ],
            ),
            // Detail card shown when a type with metadata is selected.
            if (selType != null &&
                (selType.description != null ||
                    selType.defaultDailyRate != null)) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Theme.of(context)
                      .colorScheme
                      .surfaceContainerHighest
                      .withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (selType.description != null) ...[
                      Text(selType.description!,
                          style: Theme.of(context).textTheme.bodySmall),
                    ],
                    if (selType.defaultDailyRate != null)
                      Text(
                        'Default daily rate: ${fmtMoney(selType.defaultDailyRate!)}',
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _EmptyTypes extends StatelessWidget {
  const _EmptyTypes({required this.onAdd});
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    // Column layout keeps the message full-width so it never wraps
    // character by character.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'No material types yet.',
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            icon: const Icon(Icons.add),
            label: const Text('Add material type'),
            onPressed: onAdd,
          ),
        ),
      ],
    );
  }
}

/// "Cash" checkbox shared by Material Buy and Labour. Unticked = on credit
/// (the default); ticking it reveals the wallet picker below.
class _CashBox extends StatelessWidget {
  const _CashBox({
    required this.value,
    required this.enabled,
    required this.creditText,
    required this.cashText,
    required this.onChanged,
  });

  final bool value;
  final bool enabled;
  final String creditText;
  final String cashText;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: CheckboxListTile(
        controlAffinity: ListTileControlAffinity.leading,
        title: const Text('Cash'),
        subtitle: Text(value ? cashText : creditText),
        value: value,
        onChanged: enabled ? (v) => onChanged(v ?? false) : null,
      ),
    );
  }
}
