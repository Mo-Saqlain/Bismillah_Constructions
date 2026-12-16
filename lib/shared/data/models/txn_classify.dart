import 'package:collection/collection.dart';

import 'package:bismillah_constructions/shared/core/constants.dart';
import 'package:bismillah_constructions/shared/data/models/journal_entry.dart';

/// Which form a saved transaction belongs to, read from its two legs.
/// Material Buy covers both the on-credit and the counter (cash) purchase,
/// since one form records both.
TxnKind inferTxnKind(List<JournalEntry> entries, Set<String> cashLikeIds) {
  if (entries.isEmpty) return TxnKind.materialBuy;
  final dr = entries.firstWhereOrNull((e) => e.debit > 0) ?? entries.first;
  final cr = entries.firstWhereOrNull((e) => e.credit > 0) ?? entries.last;

  final drId = dr.accountId;
  final crId = cr.accountId;

  if (drId == Accounts.materialCosts.id) {
    if (crId == Accounts.supplierPayables.id) return TxnKind.materialBuy;
    if (cashLikeIds.contains(crId)) return TxnKind.materialBuy;
  }
  if (drId == Accounts.labourCosts.id) {
    if (crId == Accounts.supplierPayables.id) return TxnKind.labourCredit;
    if (cashLikeIds.contains(crId)) return TxnKind.labourPayment;
  }
  if (drId == Accounts.supplierPayables.id && cashLikeIds.contains(crId)) {
    return TxnKind.supplierPay;
  }
  if (cashLikeIds.contains(drId) && crId == Accounts.projectRevenue.id) {
    return TxnKind.receiveFromProject;
  }
  if (cashLikeIds.contains(drId) && cashLikeIds.contains(crId)) {
    return TxnKind.walletTransfer;
  }
  if (drId == Accounts.personalDraw.id && cashLikeIds.contains(crId)) {
    return TxnKind.personalDraw;
  }
  if (cashLikeIds.contains(drId) && crId == Accounts.serviceFeeIncome.id) {
    return TxnKind.serviceFee;
  }

  return TxnKind.materialBuy;
}

/// The forms a kind is recorded with. Labour Payment and Labour on Credit
/// share one form (its Cash box picks between them).
TxnKind txnFormFamily(TxnKind k) => switch (k) {
      TxnKind.materialCounter => TxnKind.materialBuy,
      TxnKind.labourPayment => TxnKind.labourCredit,
      _ => k,
    };
