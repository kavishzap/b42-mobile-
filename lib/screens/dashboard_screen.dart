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
    final orders = controller.ordersToday;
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
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _stat(colors, icon: Icons.payments_outlined, label: 'Today’s sales', value: formatRs(controller.todayTotal))),
                const SizedBox(width: 12),
                Expanded(
                  child: _stat(
                    colors,
                    icon: Icons.receipt_long,
                    label: 'Orders today',
                    value: '$orders ${orders == 1 ? 'order' : 'orders'}',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: Column(
              children: [
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: _action(label: 'New order', icon: Icons.point_of_sale, color: colors.primary, onPressed: controller.openNewSale)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _action(
                          label: 'Open Drawer',
                          icon: Icons.account_balance_wallet,
                          color: const Color(0xff059669),
                          onPressed: controller.printerBusy ? null : controller.openDrawer,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: _action(
                          label: 'Compile bill',
                          icon: Icons.receipt_long,
                          color: const Color(0xffd97706),
                          onPressed: () => controller.setNav(3),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _action(
                          label: 'Coming soon',
                          icon: Icons.lock_outline,
                          color: colors.muted,
                          onPressed: null,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _action({required String label, required IconData icon, required Color color, required VoidCallback? onPressed}) {
    return FilledButton.icon(
      style: FilledButton.styleFrom(
        backgroundColor: color,
        foregroundColor: Colors.white,
        disabledBackgroundColor: color.withValues(alpha: 0.45),
        disabledForegroundColor: Colors.white,
        textStyle: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
        iconSize: 32,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      onPressed: onPressed,
      icon: Icon(icon),
      label: Text(label),
    );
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
