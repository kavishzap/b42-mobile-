import 'package:flutter/material.dart';

import '../data/pos_api.dart';
import '../domain/pricing.dart';
import '../state/pos_controller.dart';
import '../theme/pos_theme.dart';
import '../widgets/pos_card.dart';

class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key, required this.controller});

  final PosController controller;

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final colors = colorsOf(context);
    final query = _query.trim().toLowerCase();
    final products = widget.controller.products.where((product) {
      if (query.isEmpty) return true;
      return product.name.toLowerCase().contains(query) || product.barcode.toLowerCase().contains(query);
    }).toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  decoration: const InputDecoration(labelText: 'Search by name or barcode', prefixIcon: Icon(Icons.search)),
                  onChanged: (value) => setState(() => _query = value),
                ),
              ),
              const SizedBox(width: 12),
              FilledButton.icon(
                onPressed: () => _edit(null),
                icon: const Icon(Icons.add),
                label: const Text('Add product'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                return RefreshIndicator(
                  onRefresh: widget.controller.refreshCatalog,
                  child: widget.controller.catalogError != null
                      ? ListView(children: [Text(widget.controller.catalogError!, style: const TextStyle(color: Color(0xffdc2626)))])
                      : products.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: [
                            Text(
                              widget.controller.products.isEmpty ? 'No products yet.' : 'No products match.',
                              style: TextStyle(color: colors.muted),
                            ),
                          ],
                        )
                      : GridView.builder(
                          physics: const AlwaysScrollableScrollPhysics(),
                          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: constraints.maxWidth >= 900 ? 3 : 2,
                            mainAxisExtent: 160,
                            crossAxisSpacing: 12,
                            mainAxisSpacing: 12,
                          ),
                          itemCount: products.length,
                          itemBuilder: (context, index) => _card(products[index], colors),
                        ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _card(Product product, PosColors colors) {
    final soldBy = product.soldBy == SoldBy.weight ? 'kg' : 'pcs';
    final price = product.soldBy == SoldBy.weight ? '${formatRs(product.sellingPrice)} / kg' : formatRs(product.sellingPrice);
    return PosCard(
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  product.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, height: 1.2),
                ),
              ),
              IconButton(
                tooltip: 'Edit',
                onPressed: () => _edit(product),
                icon: const Icon(Icons.edit_outlined, size: 22),
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints.tightFor(width: 36, height: 36),
                padding: EdgeInsets.zero,
              ),
              IconButton(
                tooltip: 'Delete',
                onPressed: () => _confirmDelete(product),
                icon: const Icon(Icons.delete_outline, size: 22),
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints.tightFor(width: 36, height: 36),
                padding: EdgeInsets.zero,
              ),
            ],
          ),
          const Spacer(),
          Text(soldBy, style: TextStyle(color: colors.muted)),
          Text(
            product.barcode.trim().isEmpty ? 'Barcode —' : product.barcode,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: colors.muted),
          ),
          const SizedBox(height: 6),
          Text(price, style: TextStyle(fontWeight: FontWeight.w700, color: colors.primary)),
        ],
      ),
    );
  }

  Future<void> _edit(Product? product) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => _ProductDialog(controller: widget.controller, product: product),
    );
    if (saved == true && mounted) setState(() {});
  }

  Future<void> _confirmDelete(Product product) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this product?'),
        content: Text('${product.name} is removed from the till and the back office.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    final error = await widget.controller.deleteProduct(product.id);
    if (!mounted) return;
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
    }
  }
}

class _ProductDialog extends StatefulWidget {
  const _ProductDialog({required this.controller, required this.product});

  final PosController controller;
  final Product? product;

  @override
  State<_ProductDialog> createState() => _ProductDialogState();
}

class _ProductDialogState extends State<_ProductDialog> {
  late final TextEditingController _name;
  late final TextEditingController _selling;
  late final TextEditingController _buying;
  late final TextEditingController _barcode;
  late SoldBy _soldBy;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final product = widget.product;
    _name = TextEditingController(text: product?.name ?? '');
    _selling = TextEditingController(text: product == null ? '' : product.sellingPrice.toStringAsFixed(2));
    _buying = TextEditingController(text: product == null ? '' : product.buyingPrice.toStringAsFixed(2));
    _barcode = TextEditingController(text: product?.barcode ?? '');
    _soldBy = product?.soldBy ?? SoldBy.piece;
  }

  @override
  void dispose() {
    _name.dispose();
    _selling.dispose();
    _buying.dispose();
    _barcode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.product != null;
    final colors = colorsOf(context);
    return Dialog(
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
        children: [
          Text(editing ? 'Edit product' : 'Add product', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
          const SizedBox(height: 16),
          TextField(
            controller: _name,
            enabled: !_busy,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Name', isDense: true),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _selling,
            enabled: !_busy,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: _soldBy == SoldBy.weight ? 'Selling price per kg' : 'Selling price', isDense: true),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _buying,
            enabled: !_busy,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: _soldBy == SoldBy.weight ? 'Buying price per kg' : 'Buying price', isDense: true),
          ),
          const SizedBox(height: 10),
          Text('Sold by', style: TextStyle(color: colors.muted)),
          const SizedBox(height: 8),
          SegmentedButton<SoldBy>(
            segments: const [
              ButtonSegment(value: SoldBy.piece, label: Text('pcs')),
              ButtonSegment(value: SoldBy.weight, label: Text('kg')),
            ],
            selected: {_soldBy},
            onSelectionChanged: _busy ? null : (value) => setState(() => _soldBy = value.first),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _barcode,
            enabled: !_busy,
            decoration: const InputDecoration(labelText: 'Barcode', isDense: true),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: const TextStyle(color: Color(0xffdc2626))),
          ],
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(onPressed: _busy ? null : () => Navigator.pop(context, false), child: const Text('Cancel')),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _busy ? null : _save,
                child: _busy
                    ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Text('Save'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final selling = parseMoney(_selling.text);
    final buying = _buying.text.trim().isEmpty ? 0.0 : parseMoney(_buying.text);
    if (name.isEmpty) {
      setState(() => _error = 'Enter a product name.');
      return;
    }
    if (selling == null) {
      setState(() => _error = 'Enter a selling price.');
      return;
    }
    if (buying == null) {
      setState(() => _error = 'Enter a buying price.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await widget.controller.saveProduct(
      ProductDraft(
        id: widget.product?.id,
        name: name,
        sellingPrice: selling,
        buyingPrice: buying,
        soldBy: _soldBy,
        barcode: _barcode.text,
      ),
    );
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _busy = false;
        _error = error;
      });
      return;
    }
    Navigator.pop(context, true);
  }
}
