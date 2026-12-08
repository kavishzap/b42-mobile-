import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/pos_api.dart';
import '../domain/barcode_wedge.dart';
import '../domain/pricing.dart';
import '../state/pos_controller.dart';
import '../theme/pos_theme.dart';

class SalesScreen extends StatefulWidget {
  const SalesScreen({super.key, required this.controller});

  final PosController controller;

  @override
  State<SalesScreen> createState() => _SalesScreenState();
}

class _SalesScreenState extends State<SalesScreen> {
  final _search = TextEditingController();
  final _guestName = TextEditingController();
  final _guestPhone = TextEditingController();
  final _notes = TextEditingController();
  final _searchFocus = FocusNode();
  final _guestNameFocus = FocusNode();
  final _guestPhoneFocus = FocusNode();
  final _notesFocus = FocusNode();
  final _gramsFocus = <String, FocusNode>{};
  final _gramsText = <String, TextEditingController>{};
  final _wedge = BarcodeWedge();
  String _query = '';
  String _categoryId = '';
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
    _guestName.dispose();
    _guestPhone.dispose();
    _notes.dispose();
    _searchFocus.dispose();
    _guestNameFocus.dispose();
    _guestPhoneFocus.dispose();
    _notesFocus.dispose();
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
      _guestName.clear();
      _guestPhone.clear();
      _notes.clear();
      _query = '';
      _categoryId = '';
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

  bool get _fieldFocused =>
      _searchFocus.hasFocus ||
      _guestNameFocus.hasFocus ||
      _guestPhoneFocus.hasFocus ||
      _notesFocus.hasFocus ||
      _gramsFocus.values.any((node) => node.hasFocus);

