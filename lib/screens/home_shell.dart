import 'package:flutter/material.dart';

import '../state/pos_controller.dart';
import '../theme/pos_theme.dart';
import 'bill_screen.dart';
import 'dashboard_screen.dart';
import 'orders_screen.dart';
import 'sales_screen.dart';
import 'settings_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.controller});

  final PosController controller;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  static const _titles = ['Dashboard', 'New order', 'Orders', 'Compile bill', 'Settings'];

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onChange);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onChange);
    super.dispose();
  }

  void _onChange() {
    final message = widget.controller.takeToast();
    if (!mounted) return;
    if (message != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final colors = colorsOf(context);
    final size = MediaQuery.sizeOf(context);
    final wide = size.width >= 700;
    final pages = [
      DashboardScreen(controller: controller),
      SalesScreen(controller: controller),
      OrdersScreen(controller: controller),
      BillScreen(controller: controller),
      SettingsScreen(controller: controller),
    ];
    final index = controller.navIndex.clamp(0, pages.length - 1);
    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: SafeArea(
        child: Row(
          children: [
            if (wide) _rail(index),
            Expanded(
              child: Column(
                children: [
                  _header(colors, controller.company.displayName, _titles[index]),
                  Expanded(child: IndexedStack(index: index, children: pages)),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: index,
              onDestinationSelected: controller.setNav,
              destinations: const [
                NavigationDestination(icon: Icon(Icons.space_dashboard_outlined), selectedIcon: Icon(Icons.space_dashboard), label: 'Dashboard'),
                NavigationDestination(icon: Icon(Icons.point_of_sale_outlined), selectedIcon: Icon(Icons.point_of_sale), label: 'New order'),
                NavigationDestination(icon: Icon(Icons.list_alt_outlined), selectedIcon: Icon(Icons.list_alt), label: 'Orders'),
                NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: 'Compile bill'),
                NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings), label: 'Settings'),
              ],
            ),
    );
  }

  Widget _rail(int index) {
    const items = [
      (Icons.space_dashboard_outlined, Icons.space_dashboard, 'Dashboard', Color(0xff3d9eff)),
      (Icons.point_of_sale_outlined, Icons.point_of_sale, 'New order', Color(0xff2ee6a6)),
      (Icons.list_alt_outlined, Icons.list_alt, 'Orders', Color(0xffc4b5fd)),
      (Icons.receipt_long_outlined, Icons.receipt_long, 'Compile bill', Color(0xff9aa3b5)),
      (Icons.settings_outlined, Icons.settings, 'Settings', Color(0xffc084fc)),
    ];
    return ColoredBox(
      color: const Color(0xff14161c),
      child: SizedBox(
        width: 76,
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 18),
          children: [
            for (var i = 0; i < items.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: _railItem(
                  selected: index == i,
                  icon: index == i ? items[i].$2 : items[i].$1,
                  label: items[i].$3,
                  color: items[i].$4,
                  onTap: () => widget.controller.setNav(i),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _railItem({
    required bool selected,
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: label,
      child: Center(
        child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: selected ? const Color(0xff2a2e38) : Colors.transparent,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Icon(icon, color: color, size: 26),
        ),
        ),
      ),
    );
  }

  Widget _header(PosColors colors, String name, String section) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.card,
        border: Border(bottom: BorderSide(color: colors.border)),
      ),
      child: SizedBox(
        height: 56,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: colors.text),
                ),
              ),
              const SizedBox(width: 16),
              Text(section, style: TextStyle(color: colors.muted, fontSize: 15, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }
}
