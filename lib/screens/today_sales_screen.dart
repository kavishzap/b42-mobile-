import 'package:flutter/material.dart';

import '../data/pos_api.dart';
import '../domain/pricing.dart';
import '../state/pos_controller.dart';
import '../theme/pos_theme.dart';
import '../widgets/pos_card.dart';

class TodaySalesScreen extends StatelessWidget {
  const TodaySalesScreen({super.key, required this.controller});

  final PosController controller;

  @override
  Widget build(BuildContext context) {
    final colors = colorsOf(context);
    final sales = controller.todaySales;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (controller.todaySalesError != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(controller.todaySalesError!, style: const TextStyle(color: Color(0xffdc2626))),
            ),
          Expanded(
            child: PosCard(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
              child: RefreshIndicator(
                onRefresh: controller.refreshTodaySales,
                child: sales.isEmpty
                    ? ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text('No orders yet.', style: TextStyle(color: colors.muted)),
                          ),
                        ],
                      )
                    : ListView.separated(
                        physics: const AlwaysScrollableScrollPhysics(),
                        itemCount: sales.length,
                        separatorBuilder: (_, _) => Divider(height: 1, color: colors.border),
                        itemBuilder: (context, index) => _row(context, colors, sales[index]),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, PosColors colors, PastSale sale) {
    final voided = sale.status == 'void';
    final method = sale.method == 'bank' ? 'Card' : 'Cash';
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      title: Text(sale.number, style: TextStyle(fontWeight: FontWeight.w700, color: voided ? colors.muted : colors.text)),
      subtitle: Text(
        [
          _when(sale.createdAt),
          sale.customerName.isEmpty ? 'Cash sale' : sale.customerName,
          method,
          if (sale.notes.isNotEmpty) sale.notes,
        ].join(' · '),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: colors.muted),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(formatRs(sale.total), style: TextStyle(fontWeight: FontWeight.w700, color: voided ? colors.muted : colors.text)),
          const SizedBox(width: 8),
          IconButton(
            tooltip: 'Print',
            onPressed: controller.printerBusy ? null : () => controller.reprint(sale),
            icon: const Icon(Icons.print),
          ),
          if (voided)
            Text('Void', style: TextStyle(color: const Color(0xffdc2626), fontWeight: FontWeight.w700))
          else
            OutlinedButton(onPressed: () => _confirmVoid(context, sale), child: const Text('Void')),
        ],
      ),
    );
  }

  String _when(DateTime value) {
    return formatClock(value.toLocal());
  }

  Future<void> _confirmVoid(BuildContext context, PastSale sale) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Void this sale?'),
        content: Text('${sale.number} stays on record. The number is not reused.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Void')),
        ],
      ),
    );
    if (yes == true) await controller.voidPastSale(sale);
  }
}
