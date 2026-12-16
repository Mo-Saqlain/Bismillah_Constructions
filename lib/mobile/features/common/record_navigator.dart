import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bismillah_constructions/shared/core/constants.dart';
import 'package:bismillah_constructions/shared/data/repositories/ledger_repository.dart';
import 'package:bismillah_constructions/shared/providers/providers.dart';
import 'package:bismillah_constructions/mobile/features/transactions/transaction_form_screen.dart';

/// The saved transactions a form steps through: its own kind only, not
/// deleted, and not opening balances or reversals (those have no form).
List<VoucherTxn> recordsOf(List<VoucherTxn> index, TxnKind family) => [
      for (final t in index)
        if (t.hasForm && !t.isDeleted && t.kind == family) t,
    ];

/// "Go to number". Opens the transaction numbered [no]: in the current form
/// through [onSameForm] when it is [family]'s kind, otherwise offers to open
/// it in its own form. With no [family] (History) it always opens its form.
Future<void> openTransactionNumber(
  BuildContext context,
  WidgetRef ref,
  int no, {
  TxnKind? family,
  void Function(VoucherTxn txn)? onSameForm,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  // Replaces any message still showing (e.g. "saved"), which would
  // otherwise hold this answer back in the queue.
  void say(String msg, [SnackBarAction? action]) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg), action: action));

  final index = await ref.read(voucherIndexProvider.future);
  final matches = index.where((t) => t.voucherNo == no).toList();
  if (matches.isEmpty) {
    say('There is no transaction No. $no.');
    return;
  }
  final live = matches.where((t) => !t.isDeleted).toList();
  if (live.isEmpty) {
    say('No. $no was deleted. Turn on "Show deleted" in History to see or '
        'restore it.');
    return;
  }
  final t = live.first;
  if (t.isOpening) {
    say('No. $no is an opening balance. Change it from the supplier, '
        'project or bank screen.');
    return;
  }
  if (t.isReversal) {
    say('No. $no is a reversing entry and has no form to edit.');
    return;
  }
  if (family != null && t.kind == family && onSameForm != null) {
    onSameForm(t);
    return;
  }

  Future<void> open() async {
    if (!context.mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TransactionFormScreen(
          kind: t.kind,
          editingTxnId: t.transactionId,
        ),
      ),
    );
    bumpLedger(ref);
  }

  if (family == null) {
    await open();
  } else {
    say('No. $no is a ${t.kind.label}.',
        SnackBarAction(label: 'Open', onPressed: open));
  }
}

/// Record bar along the bottom of every transaction form, after the Access
/// "Record: |◀ ◀ [ n ] ▶ ▶| ▶*" strip. The box shows the transaction number;
/// typing another number and pressing Enter jumps to it.
class RecordNavigatorBar extends StatefulWidget {
  const RecordNavigatorBar({
    super.key,
    required this.number,
    required this.position,
    required this.count,
    required this.noun,
    this.note,
    this.onFirst,
    this.onPrevious,
    this.onNext,
    this.onLast,
    this.onNew,
    this.onGoTo,
  });

  /// Transaction number on screen; null for a new, unsaved record.
  final int? number;

  /// 1-based place of the record among [count]; null for a new record.
  final int? position;
  final int count;

  /// What the form records, e.g. "Supplier Payment".
  final String noun;

  /// Extra detail after the count, e.g. "line 2 of 3".
  final String? note;

  final VoidCallback? onFirst;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final VoidCallback? onLast;
  final VoidCallback? onNew;
  final ValueChanged<int>? onGoTo;

  @override
  State<RecordNavigatorBar> createState() => _RecordNavigatorBarState();
}

class _RecordNavigatorBarState extends State<RecordNavigatorBar> {
  final _ctrl = TextEditingController();
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _sync();
    // Leaving the box without pressing Enter puts the current number back.
    _focus.addListener(() {
      if (!_focus.hasFocus) setState(_sync);
    });
  }

  @override
  void didUpdateWidget(RecordNavigatorBar old) {
    super.didUpdateWidget(old);
    if (old.number != widget.number && !_focus.hasFocus) _sync();
  }

  void _sync() => _ctrl.text = widget.number?.toString() ?? '';

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _submit(String v) {
    final no = int.tryParse(v.trim());
    _focus.unfocus();
    if (no == null || no == widget.number) {
      setState(_sync);
      return;
    }
    widget.onGoTo?.call(no);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final small = theme.textTheme.bodySmall;

    Widget btn(IconData icon, String tip, VoidCallback? onTap) => IconButton(
          tooltip: tip,
          visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
          padding: EdgeInsets.zero,
          iconSize: 22,
          icon: Icon(icon),
          onPressed: onTap,
        );

    final status = widget.position == null
        ? 'New ${widget.noun} · ${widget.count} saved'
        : '${widget.position} of ${widget.count}'
            '${widget.note == null ? '' : ' · ${widget.note}'}';

    return Material(
      color: scheme.surfaceContainerHighest,
      child: SafeArea(
        top: false,
        child: Container(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: scheme.outlineVariant)),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
            children: [
              Text('No.', style: small?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(width: 4),
              btn(Icons.first_page, 'First record', widget.onFirst),
              btn(Icons.chevron_left, 'Previous record', widget.onPrevious),
              SizedBox(
                width: 76,
                child: TextField(
                  controller: _ctrl,
                  focusNode: _focus,
                  enabled: widget.onGoTo != null,
                  textAlign: TextAlign.center,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.go,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  style: const TextStyle(fontWeight: FontWeight.w700),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: 'New',
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 6, vertical: 8),
                    filled: true,
                    fillColor: scheme.surface,
                    border: const OutlineInputBorder(),
                  ),
                  onSubmitted: _submit,
                ),
              ),
              btn(Icons.chevron_right, 'Next record', widget.onNext),
              btn(Icons.last_page, 'Last record', widget.onLast),
              btn(Icons.note_add_outlined, 'New record', widget.onNew),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  status,
                  style: small,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
