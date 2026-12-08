import 'package:flutter/material.dart';

import '../data/pos_api.dart';
import '../domain/pricing.dart';
import '../domain/sale_poster.dart';
import '../domain/receipt.dart';
import '../state/pos_controller.dart';
import '../theme/pos_theme.dart';
import '../widgets/pos_card.dart';

class BillScreen extends StatefulWidget {
  const BillScreen({super.key, required this.controller});

  final PosController controller;

  @override
  State<BillScreen> createState() => _BillScreenState();
}

class _BillScreenState extends State<BillScreen> {
  final _query = TextEditingController();
  final _tendered = TextEditingController();
  String _by = 'table';
  List<ServiceOrder> _orders = [];
  final _selected = <String>{};
  bool _busy = false;
  String? _error;
  int _seenNav = -1;

  PosController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _seenNav = controller.navIndex;
    controller.addListener(_onController);
    _loadToday();
  }

  @override
  void dispose() {
    controller.removeListener(_onController);
    _query.dispose();
    _tendered.dispose();
    super.dispose();
  }

  void _onController() {
    final nav = controller.navIndex;
    if (nav == 3 && _seenNav != 3) _loadToday();
    _seenNav = nav;
  }

  Future<void> _loadToday() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final orders = await controller.api.fetchTodayBillOrders(DateTime.now());
      if (!mounted) return;
      setState(() {
        _orders = orders;
        _selected.removeWhere((id) => orders.every((order) => order.id != id));
      });
    } on SaleException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Today’s orders could not be loaded.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<ServiceOrder> get _visible {
    final query = _query.text.trim().toLowerCase();
    if (query.isEmpty) return _orders;
    return _orders.where((order) => _field(order).toLowerCase().contains(query)).toList();
  }

  String _field(ServiceOrder order) {
    switch (_by) {
      case 'zone':
        return order.zoneName;
      case 'name':
        return order.customerName;
      case 'phone':
        return order.customerPhone;
      default:
        return order.tableName;
    }
  }

  List<ServiceOrder> get _picked => _orders.where((order) => _selected.contains(order.id)).toList();

  Future<void> _print() async {
    final picked = _picked;
    if (picked.isEmpty) {
      setState(() => _error = 'Tick at least one order.');
      return;
    }
    final priced = _price(picked);
    if (priced.quote.due <= 0) {
      setState(() => _error = 'The total must be more than zero.');
      return;
    }
    final tendered = parseMoney(_tendered.text);
    if (tendered == null) {
      setState(() => _error = 'Enter the cash tendered.');
      return;
    }
    if (centsOf(tendered) < centsOf(priced.quote.due)) {
      setState(() => _error = 'The cash tendered is less than the total.');
      return;
    }
    final change = roundMoney(tendered - priced.quote.due);
    setState(() => _error = null);
    await controller.printCompiledBill(
      orders: picked,
      quote: priced.quote,
      lines: priced.lines,
      method: PayMethod.cash,
      tendered: tendered,
      change: change,
      reference: '',
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = colorsOf(context);
    final picked = _picked;
    final priced = _price(picked);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final search = _searchPane(colors);
          final bill = _billPane(picked, priced);
          if (constraints.maxWidth < 700) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(flex: 3, child: search),
                const SizedBox(height: 12),
                Expanded(flex: 2, child: bill),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: 5, child: search),
              const SizedBox(width: 12),
              Expanded(flex: 4, child: bill),
            ],
          );
        },
      ),
    );
  }

  Widget _searchPane(PosColors colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Today’s orders', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final by in const ['zone', 'table', 'name', 'phone'])
              ChoiceChip(
                label: Text(_label(by)),
                selected: _by == by,
                onSelected: (_) => setState(() => _by = by),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _query,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Filter by ${_label(_by).toLowerCase()}',
                  prefixIcon: const Icon(Icons.filter_alt_outlined),
                  isDense: true,
                  suffixIcon: _query.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear',
                          onPressed: () {
                            _query.clear();
                            setState(() {});
                          },
                          icon: const Icon(Icons.close),
                        ),
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              onPressed: _busy ? null : _loadToday,
              tooltip: 'Reload today’s orders',
              icon: _busy
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.refresh),
            ),
          ],
        ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(_error!, style: const TextStyle(color: Color(0xffdc2626))),
        ],
        const SizedBox(height: 8),
        Expanded(child: _orderList(colors)),
      ],
    );
  }

  Widget _orderList(PosColors colors) {
    final visible = _visible;
    if (_orders.isEmpty || visible.isEmpty) {
      final message = _orders.isEmpty ? 'No orders today.' : 'No orders match that ${_label(_by).toLowerCase()}.';
      return RefreshIndicator(
        onRefresh: _loadToday,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            SizedBox(height: 160, child: Center(child: Text(message, style: TextStyle(color: colors.muted)))),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _loadToday,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: visible.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (context, index) => _orderTile(visible[index], colors),
      ),
    );
  }

  Widget _orderTile(ServiceOrder order, PosColors colors) {
    final checked = _selected.contains(order.id);
    final where = [order.zoneName, order.tableName].where((value) => value.isNotEmpty).join(' · ');
    final guest = [order.customerName, order.customerPhone].where((value) => value.isNotEmpty).join(' · ');
    return PosCard(
      padding: const EdgeInsets.fromLTRB(4, 6, 10, 8),
      child: InkWell(
        onTap: () => setState(() {
          if (checked) {
            _selected.remove(order.id);
          } else {
            _selected.add(order.id);
          }
        }),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            IgnorePointer(
              child: Checkbox(value: checked, onChanged: (_) {}),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(order.number, style: const TextStyle(fontWeight: FontWeight.w700)),
                  if (where.isNotEmpty)
                    Text(where, style: TextStyle(color: colors.text, fontWeight: FontWeight.w800, fontSize: 16)),
                  if (guest.isNotEmpty) Text(guest, style: TextStyle(color: colors.muted, fontSize: 13)),
                  const SizedBox(height: 4),
                  Text(
                    order.items.isEmpty
                        ? 'No dishes.'
                        : order.items.map((item) => '${formatCount(item.quantity)}× ${item.name}  ${formatRs(item.quantity * item.unitPrice)}').join('\n'),
                    style: const TextStyle(fontSize: 13, height: 1.3),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _billPane(List<ServiceOrder> picked, _Priced priced) {
    final tendered = parseMoney(_tendered.text);
    final change = tendered == null ? null : roundMoney(tendered - priced.quote.due);
    final dishes = picked.fold<double>(0, (sum, order) => sum + order.items.fold<double>(0, (inner, item) => inner + item.quantity));
    final shop = controller.company.displayName;
    return DecoratedBox(
      decoration: BoxDecoration(
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.28), blurRadius: 28, offset: const Offset(0, 16)),
        ],
      ),
      child: ClipPath(
        clipper: const _ReceiptClipper(),
        child: ColoredBox(
          color: _paper,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 26, 16, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'BILL',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontFamily: 'monospace', fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: 3, color: _ink),
                ),
                const SizedBox(height: 2),
                Text(
                  picked.isEmpty ? 'No orders ticked' : '${formatCount(dishes)} ${dishes == 1 ? 'item' : 'items'}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12, color: _inkMuted, letterSpacing: 0.6),
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: _receiptMeta('Shop', shop.isEmpty ? 'Lokal360' : shop)),
                    const SizedBox(width: 8),
                    Expanded(child: _receiptMeta('Time', formatWhen(DateTime.now()), end: true)),
                  ],
                ),
                const _ReceiptRule(),
                const Row(
                  children: [
                    Text('Item', style: _receiptLabel),
                    Spacer(),
                    Text('Price', style: _receiptLabel),
                  ],
                ),
                const SizedBox(height: 4),
                Expanded(
                  child: picked.isEmpty
                      ? const Center(
                          child: Text('Tick orders to add them.', style: TextStyle(fontFamily: 'monospace', color: _inkMuted, fontSize: 13)),
                        )
                      : ListView(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          children: [
                            for (final order in picked) ...[
                              Text(order.number, style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w800, color: _ink)),
                              if (order.zoneName.isNotEmpty) Text('zone: ${order.zoneName}', style: const TextStyle(fontFamily: 'monospace', fontSize: 12, color: _ink)),
                              if (order.tableName.isNotEmpty) Text('table no: ${order.tableName}', style: const TextStyle(fontFamily: 'monospace', fontSize: 12, color: _ink)),
                              if (order.customerName.isNotEmpty) Text('name: ${order.customerName}', style: const TextStyle(fontFamily: 'monospace', fontSize: 12, color: _ink)),
                              const SizedBox(height: 4),
                              for (final item in order.items)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 4),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '${formatCount(item.quantity)} X ${item.name}',
                                          style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700, fontSize: 14, color: _ink, height: 1.25),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        formatRs(item.quantity * item.unitPrice),
                                        style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w800, fontSize: 14, color: _ink),
                                      ),
                                    ],
                                  ),
                                ),
                              const _ReceiptRule(),
                            ],
                          ],
                        ),
                ),
                if (priced.quote.presentation == VatPresentation.exclusive) ...[
                  _moneyRow('Net', formatRs(priced.quote.net)),
                  _moneyRow('VAT 15%', formatRs(priced.quote.vat)),
                ],
                _moneyRow('TOTAL', formatRs(priced.quote.due), strong: true),
                if (priced.quote.presentation == VatPresentation.inclusive) ...[
                  const Text('Includes VAT', style: TextStyle(fontFamily: 'monospace', fontSize: 12, color: _inkMuted)),
                  _moneyRow('VAT', formatRs(priced.quote.vat)),
                ],
                const SizedBox(height: 8),
                TextField(
                  controller: _tendered,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: const TextStyle(fontFamily: 'monospace', color: _ink, fontSize: 14),
                  decoration: const InputDecoration(
                    labelText: 'Money tendered',
                    isDense: true,
                    filled: true,
                    fillColor: Color(0xffebe4d6),
                    labelStyle: TextStyle(color: _inkMuted, fontFamily: 'monospace'),
                    enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: _inkMuted)),
                    focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: _ink)),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                if (change != null) ...[
                  const SizedBox(height: 6),
                  _moneyRow(change < 0 ? 'Still due' : 'Change', formatRs(change < 0 ? -change : change), strong: true),
                ],
                const SizedBox(height: 10),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: _ink,
                    foregroundColor: _paper,
                    minimumSize: const Size(0, 44),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                  ),
                  onPressed: controller.printerBusy || picked.isEmpty ? null : _print,
                  child: controller.printerBusy
                      ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: _paper))
                      : const Text('Print bill'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _receiptMeta(String label, String value, {bool end = false}) {
    return Column(
      crossAxisAlignment: end ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Text(label, style: _receiptLabel),
        Text(
          value,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: end ? TextAlign.end : TextAlign.start,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 13, fontWeight: FontWeight.w700, color: _ink, height: 1.2),
        ),
      ],
    );
  }

  Widget _moneyRow(String label, String value, {bool strong = false}) {
    final style = TextStyle(
      fontFamily: 'monospace',
      fontWeight: FontWeight.w800,
      fontSize: strong ? 16 : 13,
      letterSpacing: strong ? 1.2 : 0,
      color: _ink,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Row(
        children: [
          Text(label, style: style),
          const Spacer(),
          Text(value, style: style.copyWith(fontSize: strong ? 18 : 13, letterSpacing: 0)),
        ],
      ),
    );
  }

  _Priced _price(List<ServiceOrder> orders) {
    final prices = <LinePrice>[];
    final lines = <ReceiptLineView>[];
    for (final order in orders) {
      for (final item in order.items) {
        final price = priceLine(
          soldBy: SoldBy.piece,
          typedQuantity: item.quantity,
          sellingPrice: item.unitPrice,
          company: controller.company,
        );
        prices.add(price);
        lines.add(
          ReceiptLineView(
            name: item.name,
            soldBy: SoldBy.piece,
            quantity: item.quantity,
            unitPrice: item.unitPrice,
            amount: price.screenAmount,
          ),
        );
      }
    }
    final net = roundMoney(prices.fold<double>(0, (sum, line) => sum + line.net));
    final vat = roundMoney(prices.fold<double>(0, (sum, line) => sum + line.vat));
    final due = controller.company.presentation == VatPresentation.inclusive
        ? roundMoney(prices.fold<double>(0, (sum, line) => sum + line.gross))
        : roundMoney(net + vat);
    return _Priced(
      quote: CartQuote(lines: prices, net: net, vat: vat, due: due, presentation: controller.company.presentation),
      lines: lines,
    );
  }
}

