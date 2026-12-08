import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../alerts/late_beep.dart';
import '../data/pos_api.dart';
import '../domain/pricing.dart';
import '../state/pos_controller.dart';
import '../theme/pos_theme.dart';
import '../widgets/pos_card.dart';

class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key, required this.controller});

  final PosController controller;

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> with SingleTickerProviderStateMixin {
  String _status = '';
  int _statusReset = 0;
  DateTime _now = DateTime.now();
  int _lastBeepMs = 0;
  Timer? _tick;
  late final AnimationController _pulse;

  PosController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 700))..repeat(reverse: true);
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
  }

  @override
  void dispose() {
    _tick?.cancel();
    _pulse.dispose();
    super.dispose();
  }

  void _onTick() {
    if (!mounted) return;
    final now = DateTime.now();
    setState(() => _now = now);
    if (controller.navIndex != 2 || !controller.settings.lateBeep) return;
    final late = _visible().any((order) => order.isLate(now));
    if (!late) return;
    final ms = now.millisecondsSinceEpoch;
    if (ms - _lastBeepMs < 3000) return;
    _lastBeepMs = ms;
    LateBeep.play();
    HapticFeedback.heavyImpact();
  }

  List<ServiceOrder> _visible() {
    final orders = controller.serviceOrders.where((order) => _status.isEmpty || kitchenStatus(order.status) == _status).toList();
    orders.sort((a, b) {
      final rank = _kitchenRank(a.status).compareTo(_kitchenRank(b.status));
      if (rank != 0) return rank;
      final byTime = a.createdAt.compareTo(b.createdAt);
      if (byTime != 0) return byTime;
      return a.number.compareTo(b.number);
    });
    return orders;
  }

  int _kitchenRank(String status) {
    switch (kitchenStatus(status)) {
      case 'open':
      case 'preparing':
        return 0;
      case 'completed':
        return 1;
      default:
        return 2;
    }
  }

  Color _statusColor(String status) {
    switch (kitchenStatus(status)) {
      case 'open':
        return const Color(0xff2563eb);
      case 'preparing':
        return const Color(0xffd97706);
      case 'completed':
        return const Color(0xff059669);
      case 'cancelled':
        return const Color(0xff64748b);
      default:
        return colorsOf(context).muted;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = colorsOf(context);
    final orders = _visible();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 44,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      _filter(colors, '', 'All'),
                      for (final status in orderStatuses) _filter(colors, status, orderStatusLabel(status)),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _soundToggle(colors),
            ],
          ),
          if (controller.ordersError != null) ...[
            const SizedBox(height: 8),
            Text(controller.ordersError!, style: const TextStyle(color: Color(0xffdc2626))),
          ],
          const SizedBox(height: 12),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth >= 760 ? 2 : 1;
                return RefreshIndicator(
                  onRefresh: controller.refreshOrders,
                  child: orders.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: [
                            Text(
                              controller.serviceOrders.isEmpty ? 'No orders yet.' : 'No orders with this status.',
                              style: TextStyle(color: colors.muted),
                            ),
                          ],
                        )
                      : ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          itemCount: (orders.length / columns).ceil(),
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final start = index * columns;
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                for (var slot = 0; slot < columns; slot++) ...[
                                  if (slot > 0) const SizedBox(width: 8),
                                  Expanded(
                                    child: start + slot < orders.length
                                        ? _card(orders[start + slot], colors)
                                        : const SizedBox.shrink(),
                                  ),
                                ],
                              ],
                            );
                          },
                        ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _soundToggle(PosColors colors) {
    final on = controller.settings.lateBeep;
    return TextButton.icon(
      onPressed: () => controller.updateSettings(controller.settings.copyWith(lateBeep: !on)),
      icon: Icon(on ? Icons.volume_up : Icons.volume_off, color: on ? colors.primary : colors.muted),
      label: Text(on ? 'Sound on' : 'Sound off', style: TextStyle(color: on ? colors.primary : colors.muted)),
    );
  }

  Widget _filter(PosColors colors, String status, String label) {
    final selected = _status == status;
    final color = status.isEmpty ? colors.primary : _statusColor(status);
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        avatar: status.isEmpty ? null : CircleAvatar(backgroundColor: color, radius: 5),
        label: Text(label),
        selected: selected,
        selectedColor: color.withValues(alpha: 0.16),
        side: BorderSide(color: selected ? color : colors.border),
        labelStyle: TextStyle(color: selected ? color : colors.text, fontWeight: FontWeight.w700, fontSize: 13),
        onSelected: (_) => setState(() => _status = status),
      ),
    );
  }

  Widget _card(ServiceOrder order, PosColors colors) {
    final late = order.isLate(_now);
    final guest = [order.customerName, order.customerPhone].where((value) => value.isNotEmpty).join(' · ');
    final extra = [
      _timing(order),
      if (order.notes.isNotEmpty) order.notes,
    ].where((value) => value.isNotEmpty).join(' · ');
    final tint = _statusColor(order.status);
    final card = PosCard(
      padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  order.number,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: late ? const Color(0xffdc2626) : null),
                ),
              ),
              if (late)
                Container(
                  margin: const EdgeInsets.only(right: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(color: const Color(0xffdc2626), borderRadius: BorderRadius.circular(999)),
                  child: const Text('LATE', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 11)),
                ),
              Text(formatClock(order.createdAt.toLocal()), style: TextStyle(color: colors.muted, fontSize: 12)),
              const SizedBox(width: 4),
              Flexible(child: _statusMenu(order)),
            ],
          ),
          if (order.zoneName.isNotEmpty || order.tableName.isNotEmpty || guest.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text.rich(
              TextSpan(
                style: TextStyle(color: colors.muted, fontSize: 13),
                children: [
                  if (order.zoneName.isNotEmpty)
                    TextSpan(
                      text: order.zoneName,
                      style: TextStyle(color: colors.text, fontWeight: FontWeight.w800, fontSize: 16),
                    ),
                  if (order.zoneName.isNotEmpty && order.tableName.isNotEmpty) const TextSpan(text: '  ·  '),
                  if (order.tableName.isNotEmpty)
                    TextSpan(
                      text: order.tableName,
                      style: TextStyle(color: colors.text, fontWeight: FontWeight.w800, fontSize: 16),
                    ),
                  if (guest.isNotEmpty) TextSpan(text: '  ·  $guest'),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          const SizedBox(height: 4),
          Text(
            order.items.isEmpty ? 'No dishes.' : order.items.map((item) => '${formatCount(item.quantity)}× ${item.name}').join('  ·  '),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 14, color: order.items.isEmpty ? colors.muted : colors.text, height: 1.25),
          ),
          if (extra.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              extra,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: late ? const Color(0xffdc2626) : colors.muted, fontSize: 12, fontWeight: late ? FontWeight.w700 : FontWeight.w500),
            ),
          ],
        ],
      ),
    );
    final marked = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border(left: BorderSide(color: tint, width: 6)),
      ),
      child: card,
    );
    if (!late) return marked;
    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, child) {
        final t = _pulse.value;
        return DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Color.lerp(const Color(0xfffecaca), const Color(0xffdc2626), t)!, width: 2 + t * 2),
            boxShadow: [
              BoxShadow(color: const Color(0xffdc2626).withValues(alpha: 0.12 + 0.38 * t), blurRadius: 16, spreadRadius: t * 2),
            ],
          ),
          child: child,
        );
      },
      child: marked,
    );
  }

  Widget _statusMenu(ServiceOrder order) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 148),
      child: DropdownButtonFormField<String>(
        key: ValueKey('${order.id}-${order.status}-$_statusReset'),
        initialValue: orderStatuses.contains(kitchenStatus(order.status)) ? kitchenStatus(order.status) : null,
        isDense: true,
        isExpanded: true,
        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _statusColor(order.status)),
        decoration: const InputDecoration(isDense: true, contentPadding: EdgeInsets.fromLTRB(8, 6, 0, 6)),
        items: [
          for (final status in orderStatuses)
            DropdownMenuItem(
              value: status,
              child: Text(
                orderStatusLabel(status),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _statusColor(status)),
              ),
            ),
        ],
        onChanged: controller.updatingOrderId == order.id
            ? null
            : (value) {
                if (value != null && value != kitchenStatus(order.status)) _confirmStatus(order, value);
              },
      ),
    );
  }

  String _timing(ServiceOrder order) {
    final due = order.readyAt;
    final minutes = order.prepMinutes;
    if (due == null || minutes == null) return '';
    if (order.isLate(_now)) {
      final lateBy = _now.difference(due).inMinutes;
      return lateBy <= 0 ? 'Prep $minutes min · late' : 'Prep $minutes min · late by $lateBy min';
    }
    final left = due.difference(_now).inMinutes;
    return left <= 0 ? 'Prep $minutes min · due now' : 'Prep $minutes min · due in $left min';
  }

  Future<void> _confirmStatus(ServiceOrder order, String next) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Change status?'),
        content: Text('Set ${order.number} to ${orderStatusLabel(next)}?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Change')),
        ],
      ),
    );
    if (!mounted) return;
    if (yes != true) {
      setState(() => _statusReset += 1);
      return;
    }
    await controller.changeOrderStatus(order.id, next);
  }
}
