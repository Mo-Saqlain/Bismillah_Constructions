/// Ledger descriptions for material and labour entries. Shared by the
/// single-entry transaction form and the desktop expense sheets so an entry
/// reads the same in every ledger no matter which screen recorded it.
library;

/// "100.0" → "100", "12.50" → "12.5", "3.25" → "3.25".
String trimZero(double v) {
  final s = v.toStringAsFixed(2);
  if (s.endsWith('.00')) return s.substring(0, s.length - 3);
  if (s.endsWith('0')) return s.substring(0, s.length - 1);
  return s;
}

/// Quantity is optional. When given it is echoed into the memo as
/// "qty uom · @ unit price", e.g.
///   "Cement · 100 bag · @ Rs 1000/bag · for foundation"
/// and a quantity-less buy reads e.g. "Cement · for foundation".
String buildMaterialMemo({
  required String materialType,
  required String uom,
  required double amount,
  double? quantity,
  String? description,
}) {
  String? qtyStr;
  String? unitPriceStr;
  if (quantity != null && quantity > 0) {
    final unitPrice = amount / quantity;
    qtyStr = '${trimZero(quantity)}${uom.isNotEmpty ? ' $uom' : ''}';
    unitPriceStr = uom.isNotEmpty
        ? '@ Rs ${trimZero(unitPrice)}/$uom'
        : '@ Rs ${trimZero(unitPrice)}';
  }
  return [materialType, ?qtyStr, ?unitPriceStr, ?description].join(' · ');
}

/// "Mason · 4 workers · roof slab". Null when there is nothing to say.
String? buildLabourMemo({
  String? labourType,
  int? workers,
  String? description,
}) {
  final memo = [
    if (labourType != null && labourType.isNotEmpty) labourType,
    if (workers != null && workers > 0)
      '$workers worker${workers == 1 ? '' : 's'}',
    ?description,
  ].join(' · ');
  return memo.isEmpty ? null : memo;
}

/// The operator's own note inside a saved material memo — what
/// [buildMaterialMemo] was given as `description`. Editing loads this back
/// into the note field so saving again doesn't wrap the memo twice. A memo
/// that doesn't start with the generated part (written by hand or by an
/// older version) is returned whole.
String? materialNoteFromMemo(
  String? memo, {
  required String materialType,
  required String uom,
  required double amount,
  double? quantity,
}) {
  if (memo == null || memo.isEmpty) return null;
  final prefix = buildMaterialMemo(
      materialType: materialType, uom: uom, amount: amount, quantity: quantity);
  if (memo == prefix) return null;
  if (memo.startsWith('$prefix · ')) {
    final note = memo.substring(prefix.length + 3);
    return note.isEmpty ? null : note;
  }
  return memo;
}
