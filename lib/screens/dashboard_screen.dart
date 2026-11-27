import 'package:flutter/material.dart';

import '../domain/pricing.dart';
import '../state/pos_controller.dart';
import '../theme/pos_theme.dart';
import '../widgets/pos_card.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key, required this.controller});

  final PosController controller;

  @override
  Widget build(BuildContext context) {
    final colors = colorsOf(context);
    final wide = MediaQuery.sizeOf(context).width >= 1100;
    final printer = controller.printerConnected ? 'Connected' : 'Not connected';
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      child: Column(
        children: [
          if (controller.dashboardError != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(controller.dashboardError!, style: const TextStyle(color: Color(0xffdc2626))),
              ),
            ),
          _stats(colors, printer),
          const SizedBox(height: 16),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(flex: 3, child: _recent(colors)),
                const SizedBox(width: 16),
                SizedBox(width: wide ? 280 : 220, child: _actions(context)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _stats(PosColors colors, String printer) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _stat(colors, icon: Icons.receipt_long, label: 'Today’s sales', value: formatRs(controller.todayTotal)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _stat(colors, icon: Icons.print, label: 'Printer', value: '$printer · ${controller.settings.paper.label} paper'),
          ),
        ],
      ),
    );
  }

  Widget _actions(BuildContext context) {
    final colors = colorsOf(context);
    final labelStyle = const TextStyle(fontSize: 20, fontWeight: FontWeight.w700);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: colors.primary,
              foregroundColor: Colors.white,
              textStyle: labelStyle,
              iconSize: 32,
            ),
            onPressed: controller.openNewSale,
            icon: const Icon(Icons.point_of_sale),
            label: const Text('New sale'),
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xff059669),
              foregroundColor: Colors.white,
              disabledBackgroundColor: const Color(0xff059669).withValues(alpha: 0.4),
              disabledForegroundColor: Colors.white,
              textStyle: labelStyle,
              iconSize: 32,
            ),
            onPressed: controller.printerBusy ? null : controller.openDrawer,
            icon: const Icon(Icons.account_balance_wallet),
            label: const Text('Open cash drawer'),
          ),
        ),
      ],
    );
  }

  Widget _recent(PosColors colors) {
    return PosCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Last sales', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: colors.text)),
          const SizedBox(height: 8),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () async {
                await controller.refreshDashboard();
                await controller.refreshPrinter();
              },
              child: controller.recent.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [Text('No POS sales yet.', style: TextStyle(color: colors.muted))],
                    )
                  : ListView.separated(
                      physics: const AlwaysScrollableScrollPhysics(),
                      itemCount: controller.recent.length,
                      separatorBuilder: (_, _) => Divider(height: 1, color: colors.border),
                      itemBuilder: (context, index) {
                        final sale = controller.recent[index];
                        return ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                          title: Text(sale.number, style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text(_when(sale.createdAt), style: TextStyle(color: colors.muted)),
                          trailing: Text(formatRs(sale.total), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                          onTap: () => controller.reprint(sale),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }

  String _when(DateTime value) {
    final now = DateTime.now();
    final local = value.toLocal();
    final sameDay = local.year == now.year && local.month == now.month && local.day == now.day;
    return sameDay ? formatClock(local) : formatWhen(local);
  }

  Widget _stat(PosColors colors, {required IconData icon, required String label, required String value}) {
    return PosCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: colors.primary, size: 22),
              const SizedBox(width: 8),
              Expanded(child: Text(label, style: TextStyle(color: colors.muted))),
            ],
          ),
          const SizedBox(height: 8),
          Text(value, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: colors.text, height: 1.15)),
        ],
      ),
    );
  }
}