  TextEditingController? get _focusedController {
    if (_searchFocus.hasFocus) return _search;
    if (_guestNameFocus.hasFocus) return _guestName;
    if (_guestPhoneFocus.hasFocus) return _guestPhone;
    if (_notesFocus.hasFocus) return _notes;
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
    if (controller.selectedTable == null) {
      return _seating(colors);
    }
    final products = controller.menuItems.where((item) {
      if (_categoryId.isNotEmpty && item.categoryId != _categoryId) return false;
      return item.matchesQuery(_query);
    }).toList();
    return Stack(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            children: [
              _tableBar(colors),
              const SizedBox(height: 10),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final split = constraints.maxWidth >= 700;
                    final menu = _menu(colors, products, split ? constraints.maxWidth * 5 / 8 : constraints.maxWidth);
                    final order = _cart();
                    if (!split) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(flex: 3, child: menu),
                          const SizedBox(height: 12),
                          Expanded(flex: 2, child: order),
                        ],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(flex: 5, child: menu),
                        const SizedBox(width: 12),
                        Expanded(flex: 3, child: order),
                      ],
                    );
                  },
                ),
              ),
            ],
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

  Widget _menu(PosColors colors, List<Product> products, double paneWidth) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Menu', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        TextField(
          controller: _search,
          focusNode: _searchFocus,
          decoration: InputDecoration(
            hintText: 'Search dishes',
            prefixIcon: const Icon(Icons.search),
            isDense: true,
            suffixIcon: _query.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear',
                    onPressed: () {
                      _search.clear();
                      setState(() => _query = '');
                    },
                    icon: const Icon(Icons.close),
                  ),
          ),
          onChanged: (value) => setState(() => _query = value),
        ),
        const SizedBox(height: 8),
        _categoryFilters(colors),
        Expanded(child: _productList(products, colors, paneWidth)),
      ],
    );
  }

  Widget _tableBar(PosColors colors) {
    final zone = controller.selectedZone;
    final table = controller.selectedTable;
    final open = table != null && controller.openTableIds.contains(table.id);
    return Row(
      children: [
        TextButton.icon(
          onPressed: controller.clearTable,
          icon: const Icon(Icons.arrow_back, size: 18),
          label: const Text('Tables'),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(zone?.name ?? 'Zone', style: TextStyle(color: colors.muted, fontSize: 12, fontWeight: FontWeight.w600)),
              Text(table?.name ?? 'Table', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, height: 1.1)),
            ],
          ),
        ),
        if (open)
          Container(
            margin: const EdgeInsets.only(right: 8),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xffd97706).withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(999),
            ),
            child: const Text('Open order', style: TextStyle(color: Color(0xffd97706), fontWeight: FontWeight.w700, fontSize: 12)),
          ),
        TextButton(onPressed: controller.clearZone, child: const Text('Zones')),
      ],
    );
  }

  Widget _seating(PosColors colors) {
    final zone = controller.selectedZone;
    final tables = controller.tables.where((table) => table.zoneId == zone?.id).toList();
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (zone != null) IconButton(onPressed: controller.clearZone, icon: const Icon(Icons.arrow_back), tooltip: 'Zones'),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      zone == null ? 'Step 1 of 2' : 'Step 2 of 2',
                      style: TextStyle(color: colors.primary, fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                    Text(
                      zone == null ? 'Choose a zone' : zone.name,
                      style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, height: 1.15),
                    ),
                  ],
                ),
              ),
            ],
          ),
          Text(
            zone == null ? 'Pick the room, then the table.' : 'Pick the table for this order.',
            style: TextStyle(color: colors.muted, fontSize: 16),
          ),
          if (controller.floorError != null) ...[
            const SizedBox(height: 8),
            Text(controller.floorError!, style: const TextStyle(color: Color(0xffdc2626))),
          ],
          const SizedBox(height: 16),
          Expanded(child: zone == null ? _zoneGrid(colors) : _tableGrid(tables, colors)),
        ],
      ),
    );
  }

  Widget _zoneGrid(PosColors colors) {
    if (controller.zones.isEmpty) {
      return Center(child: Text('No zones are set up.', style: TextStyle(color: colors.muted)));
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 900 ? 4 : 2;
        return GridView.builder(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisExtent: 120,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
          ),
          itemCount: controller.zones.length,
          itemBuilder: (context, index) {
            final zone = controller.zones[index];
            return _choiceCard(
              colors: colors,
              title: zone.name,
              detail: zone.description,
              onTap: () => controller.selectZone(zone.id),
            );
          },
        );
      },
    );
  }

  Widget _tableGrid(List<DiningTable> tables, PosColors colors) {
    if (tables.isEmpty) {
      return Center(child: Text('No tables in this zone.', style: TextStyle(color: colors.muted)));
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 900 ? 4 : 3;
        return GridView.builder(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisExtent: 120,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
          ),
          itemCount: tables.length,
          itemBuilder: (context, index) {
            final table = tables[index];
            final open = controller.openTableIds.contains(table.id);
            final seats = table.capacity == 1 ? '1 seat' : '${table.capacity} seats';
            return _choiceCard(
              colors: colors,
              title: table.name,
              detail: open ? 'Open order · $seats' : seats,
              accent: open ? const Color(0xffd97706) : null,
              onTap: () => controller.selectTable(table.id),
            );
          },
        );
      },
    );
  }

  Widget _choiceCard({
    required PosColors colors,
    required String title,
    required String detail,
    required VoidCallback onTap,
    Color? accent,
  }) {
    return Material(
      color: colors.card,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: accent ?? colors.border, width: accent == null ? 1 : 1.6),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                const Spacer(),
                if (detail.isNotEmpty)
                  Text(detail, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: colors.muted, fontSize: 15)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _categoryFilters(PosColors colors) {
    final byId = <String, Product>{};
    for (final item in controller.menuItems) {
      if (item.categoryId.isEmpty) continue;
      byId.putIfAbsent(item.categoryId, () => item);
    }
    if (byId.isEmpty) return const SizedBox(height: 4);
    final categories = byId.values.toList()
      ..sort((a, b) {
        final order = a.categoryOrder.compareTo(b.categoryOrder);
        if (order != 0) return order;
        return a.categoryName.toLowerCase().compareTo(b.categoryName.toLowerCase());
      });
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.only(bottom: 8),
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: const Text('All'),
              selected: _categoryId.isEmpty,
              onSelected: (_) => setState(() => _categoryId = ''),
            ),
          ),
          for (final category in categories)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(category.categoryName.isEmpty ? 'Category' : category.categoryName),
                selected: _categoryId == category.categoryId,
                onSelected: (_) => setState(() => _categoryId = category.categoryId),
              ),
            ),
        ],
      ),
    );
  }

  Widget _productList(List<Product> products, PosColors colors, double paneWidth) {
    final message = controller.menuError ?? (products.isEmpty ? 'No menu items match.' : null);
    if (message != null) {
      return RefreshIndicator(
        onRefresh: controller.refreshMenu,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            SizedBox(
              height: 160,
              child: Center(child: Text(message, style: TextStyle(color: controller.menuError == null ? colors.muted : const Color(0xffdc2626)))),
            ),
          ],
        ),
      );
    }
    final columns = paneWidth >= 720 ? 3 : 2;
    return RefreshIndicator(
      onRefresh: controller.refreshMenu,
      child: GridView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        mainAxisExtent: 108,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
      ),
      itemCount: products.length,
      itemBuilder: (context, index) {
        final product = products[index];
        final price = formatRs(product.sellingPrice);
        final detail = product.alternateName.isNotEmpty ? product.alternateName : product.description;
        final count = controller.cart.where((line) => line.productId == product.id).fold<double>(0, (sum, line) => sum + line.pieces);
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
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            product.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16, height: 1.2),
                          ),
                        ),
                        if (count > 0)
                          Container(
                            margin: const EdgeInsets.only(left: 6),
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(color: colors.primary, borderRadius: BorderRadius.circular(999)),
                            child: Text(
                              formatCount(count),
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12),
                            ),
                          ),
                      ],
                    ),
                    if (detail.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(detail, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: colors.muted, fontSize: 13)),
                    ],
                    const Spacer(),
                    Text(price, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: colors.primary, fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
            ),
          ),
        );
      },
      ),
    );
  }

  Widget _cart() {
    final quote = controller.quote;
    final completed = controller.completed;
    final count = controller.cart.fold<double>(0, (sum, line) => sum + line.pieces);
    final shop = controller.company.displayName;
    final zone = controller.selectedZone?.name ?? '';
    final table = controller.selectedTable?.name ?? '';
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
                Text(
                  completed == null ? 'ORDER' : completed.number,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: completed == null ? 22 : 15,
                    fontWeight: FontWeight.w800,
                    letterSpacing: completed == null ? 3 : 0.4,
                    color: _ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  controller.cart.isEmpty ? 'No dishes yet' : '${formatCount(count)} ${count == 1 ? 'item' : 'items'}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12, color: _inkMuted, letterSpacing: 0.6),
                ),
                if (completed?.status == 'void')
                  const Padding(
                    padding: EdgeInsets.only(top: 4),
                    child: Text(
                      'VOID',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontFamily: 'monospace', color: Color(0xffdc2626), fontWeight: FontWeight.w800, letterSpacing: 2),
                    ),
                  ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: _receiptMeta('Shop', shop.isEmpty ? 'Lokal360' : shop)),
                    const SizedBox(width: 8),
                    Expanded(child: _receiptMeta('Zone', zone.isEmpty ? '—' : zone, end: true)),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: _receiptMeta('Table', table.isEmpty ? '—' : table)),
                    const SizedBox(width: 8),
                    Expanded(child: _receiptMeta('Time', formatWhen(completed?.createdAt ?? DateTime.now()), end: true)),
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
                  child: controller.cart.isEmpty
                      ? const Center(
                          child: Text(
                            'Tap a dish to add it.',
                            style: TextStyle(fontFamily: 'monospace', color: _inkMuted, fontSize: 13),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          itemCount: controller.cart.length,
                          separatorBuilder: (context, index) => const _ReceiptRule(),
                          itemBuilder: (context, index) => _line(index, quote),
                        ),
                ),
                const _ReceiptRule(),
                _orderFooter(quote, completed),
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

  Widget _orderFooter(CartQuote? quote, CompletedSale? completed) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (completed != null && completed.notes.isNotEmpty) ...[
          Text(completed.notes, style: const TextStyle(fontFamily: 'monospace', color: _inkMuted, fontSize: 12)),
          const SizedBox(height: 8),
        ],
        _totals(quote, completed),
        if (controller.saleError != null) ...[
          const SizedBox(height: 8),
          Text(controller.saleError!, style: const TextStyle(color: Color(0xffdc2626), fontFamily: 'monospace', fontSize: 12)),
        ],
        const SizedBox(height: 10),
        if (completed == null)
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: _ink,
                    foregroundColor: _paper,
                    minimumSize: const Size(0, 44),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                  ),
                  onPressed: controller.chargeBusy ? null : _askGuest,
                  child: controller.chargeBusy
                      ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: _paper))
                      : const Text('Place order'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _ink,
                    side: const BorderSide(color: _ink),
                    minimumSize: const Size(0, 44),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                  ),
                  onPressed: controller.cartLocked || controller.cart.isEmpty ? null : controller.clearCart,
                  child: const Text('Clear'),
                ),
              ),
            ],
          )
        else
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: _ink,
                    foregroundColor: _paper,
                    minimumSize: const Size(0, 44),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                  ),
                  onPressed: controller.openNewSale,
                  child: const Text('New order'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _ink,
                    side: const BorderSide(color: _ink),
                    minimumSize: const Size(0, 44),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                  ),
                  onPressed: completed.status == 'void' || !completed.number.startsWith('INV-') ? null : _confirmVoid,
                  child: const Text('Void'),
                ),
              ),
            ],
          ),
      ],
    );
  }

  Widget _qtyButton({required IconData icon, required VoidCallback? onPressed}) {
    return IconButton(
      onPressed: onPressed,
      icon: Icon(icon, size: 18, color: _ink),
      visualDensity: VisualDensity.compact,
      style: IconButton.styleFrom(
        foregroundColor: _ink,
        minimumSize: const Size(36, 36),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }

  Widget _line(int index, CartQuote? quote) {
    final line = controller.cart[index];
    final price = quote == null ? null : quote.lines[index];
    final amount = formatRs(price?.screenAmount ?? 0);
    if (line.soldBy == SoldBy.piece) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    '${formatCount(line.pieces)} X ${line.name}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700, fontSize: 14, color: _ink, height: 1.25),
                  ),
                ),
                const SizedBox(width: 8),
                Text(amount, style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w800, fontSize: 14, color: _ink)),
              ],
            ),
            Row(
              children: [
                _qtyButton(icon: Icons.remove, onPressed: controller.cartLocked ? null : () => controller.decrement(line.productId)),
                SizedBox(
                  width: 28,
                  child: Text(
                    formatCount(line.pieces),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 14, fontWeight: FontWeight.w800, color: _ink),
                  ),
                ),
                _qtyButton(icon: Icons.add, onPressed: controller.cartLocked ? null : () => controller.increment(line.productId)),
                const Spacer(),
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: _inkMuted,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: controller.cartLocked ? null : () => controller.removeLine(line.productId),
                  child: const Text('Remove'),
                ),
              ],
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(line.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700, color: _ink)),
              ),
              Text(amount, style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w800, color: _ink)),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              SizedBox(
                width: 96,
                child: TextField(
                  controller: _gramsText[line.productId],
                  focusNode: _gramsFocus[line.productId],
                  enabled: !controller.cartLocked,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: const TextStyle(fontFamily: 'monospace', color: _ink, fontSize: 14),
                  decoration: const InputDecoration(
                    labelText: 'Grams',
                    isDense: true,
                    filled: true,
                    fillColor: Color(0xffebe4d6),
                    labelStyle: TextStyle(color: _inkMuted, fontFamily: 'monospace'),
                    enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: _inkMuted)),
                    focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: _ink)),
                  ),
                  onChanged: (value) => controller.setGrams(line.productId, value),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${formatRs(line.sellingPrice)} / kg',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontFamily: 'monospace', color: _inkMuted, fontSize: 12),
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(foregroundColor: _inkMuted, visualDensity: VisualDensity.compact),
                onPressed: controller.cartLocked ? null : () => controller.removeLine(line.productId),
                child: const Text('Remove'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _totals(CartQuote? quote, CompletedSale? completed) {
    final shown = completed == null
        ? (quote?.lines.fold<double>(0, (sum, line) => sum + line.screenAmount) ?? 0)
        : completed.lines.fold<double>(0, (sum, line) => sum + line.amount);
    return Row(
      children: [
        const Text('TOTAL', style: TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w800, fontSize: 16, letterSpacing: 1.4, color: _ink)),
        const Spacer(),
        Text(formatRs(shown), style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w800, fontSize: 18, color: _ink)),
      ],
    );
  }

  Future<void> _askGuest() async {
    if (controller.cart.isEmpty ||
        controller.cart.any((line) => line.categoryId.isEmpty) ||
        controller.cart.any((line) => line.soldBy == SoldBy.weight && line.grams <= 0)) {
      await controller.placeOrder();
      return;
    }
    final table = controller.selectedTable;
    final needsGuest = table != null && !controller.openTableIds.contains(table.id);
    var error = '';
    var closedKeyboard = false;
    FocusManager.instance.primaryFocus?.unfocus();
    final yes = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return PopScope(
          canPop: false,
          child: StatefulBuilder(
            builder: (context, setDialog) {
              if (!closedKeyboard) {
                closedKeyboard = true;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  FocusManager.instance.primaryFocus?.unfocus();
                });
              }
              final colors = colorsOf(context);
              return Dialog(
                insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                constraints: const BoxConstraints(minWidth: 280, maxWidth: 480),
                clipBehavior: Clip.antiAlias,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final available = constraints.maxHeight.isFinite ? constraints.maxHeight : 360.0;
                    final height = available < 360 ? available : 360.0;
                    return SizedBox(
                      width: constraints.maxWidth.isFinite ? constraints.maxWidth : 460,
                      height: height,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text('Place order', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                            const SizedBox(height: 8),
                            Expanded(
                              child: SingleChildScrollView(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    Text('Name or mobile is enough.', style: TextStyle(color: colors.muted)),
                                    const SizedBox(height: 10),
                                    TextField(
                                      controller: _guestName,
                                      focusNode: _guestNameFocus,
                                      autofocus: false,
                                      textCapitalization: TextCapitalization.words,
                                      textInputAction: TextInputAction.next,
                                      scrollPadding: const EdgeInsets.only(bottom: 24),
                                      decoration: const InputDecoration(
                                        hintText: 'Customer name',
                                        prefixIcon: Icon(Icons.person_outline),
                                        isDense: true,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    TextField(
                                      controller: _guestPhone,
                                      focusNode: _guestPhoneFocus,
                                      keyboardType: TextInputType.phone,
                                      textInputAction: TextInputAction.next,
                                      scrollPadding: const EdgeInsets.only(bottom: 24),
                                      decoration: const InputDecoration(
                                        hintText: 'Mobile number',
                                        prefixIcon: Icon(Icons.phone_outlined),
                                        isDense: true,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    TextField(
                                      controller: _notes,
                                      focusNode: _notesFocus,
                                      minLines: 1,
                                      maxLines: 2,
                                      textInputAction: TextInputAction.done,
                                      scrollPadding: const EdgeInsets.only(bottom: 24),
                                      decoration: const InputDecoration(
                                        hintText: 'Order notes',
                                        prefixIcon: Icon(Icons.notes),
                                        isDense: true,
                                      ),
                                    ),
                                    if (error.isNotEmpty) ...[
                                      const SizedBox(height: 8),
                                      Text(error, style: const TextStyle(color: Color(0xffdc2626))),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton(
                                    style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                                    onPressed: () => Navigator.pop(context, false),
                                    child: const Text('Cancel'),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: FilledButton(
                                    style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                                    onPressed: () {
                                      final name = _guestName.text.trim();
                                      final phone = _guestPhone.text.trim();
                                      if (needsGuest && name.isEmpty && phone.isEmpty) {
                                        setDialog(() => error = 'Enter a customer name or mobile number.');
                                        return;
                                      }
                                      Navigator.pop(context, true);
                                    },
                                    child: const Text('Place order'),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              );
            },
          ),
        );
      },
    );
    if (yes != true) return;
    controller.setCustomer(_guestName.text);
    controller.setCustomerPhone(_guestPhone.text);
    controller.setOrderNotes(_notes.text);
    await controller.placeOrder();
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

String _gramsLabel(double grams) {
  if (grams == grams.roundToDouble()) return grams.toInt().toString();
  return grams.toString();
}