class _Priced {
  const _Priced({required this.quote, required this.lines});

  final CartQuote quote;
  final List<ReceiptLineView> lines;
}

const _paper = Color(0xfff4efe4);
const _ink = Color(0xff1c1917);
const _inkMuted = Color(0xff78716c);
const _receiptLabel = TextStyle(fontFamily: 'monospace', fontSize: 11, color: _inkMuted, letterSpacing: 0.4);

class _ReceiptRule extends StatelessWidget {
  const _ReceiptRule();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(height: 10, width: double.infinity, child: CustomPaint(painter: _DashPainter()));
  }
}

class _DashPainter extends CustomPainter {
  const _DashPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = _inkMuted
      ..strokeWidth = 1;
    const dash = 5.0;
    const gap = 4.0;
    var x = 0.0;
    final y = size.height / 2;
    while (x < size.width) {
      final end = x + dash > size.width ? size.width : x + dash;
      canvas.drawLine(Offset(x, y), Offset(end, y), paint);
      x += dash + gap;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _ReceiptClipper extends CustomClipper<Path> {
  const _ReceiptClipper();

  @override
  Path getClip(Size size) {
    const tooth = 10.0;
    final path = Path()..moveTo(0, tooth);
    var x = 0.0;
    var peak = true;
    while (x < size.width) {
      final next = (x + tooth).clamp(0, size.width).toDouble();
      path.lineTo(next, peak ? 0 : tooth);
      x = next;
      peak = !peak;
    }
    path.lineTo(size.width, size.height - tooth);
    x = size.width;
    peak = true;
    while (x > 0) {
      final next = (x - tooth).clamp(0, size.width).toDouble();
      path.lineTo(next, peak ? size.height : size.height - tooth);
      x = next;
      peak = !peak;
    }
    path.close();
    return path;
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

String _label(String by) {
  switch (by) {
    case 'zone':
      return 'Zone';
    case 'table':
      return 'Table';
    case 'name':
      return 'Name';
    case 'phone':
      return 'Phone';
    default:
      return by;
  }
}
