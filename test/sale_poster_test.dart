import 'package:flutter_test/flutter_test.dart';
import 'package:lokal360_pos/domain/sale_poster.dart';

void main() {
  test('one sale reserves one INV- number and reuses it after a failed save', () async {
    final gateway = _Gateway();
    final poster = SalePoster();
    final draft = _draft(method: 'bank', reference: 'AUTH1');

    gateway.failPayments = 1;
    await expectLater(poster.post(gateway: gateway, draft: draft, newId: gateway.ids.call), throwsA(isA<StateError>()));
    expect(gateway.nextCalls, 1);

    final posted = await poster.post(gateway: gateway, draft: draft, newId: gateway.ids.call);
    expect(gateway.nextCalls, 1);
    expect(posted.number, 'INV-12');
    expect(gateway.invoices.single['number'], 'INV-12');
    expect(gateway.invoices.single['source'], 'sale');
    expect(gateway.invoices.single['status'], 'paid');
    expect(gateway.invoices.single['customer_name'], 'Cash sale');
    expect(gateway.invoices.single['customer_phone'], '');
    expect(gateway.invoices.single['bill_to'], '');
    expect(gateway.invoices.single['notes'], 'No chilli');
    expect(gateway.invoices.single['journal_entry_id'], isNull);
    expect(gateway.lines.single['quantity'], 0.45);
    expect(gateway.lines.single['unit_price'], 280);
    expect(gateway.lines.single['vat_rate'], 0);
    expect(gateway.lines.single['menu_item_id'], 'lamb');
    expect(gateway.lines.single['product_id'], isNull);
    expect(gateway.payments.single['method'], 'bank');
    expect(gateway.payments.single['reference'], 'AUTH1');
    expect(gateway.payments.single['amount'], 126);
  });

  test('a missing product_id column is omitted on the retry', () async {
    final gateway = _Gateway()..rejectProductId = true;
    final posted = await SalePoster().post(gateway: gateway, draft: _draft(method: 'cash', reference: ''), newId: gateway.ids.call);
    expect(posted.number, 'INV-12');
    expect(gateway.lines.single.containsKey('product_id'), isFalse);
    expect(gateway.nextCalls, 1);
  });
}

SaleDraft _draft({required String method, required String reference}) {
  return SaleDraft(
    customerName: 'Cash sale',
    invoiceDate: '2026-11-26',
    createdAt: DateTime.utc(2026, 11, 26, 12),
    method: method,
    reference: reference,
    paidAmount: 126,
    notes: 'No chilli',
    lines: const [
      SaleLineDraft(productId: 'lamb', description: 'Lamb', quantity: 0.45, unitPrice: 280, vatRate: 0),
    ],
  );
}

class _Gateway implements SaleGateway {
  int nextCalls = 0;
  int failPayments = 0;
  bool rejectProductId = false;
  final invoices = <Map<String, dynamic>>[];
  final lines = <Map<String, dynamic>>[];
  final payments = <Map<String, dynamic>>[];
  var _n = 0;

  String ids() {
    _n += 1;
    return 'id-$_n';
  }

  @override
  Future<String> nextInvoiceNumber() async {
    nextCalls += 1;
    return 'INV-12';
  }

  @override
  Future<void> insertInvoice(Map<String, dynamic> row) async {
    invoices.add(row);
  }

  @override
  Future<void> insertLines(List<Map<String, dynamic>> rows) async {
    if (rejectProductId && rows.any((row) => row.containsKey('product_id'))) {
      rejectProductId = false;
      throw Exception("Could not find the 'product_id' column of invoice_lines in the schema cache PGRST204");
    }
    lines.addAll(rows);
  }

  @override
  Future<void> insertPayment(Map<String, dynamic> row) async {
    if (failPayments > 0) {
      failPayments -= 1;
      throw StateError('payment failed');
    }
    payments.add(row);
  }
}
