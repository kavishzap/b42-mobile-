import 'package:flutter_test/flutter_test.dart';
import 'package:lokal360_pos/domain/pricing.dart';
import 'package:lokal360_pos/domain/receipt.dart';

const shop = CompanyInfo(
  name: 'Cold Store',
  address: 'Royal Road',
  city: 'Port Louis',
  phone: '212 0000',
  vatRegistered: true,
  vatPricing: VatPricing.exclusive,
  vatNumber: 'VAT20345678',
  brn: 'C07012345',
);

void main() {
  test('drawer pulse uses pin 2 or pin 5 and nothing else', () {
    expect(drawerPulse(2), [0x1B, 0x70, 0x00, 0x19, 0xFA]);
    expect(drawerPulse(5), [0x1B, 0x70, 0x01, 0x19, 0xFA]);
  });

  test('a card sale prints and does not open the drawer', () {
    final bytes = saleJob(receipt: [1, 2, 3], printReceipt: true, openDrawer: false, drawerPin: 2);
    expect(bytes, [1, 2, 3]);
    expect(bytes.contains(0x70), isFalse);
  });

  test('a cash sale with printing off sends only the drawer pulse', () {
    final bytes = saleJob(receipt: [9, 9], printReceipt: false, openDrawer: true, drawerPin: 2);
    expect(bytes, drawerPulse(2));
  });

  test('44 mm lines stay within 24 characters and 80 mm within 48', () {
    final narrow = buildSaleReceipt(
      company: shop,
      number: 'INV-12',
      when: DateTime.utc(2026, 11, 26, 17, 40),
      lines: const [
        ReceiptLineView(name: 'Very long frozen lamb shoulder steaks', soldBy: SoldBy.weight, quantity: 0.45, unitPrice: 280, amount: 126),
      ],
      presentation: VatPresentation.exclusive,
      net: 126,
      vat: 18.9,
      total: 144.9,
      paymentLabel: 'Cash',
      tendered: 200,
      change: 55.1,
      reference: '',
      footer: 'Thank you',
      columns: 24,
    );
    expect(narrow.lines.every((line) => line.length <= 24), isTrue);
    expect(narrow.lines.any((line) => line.contains('x 450 g') && line.contains('Rs 126.00')), isTrue);
    final slip = narrow.lines.join('\n');
    expect(slip.indexOf('BR C07012345'), greaterThanOrEqualTo(0));
    expect(slip.indexOf('BR C07012345'), lessThan(slip.indexOf('INV-12')));
    expect(slip, contains('INV-12'));
    expect(narrow.lines.join('\n'), contains('VAT 15%'));
    expect(narrow.lines.join('\n'), contains('VAT VAT20345678'));
    expect(narrow.bytes.sublist(narrow.bytes.length - 4), [0x1D, 0x56, 0x42, 0x00]);

    final wide = buildTestReceipt(company: shop, footer: '', columns: 48);
    expect(wide.lines.every((line) => line.length <= 48), isTrue);
  });

  test('a test print does not invent an invoice number or open the drawer', () {
    final printed = buildTestReceipt(
      company: shop.copyWithRegistered(false),
      footer: 'See you',
      columns: 48,
    );
    final text = printed.lines.join('\n');
    expect(text, contains('TEST PRINT'));
    expect(text, contains('Cold Store'));
    expect(text, contains('Sample item'));
    expect(text, contains('See you'));
    expect(text, isNot(contains('INV-')));
    expect(text, isNot(contains('VAT20345678')));
    expect(text, isNot(contains('VAT 15%')));
    expect(_hasPulse(printed.bytes), isFalse);
  });

  test('a receipt without an INV- number is refused', () {
    expect(
      () => buildSaleReceipt(
        company: shop,
        number: '',
        when: DateTime.utc(2026, 11, 26),
        lines: const [],
        presentation: VatPresentation.off,
        net: 0,
        vat: 0,
        total: 0,
        paymentLabel: 'Cash',
        tendered: null,
        change: null,
        reference: '',
        footer: '',
        columns: 48,
      ),
      throwsArgumentError,
    );
  });
}

bool _hasPulse(List<int> bytes) {
  for (var i = 0; i <= bytes.length - 5; i++) {
    if (bytes[i] == 0x1B && bytes[i + 1] == 0x70) return true;
  }
  return false;
}

extension on CompanyInfo {
  CompanyInfo copyWithRegistered(bool registered) {
    return CompanyInfo(
      name: name,
      address: address,
      city: city,
      phone: phone,
      vatRegistered: registered,
      vatPricing: vatPricing,
      vatNumber: vatNumber,
      brn: brn,
      logoBytes: logoBytes,
    );
  }
}
