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
  });

  final String materialType;
  final String uom;
  final double amount;
  final String? supplierId;
  final double? quantity;
  final bool counter;
  final Account? paidFrom;
  final String? memo;
}

/// One row of the labour sheet.
///
/// [paid] = paid now from [paidFrom] via `postLabourPayment`, which settles
/// wages already owed to the worker before booking new labour cost.
/// Otherwise it is labour on credit (Dr Labour Costs / Cr Supplier Payables).
class LabourSheetLine {
  const LabourSheetLine({
    required this.supplierId,
    required this.amount,
    this.labourType,
    this.workers,
    this.paid = false,
    this.paidFrom,
    this.memo,
  });

  final String supplierId;
  final double amount;
  final String? labourType;
  final int? workers;
  final bool paid;
  final Account? paidFrom;
  final String? memo;
}

/// Outcome of posting a sheet. Lines are posted in order and posting stops
/// at the first failure, so lines `[0, saved)` are in the ledger and lines
/// from [failedIndex] on are not. An invalid line is caught before anything
/// is posted (then [saved] is 0).
class SheetPostResult {
  const SheetPostResult(this.transactionIds, {this.failedIndex, this.error});
  final List<String> transactionIds;
  final int? failedIndex;
  final Object? error;

  int get saved => transactionIds.length;
  bool get ok => failedIndex == null;
}

/// Posts a multi-row expense sheet through the canonical ledger methods, so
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

  static String? validateLabour(LabourSheetLine l) {
    if (l.supplierId.isEmpty) return 'Pick a labour provider';
    if (!(l.amount > 0)) return 'Amount must be more than 0';
    if (l.workers != null && l.workers! <= 0) {
      return 'Workers must be more than 0';
    }
    if (l.paid && l.paidFrom == null) return 'Pick the wallet it was paid from';
    return null;
  }

  /// One timestamp per line, 1 ms apart, so the ledger keeps the sheet's row
  /// order (FIFO aging and labour smart-settle walk entries by time). Shifted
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

  Future<SheetPostResult> postMaterialSheet({
    required String projectId,
    required DateTime date,
    required List<MaterialSheetLine> lines,
  }) async {
    for (var i = 0; i < lines.length; i++) {
      final err = validateMaterial(lines[i]);
      if (err != null) {
        return SheetPostResult(const [],
            failedIndex: i, error: ArgumentError(err));
      }
    }
    final times = lineTimes(date, lines.length);
    final ids = <String>[];
    for (var i = 0; i < lines.length; i++) {
      final l = lines[i];
      try {
        final memo = buildMaterialMemo(
          materialType: l.materialType,
          uom: l.uom,
          amount: l.amount,
          quantity: l.quantity,
          description: l.memo,
        );
        final String txnId;
        if (l.counter) {
          txnId = await _ledger.postMaterialCounter(
            amount: l.amount,
            projectId: projectId,
            paidFrom: l.paidFrom!,
            description: memo,
            createdAt: times[i],
          );
        } else {
          txnId = await _ledger.postMaterialBuy(
            amount: l.amount,
            projectId: projectId,
            supplierId: l.supplierId!,
            description: memo,
            createdAt: times[i],
          );
        }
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
        return SheetPostResult(ids, failedIndex: i, error: e);
      }
    }
    return SheetPostResult(ids);
  }

  Future<SheetPostResult> postLabourSheet({
    required String projectId,
    required DateTime date,
    required List<LabourSheetLine> lines,
  }) async {
    for (var i = 0; i < lines.length; i++) {
      final err = validateLabour(lines[i]);
      if (err != null) {
        return SheetPostResult(const [],
            failedIndex: i, error: ArgumentError(err));
      }
    }
    final times = lineTimes(date, lines.length);
    final ids = <String>[];
    for (var i = 0; i < lines.length; i++) {
      final l = lines[i];
      try {
        final memo = buildLabourMemo(
          labourType: l.labourType,
          workers: l.workers,
          description: l.memo,
        );
        final txnId = l.paid
            ? await _ledger.postLabourPayment(
                amount: l.amount,
                projectId: projectId,
                supplierId: l.supplierId,
                paidFrom: l.paidFrom!,
                description: memo,
                createdAt: times[i],
              )
            : await _ledger.postLabourCredit(
                amount: l.amount,
                projectId: projectId,
                supplierId: l.supplierId,
                description: memo,
                createdAt: times[i],
              );
        ids.add(txnId);
      } catch (e) {
        return SheetPostResult(ids, failedIndex: i, error: e);
      }
    }
    return SheetPostResult(ids);
  }
}
