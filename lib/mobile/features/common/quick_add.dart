import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bismillah_constructions/shared/core/constants.dart';
import 'package:bismillah_constructions/shared/data/models/party.dart';
import 'package:bismillah_constructions/shared/providers/providers.dart';

/// Create a supplier / material type / labour type / wallet without leaving
/// the transaction being entered. Used by the mobile transaction form and
/// the desktop expense sheets.
///
/// Each helper prompts for a name (plus one optional field), creates the
/// entity, bumps the ledger and waits for the entity lists to reload before
/// returning, so the caller can select the new item straight away and its
/// dropdown can resolve the label. Returns null on cancel or failure (the
/// failure is shown as a SnackBar).

Future<(String, String)?> _promptNew(
  BuildContext context,
  String title,
  String nameLabel, {
  String? extraLabel,
  TextInputType? extraKeyboard,
}) {
  final name = TextEditingController();
  final extra = TextEditingController();
  return showDialog<(String, String)>(
    context: context,
    builder: (ctx) {
      void submit() {
        if (name.text.trim().isEmpty) return;
        Navigator.pop(ctx, (name.text.trim(), extra.text.trim()));
      }

      return AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(labelText: nameLabel),
                onSubmitted: (_) => submit(),
              ),
              if (extraLabel != null) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: extra,
                  keyboardType: extraKeyboard,
                  decoration: InputDecoration(labelText: extraLabel),
                  onSubmitted: (_) => submit(),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel')),
          FilledButton(onPressed: submit, child: const Text('Add')),
        ],
      );
    },
  );
}

Future<T?> _create<T>(
    BuildContext context, WidgetRef ref, Future<T> Function() create) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  try {
    final created = await create();
    bumpLedger(ref);
    await Future.wait([
      ref.read(suppliersProvider.future),
      ref.read(cashLikeAccountsProvider.future),
      ref.read(materialTypesProvider.future),
      ref.read(labourTypesProvider.future),
    ]);
    return created;
  } catch (e) {
    messenger?.showSnackBar(SnackBar(
        content: Text(e is StateError ? e.message : 'Could not add: $e')));
    return null;
  }
}

Future<Party?> quickAddSupplier(
    BuildContext context, WidgetRef ref, SupplierCategory category) async {
  final labour = category == SupplierCategory.labor;
  final res = await _promptNew(
    context,
    labour ? 'New labour provider' : 'New supplier',
    'Name *',
    extraLabel: 'Phone / WhatsApp (optional)',
    extraKeyboard: TextInputType.phone,
  );
  if (res == null || !context.mounted) return null;
  final entities = await ref.read(entityRepoProvider.future);
  if (!context.mounted) return null;
  return _create(context, ref,
      () => entities.createSupplier(name: res.$1, phone: res.$2, category: category));
}

/// Returns the new material type's name.
Future<String?> quickAddMaterialType(BuildContext context, WidgetRef ref) async {
  final res = await _promptNew(context, 'New material', 'Material name *',
      extraLabel: 'Unit, e.g. bag, kg, cft (optional)');
  if (res == null || !context.mounted) return null;
  final entities = await ref.read(entityRepoProvider.future);
  if (!context.mounted) return null;
  final t = await _create(
      context,
      ref,
      () => entities.addMaterialType(res.$1,
          uom: res.$2.isEmpty ? null : res.$2));
  return t?.name;
}

/// Returns the new labour type's name.
Future<String?> quickAddLabourType(BuildContext context, WidgetRef ref) async {
  final res =
      await _promptNew(context, 'New labour type', 'Labour type name *');
  if (res == null || !context.mounted) return null;
  final entities = await ref.read(entityRepoProvider.future);
  if (!context.mounted) return null;
  final t = await _create(context, ref, () => entities.addLabourType(res.$1));
  return t?.name;
}

/// Returns the new wallet as the [Account] the pickers list.
Future<Account?> quickAddWallet(BuildContext context, WidgetRef ref) async {
  final res = await _promptNew(context, 'New wallet / bank', 'Name *',
      extraLabel: 'Account no. (optional)');
  if (res == null || !context.mounted) return null;
  final entities = await ref.read(entityRepoProvider.future);
  if (!context.mounted) return null;
  final b = await _create(context, ref,
      () => entities.createBank(name: res.$1, accountNo: res.$2));
  if (b == null) return null;
  final wallets = await ref.read(cashLikeAccountsProvider.future);
  return wallets.firstWhereOrNull((w) => w.id == b.id);
}

/// A picker with a trailing "+" quick-add button.
class WithQuickAdd extends StatelessWidget {
  const WithQuickAdd({
    super.key,
    required this.child,
    required this.tooltip,
    required this.onAdd,
    this.compact = false,
  });

  final Widget child;
  final String tooltip;
  final VoidCallback? onAdd;

  /// Plain icon (dense grids) instead of a tonal filled button (forms).
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: child),
        if (compact)
          IconButton(
            tooltip: tooltip,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.add_circle_outline, size: 20),
            onPressed: onAdd,
          )
        else ...[
          const SizedBox(width: 8),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: IconButton.filledTonal(
              tooltip: tooltip,
              icon: const Icon(Icons.add),
              onPressed: onAdd,
            ),
          ),
        ],
      ],
    );
  }
}
