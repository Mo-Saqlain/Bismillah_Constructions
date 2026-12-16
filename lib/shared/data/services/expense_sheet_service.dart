import 'package:bismillah_constructions/shared/core/constants.dart';
import 'package:bismillah_constructions/shared/core/txn_memo.dart';
import 'package:bismillah_constructions/shared/data/repositories/entity_repository.dart';
import 'package:bismillah_constructions/shared/data/repositories/ledger_repository.dart';

/// One row of the material sheet.
///
/// [counter] = counter purchase: paid on the spot from [paidFrom], no
/// supplier credit (Dr Material Costs / Cr wallet). Otherwise it is a credit
/// buy from [supplierId] (Dr Material Costs / Cr Supplier Payables).
class MaterialSheetLine {
  const MaterialSheetLine({
    required this.materialType,
    required this.amount,
    this.uom = '',
    this.supplierId,
    this.quantity,
    this.counter = false,
    this.paidFrom,
    this.memo,
    this.transactionId,
  });

  final String materialType;
  final String uom;
  final double amount;
  final String? supplierId;
  final double? quantity;
  final bool counter;
  final Account? paidFrom;
  final String? memo;

  /// The saved transaction this line edits; null for a new line.
  final String? transactionId;
}

/// Outcome of saving a sheet. Lines are saved in order and saving stops at
/// the first failure, so lines `[0, saved)` are in the ledger (with
/// [transactionIds] in the same order) and lines from [failedIndex] on are
/// not. An invalid line is caught before anything is saved (then [saved] is
/// 0).
class SheetPostResult {
  const SheetPostResult(this.transactionIds,
      {this.voucherId, this.voucherNo, this.failedIndex, this.error});
  final List<String> transactionIds;

  /// Pass back on a retry so the rest of the sheet joins the same number.
  final String? voucherId;

  /// The sheet's transaction number; null when nothing was saved.
  final int? voucherNo;
  final int? failedIndex;
  final Object? error;

  int get saved => transactionIds.length;
  bool get ok => failedIndex == null;
}

/// Posts a multi-row Material Buy sheet through the canonical ledger methods, so
/// every row is exactly what the single-entry form would have recorded.
///
/// Not one SQL transaction: each `_post` opens its own, and sqflite can't
/// nest them. Instead every line is validated up front and the caller drops
/// the saved lines on a partial failure, so retrying never double-posts.
class ExpenseSheetService {
  ExpenseSheetService(this._ledger, this._entities);

  final LedgerRepository _ledger;
  final EntityRepository _entities;

  static String? validateMaterial(MaterialSheetLine l) {
    if (l.materialType.trim().isEmpty) return 'Pick a material';
    if (!(l.amount > 0)) return 'Amount must be more than 0';
    if (l.quantity != null && !(l.quantity! > 0)) {
      return 'Quantity must be more than 0';
    }
    if (l.counter) {
      if (l.paidFrom == null) return 'Pick the wallet it was paid from';
    } else if (l.supplierId == null || l.supplierId!.isEmpty) {
      return 'Pick a supplier (or tick Counter)';
    }
    return null;
  }

  /// One timestamp per line, 1 ms apart, so the ledger keeps the sheet's row
  /// order (FIFO aging walks entries by time). Shifted
  /// back when needed so every line stays on the chosen calendar day — the
  /// date filters bucket by day.
  static List<DateTime> lineTimes(DateTime base, int count) {
    if (count <= 0) return const [];
    var start = base;
    final last = start.add(Duration(milliseconds: count - 1));
    if (last.day != base.day) {
      start = base.subtract(Duration(milliseconds: count - 1));
    }
    return [
      for (var i = 0; i < count; i++) start.add(Duration(milliseconds: i)),
    ];
  }

  /// Saves the sheet as one voucher — one transaction number for every
  /// line. A new sheet passes no [voucherId]: the first line's transaction
  /// id becomes it. A line with a [MaterialSheetLine.transactionId] edits that
  /// transaction (keeping its number); the rest are posted into the voucher.
  /// [removedTransactionIds] (lines deleted from a saved sheet) are soft
  /// deleted. A retry with the same [voucherId] after a partial failure
  /// joins the same number, so pass the returned ids back as the lines'
  /// transaction ids to avoid posting them twice.
  Future<SheetPostResult> postMaterialSheet({
    required String projectId,
    required DateTime date,
    required List<MaterialSheetLine> lines,
    String? voucherId,
    List<String> removedTransactionIds = const [],
    Set<int> unchangedLines = const {},
  }) async {
    for (var i = 0; i < lines.length; i++) {
      final err = validateMaterial(lines[i]);
      if (err != null) {
        return SheetPostResult(const [],
            failedIndex: i, error: ArgumentError(err));
      }
    }
    for (final id in removedTransactionIds) {
      await _ledger.softDeleteTransaction(id, note: 'Removed from sheet');
    }
    final times = lineTimes(date, lines.length);
    final ids = <String>[];
    var vId = voucherId;
    for (var i = 0; i < lines.length; i++) {
      final l = lines[i];
      final existing = l.transactionId;
      if (existing != null && unchangedLines.contains(i)) {
        ids.add(existing);
        continue;
      }
      try {
        final memo = buildMaterialMemo(
          materialType: l.materialType,
          uom: l.uom,
          amount: l.amount,
          quantity: l.quantity,
          description: l.memo,
        );
        if (existing != null) {
          await _ledger.updateTransaction(
            transactionId: existing,
            debitAccount: Accounts.materialCosts,
            creditAccount:
                l.counter ? l.paidFrom! : Accounts.supplierPayables,
            amount: l.amount,
            projectId: projectId,
            supplierId: l.counter ? null : l.supplierId,
            description: memo,
            createdAt: times[i],
            materialType: l.materialType,
            quantity: l.quantity,
            unit: l.uom.isNotEmpty ? MaterialUnitX.fromDb(l.uom) : null,
          );
          ids.add(existing);
          continue;
        }
        final String txnId;
        if (l.counter) {
          txnId = await _ledger.postMaterialCounter(
            amount: l.amount,
            projectId: projectId,
            paidFrom: l.paidFrom!,
            description: memo,
            createdAt: times[i],
            voucherId: vId,
          );
        } else {
          txnId = await _ledger.postMaterialBuy(
            amount: l.amount,
            projectId: projectId,
            supplierId: l.supplierId!,
            description: memo,
            createdAt: times[i],
            voucherId: vId,
          );
        }
        vId ??= txnId;
        // Same v13 linkage the form writes: the inventory row shares the
        // transaction id so soft delete mirrors onto it.
        await _entities.logMaterialPurchase(
          projectId: projectId,
          supplierId: l.counter ? null : l.supplierId,
          transactionId: txnId,
          materialType: l.materialType,
          price: l.amount,
          quantity: l.quantity,
          unit: l.uom.isNotEmpty ? MaterialUnitX.fromDb(l.uom) : null,
          createdAt: times[i],
        );
        ids.add(txnId);
      } catch (e) {
        return SheetPostResult(ids,
            voucherId: vId,
            voucherNo: await _voucherNo(ids),
            failedIndex: i,
            error: e);
      }
    }
    return SheetPostResult(ids,
        voucherId: vId, voucherNo: await _voucherNo(ids));
  }

  Future<int?> _voucherNo(List<String> ids) async {
    if (ids.isEmpty) return null;
    final legs = await _ledger.entriesForTransaction(ids.first);
    return legs.firstOrNull?.voucherNo;
  }
}
