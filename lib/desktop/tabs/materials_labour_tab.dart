import 'package:flutter/material.dart';

import 'package:bismillah_constructions/shared/core/constants.dart';
import 'package:bismillah_constructions/mobile/features/manage/labour_types_screen.dart';
import 'package:bismillah_constructions/mobile/features/manage/material_types_screen.dart';
import 'package:bismillah_constructions/mobile/features/reports/material_escalation_screen.dart';
import 'package:bismillah_constructions/mobile/features/reports/material_price_trend_screen.dart';
import 'package:bismillah_constructions/mobile/features/transactions/transaction_form_screen.dart';
import 'package:bismillah_constructions/desktop/widgets/tab_screen_host.dart';

/// Materials & Labour tab for desktop. Combines catalog management (material &
/// labour types), credit and counter purchases, and material price analytics.
class MaterialsLabourTab extends StatelessWidget {
  const MaterialsLabourTab({super.key});

  @override
  Widget build(BuildContext context) {
    return TabScreenHost(
      screens: [
        SubScreen(Icons.category_outlined, 'Material Types',
            (_) => const MaterialTypesScreen()),
        SubScreen(Icons.badge_outlined, 'Labour Types',
            (_) => const LabourTypesScreen()),
        SubScreen(Icons.shopping_cart_outlined, 'Material Buy (Credit)',
            (reset) =>
                TransactionFormScreen(kind: TxnKind.materialBuy, onSaved: reset)),
        SubScreen(Icons.point_of_sale_outlined, 'Material Buy (Counter)',
            (reset) => TransactionFormScreen(
                kind: TxnKind.materialCounter, onSaved: reset)),
        SubScreen(Icons.schedule_outlined, 'Labour on Credit',
            (reset) =>
                TransactionFormScreen(kind: TxnKind.labourCredit, onSaved: reset)),
        SubScreen(Icons.show_chart_outlined, 'Material Price Trend',
            (_) => const MaterialPriceTrendScreen()),
        SubScreen(Icons.price_change_outlined, 'Material Escalation',
            (_) => const MaterialEscalationScreen()),
      ],
    );
  }
}

