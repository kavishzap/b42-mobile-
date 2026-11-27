import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../domain/barcode_wedge.dart';
import '../domain/pricing.dart';
import '../state/pos_controller.dart';
import '../theme/pos_theme.dart';
import '../widgets/pos_card.dart';

class SalesScreen extends StatefulWidget {
  const SalesScreen({super.key, required this.controller});

  final PosController controller;

  @override
  State<SalesScreen> createState() => _SalesScreenState();
}

class _SalesScreenState extends State<SalesScreen> {
  final _search = TextEditingController();
  final _tendered = TextEditingController();
  final _searchFocus = FocusNode();
  final _tenderedFocus = FocusNode();
  final _gramsFocus = <String, FocusNode>{};
  final _gramsText = <String, TextEditingController>{};
  final _wedge = BarcodeWedge();
  String _query = '';
  int _cartRevision = 0;
  String? _printedSaleId;
  bool _showPrint = false;

  PosController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    controller.addListener(_onController);
    HardwareKeyboard.instance.addHandler(_onHardwareKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onHardwareKey);
    controller.removeListener(_onController);
    _search.dispose();
    _tendered.dispose();
    _searchFocus.dispose();
    _tenderedFocus.dispose();
    for (final node in _gramsFocus.values) {
      node.dispose();
    }
    for (final field in _gramsText.values) {
      field.dispose();
    }
    super.dispose();
  }

  void _onController() {
    if (!mounted) return;
    if (controller.cartRevision != _cartRevision) {
      _cartRevision = controller.cartRevision;
      _search.clear();
      _tendered.clear();
      _query = '';
    }
    final sale = controller.completed;
    if (sale != null && sale.status != 'void' && sale.id != _printedSaleId) {
      _printedSaleId = sale.id;
      _showPrint = true;
    }
    final id = controller.takeFocusProduct();
    if (id != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _gramsFocus[id]?.requestFocus();
      });
    }
    setState(_syncGrams);
  }

  void _syncGrams() {
    final ids = controller.cart.where((line) => line.soldBy == SoldBy.weight).map((line) => line.productId).toSet();
    for (final id in _gramsFocus.keys.toList()) {
      if (ids.contains(id)) continue;
      _gramsFocus.remove(id)?.dispose();
      _gramsText.remove(id)?.dispose();
    }
    for (final line in controller.cart.where((line) => line.soldBy == SoldBy.weight)) {
      _gramsFocus.putIfAbsent(line.productId, FocusNode.new);
      _gramsText.putIfAbsent(line.productId, () {
        return TextEditingController(text: line.grams <= 0 ? '' : _gramsLabel(line.grams));
      });
    }
  }

  bool _onHardwareKey(KeyEvent event) {
    if (controller.navIndex != 1 || !controller.settings.scannerEnabled) return false;
    if (event is! KeyDownEvent) return false;
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return false;
    final enter = event.logicalKey == LogicalKeyboardKey.enter || event.logicalKey == LogicalKeyboardKey.numpadEnter;
    final result = _wedge.onKey(
      nowMs: DateTime.now().millisecondsSinceEpoch,
      fieldFocused: _fieldFocused,
      enter: enter || event.character == '\n',
      character: enter ? null : event.character,
    );
    final focused = _focusedController;
    if (result.removeCount > 0 && focused != null) {
      final count = result.removeCount;
      final target = focused;
      WidgetsBinding.instance.addPostFrameCallback((_) => _removeSuffix(target, count));
    }
    if (result.barcode != null) controller.onBarcode(result.barcode!);
    return result.swallow;
  }

  bool get _fieldFocused => _searchFocus.hasFocus || _tenderedFocus.hasFocus || _gramsFocus.values.any((node) => node.hasFocus);

  TextEditingController? get _focusedController {
    if (_searchFocus.hasFocus) return _search;
    if (_tenderedFocus.hasFocus) return _tendered;
    for (final entry in _gramsFocus.entries) {
      if (entry.value.hasFocus) return _gramsText[entry.key];
    }
    return null;
  }

  void _removeSuffix(TextEditingController field, int count) {
    if (count <= 0 || field.text.isEmpty) return;
    final cut = count > field.text.length ? field.text.length : count;
    final next = field.text.substring(0, field.text.length - cut);
    field.value = TextEditingValue(text: next, selection: TextSelection.collapsed(offset: next.length));
  }

  @override
  Widget build(BuildContext context) {
    final colors = colorsOf(context);
    final products = _query.trim().isEmpty
        ? controller.products
        : controller.products.where((product) => product.name.toLowerCase().contains(_query.trim().toLowerCase())).toList();
    return Stack(
      children: [
        Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final sideBySide = constraints.maxWidth >= 720;
          final catalog = Column(
            children: [
              TextField(
                controller: _search,
                focusNode: _searchFocus,
                decoration: const InputDecoration(labelText: 'Search products by name', prefixIcon: Icon(Icons.search)),
                onChanged: (value) => setState(() => _query = value),
              ),
              const SizedBox(height: 12),
              Expanded(child: _productList(products, colors, sideBySide ? constraints.maxWidth * 0.4 : constraints.maxWidth)),
            ],
          );
          final cart = _cart(colors);
          if (!sideBySide) {
            return Column(
              children: [
                Expanded(flex: 5, child: catalog),
                const SizedBox(height: 12),
                Expanded(flex: 6, child: cart),
              ],
            );
          }
          return Row(
            children: [
              Expanded(flex: 4, child: catalog),
              const SizedBox(width: 16),
              Expanded(flex: 6, child: cart),
            ],
          );
        },
      ),
        ),
        if (_showPrint && controller.completed != null)
          Positioned.fill(
            child: _SavedTick(
              key: ValueKey(controller.completed!.id),
              onDone: () {
                if (mounted) setState(() => _showPrint = false);
              },
            ),
          ),
      ],
    );
  }

  Widget _productList(List<Product> products, PosColors colors, double paneWidth) {
    if (controller.catalogError != null) {
      return Center(child: Text(controller.catalogError!, style: const TextStyle(color: Color(0xffdc2626))));
    }
    if (products.isEmpty) {
      return Center(child: Text('No products match.', style: TextStyle(color: colors.muted)));
    }
    final columns = paneWidth >= 720 ? 3 : 2;
    return GridView.builder(
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        mainAxisExtent: 108,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
      ),
      itemCount: products.length,
      itemBuilder: (context, index) {
        final product = products[index];
        final price = product.soldBy == SoldBy.weight ? '${formatRs(product.sellingPrice)} / kg' : formatRs(product.sellingPrice);
        final soldBy = product.soldBy == SoldBy.weight ? 'kg' : 'pcs';
        return Material(
          color: colors.card,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: controller.cartLocked ? null : () => controller.addProduct(product),
            child: Ink(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: colors.border),
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16, height: 1.2),
                    ),
                    const Spacer(),
                    Text(soldBy, style: TextStyle(color: colors.muted, fontSize: 13)),
                    const SizedBox(height: 2),
                    Text(price, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: colors.primary, fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _cart(PosColors colors) {
    final quote = controller.quote;
    final completed = controller.completed;
    return PosCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(completed == null ? 'Cart' : completed.number, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
          if (completed?.status == 'void')
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text('This sale is void.', style: TextStyle(color: Color(0xffdc2626), fontWeight: FontWeight.w600)),
            ),
          const SizedBox(height: 8),
          Expanded(
            child: controller.cart.isEmpty
                ? Align(alignment: Alignment.topLeft, child: Text('Scan or tap a product.', style: TextStyle(color: colors.muted)))
                : ListView.separated(
                    itemCount: controller.cart.length,
                    separatorBuilder: (_, _) => Divider(color: colors.border, height: 16),
                    itemBuilder: (context, index) => _line(index, colors, quote),
                  ),
          ),
          const SizedBox(height: 8),
          if (completed == null) ...[
            TextField(
              controller: _tendered,
              focusNode: _tenderedFocus,
              enabled: !controller.cartLocked,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Cash tendered', isDense: true, prefixIcon: Icon(Icons.payments_outlined)),
              onChanged: controller.setTendered,
            ),
            const SizedBox(height: 8),
          ],
          _totals(colors, quote, completed),
          if (controller.saleError != null) ...[
            const SizedBox(height: 8),
            Text(controller.saleError!, style: const TextStyle(color: Color(0xffdc2626))),
          ],
          const SizedBox(height: 12),
          if (completed == null)
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    onPressed: controller.chargeBusy ? null : controller.charge,
                    child: controller.chargeBusy
                        ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Text('Charge'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(onPressed: controller.cartLocked || controller.cart.isEmpty ? null : controller.clearCart, child: const Text('Clear')),
                ),
              ],
            )
          else
            Row(
              children: [
                Expanded(flex: 2, child: FilledButton(onPressed: controller.openNewSale, child: const Text('New sale'))),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: completed.status == 'void' || !completed.number.startsWith('INV-') ? null : _confirmVoid,
                    child: const Text('Void'),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _qtyButton({required IconData icon, required VoidCallback? onPressed}) {
    return IconButton(
      onPressed: onPressed,
      icon: Icon(icon),
      visualDensity: VisualDensity.compact,
      style: IconButton.styleFrom(
        minimumSize: const Size(40, 40),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }

  Widget _line(int index, PosColors colors, CartQuote? quote) {
    final line = controller.cart[index];
    final price = quote == null ? null : quote.lines[index];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(line.name, style: const TextStyle(fontWeight: FontWeight.w600))),
            IconButton(
              onPressed: controller.cartLocked ? null : () => controller.removeLine(line.productId),
              icon: const Icon(Icons.close),
              tooltip: 'Remove',
            ),
          ],
        ),
        Row(
          children: [
            if (line.soldBy == SoldBy.piece) ...[
              _qtyButton(icon: Icons.remove, onPressed: controller.cartLocked ? null : () => controller.decrement(line.productId)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(formatCount(line.pieces), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              ),
              _qtyButton(icon: Icons.add, onPressed: controller.cartLocked ? null : () => controller.increment(line.productId)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(formatRs(line.sellingPrice), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: colors.muted)),
              ),
            ] else ...[
              SizedBox(
                width: 96,
                child: TextField(
                  controller: _gramsText[line.productId],
                  focusNode: _gramsFocus[line.productId],
                  enabled: !controller.cartLocked,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Grams', isDense: true),
                  onChanged: (value) => controller.setGrams(line.productId, value),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text('${formatRs(line.sellingPrice)} / kg', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: colors.muted)),
              ),
            ],
            const SizedBox(width: 8),
            Text(formatRs(price?.screenAmount ?? 0), style: const TextStyle(fontWeight: FontWeight.w700)),
          ],
        ),
      ],
    );
  }

  Widget _totals(PosColors colors, CartQuote? quote, CompletedSale? completed) {
    final presentation = completed?.presentation ?? quote?.presentation ?? controller.company.presentation;
    final net = completed?.net ?? quote?.net ?? 0;
    final vat = completed?.vat ?? quote?.vat ?? 0;
    final due = completed?.due ?? quote?.due ?? 0;
    final tendered = completed?.tendered ?? (controller.payMethod == PayMethod.cash ? parseMoney(controller.tenderedText) : null);
    final change = completed?.change ?? (tendered == null ? null : roundMoney(tendered - due));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (presentation == VatPresentation.exclusive) ...[
          _pair(colors, 'Net', formatRs(net)),
          _pair(colors, 'VAT 15%', formatRs(vat)),
        ],
        _pair(colors, 'Total', formatRs(due), strong: true),
        if (presentation == VatPresentation.inclusive) ...[
          Text('Includes VAT', style: TextStyle(color: colors.muted)),
          _pair(colors, 'VAT', formatRs(vat)),
        ],
        if (controller.payMethod == PayMethod.cash && change != null && tendered != null) _pair(colors, 'Change', formatRs(change), strong: true),
      ],
    );
  }

  Widget _pair(PosColors colors, String label, String value, {bool strong = false}) {
    final style = TextStyle(fontWeight: strong ? FontWeight.w700 : FontWeight.w500, fontSize: strong ? 20 : 16, color: colors.text);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Text(label, style: style),
          const Spacer(),
          Text(value, style: style),
        ],
      ),
    );
  }

  Future<void> _confirmVoid() async {
    final sale = controller.completed;
    if (sale == null) return;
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
    if (yes == true) await controller.voidSale();
  }
}

class _SavedTick extends StatefulWidget {
  const _SavedTick({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  State<_SavedTick> createState() => _SavedTickState();
}

class _SavedTickState extends State<_SavedTick> with SingleTickerProviderStateMixin {
  late final AnimationController _motion;

  @override
  void initState() {
    super.initState();
    _motion = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
    _motion.forward().whenComplete(() {
      Future<void>.delayed(const Duration(milliseconds: 450), () {
        if (mounted) widget.onDone();
      });
    });
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scale = CurvedAnimation(parent: _motion, curve: Curves.easeOutBack);
    return ColoredBox(
      color: const Color(0x66111827),
      child: Center(
        child: ScaleTransition(
          scale: scale,
          child: Container(
            width: 112,
            height: 112,
            decoration: const BoxDecoration(color: Color(0xff059669), shape: BoxShape.circle),
            child: const Icon(Icons.check, color: Colors.white, size: 68),
          ),
        ),
      ),
    );
  }
}

String _gramsLabel(double grams) {
  if (grams == grams.roundToDouble()) return grams.toInt().toString();
  return grams.toString();
}
