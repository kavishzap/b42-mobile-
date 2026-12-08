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
    final slip = narrow.lines.join('\n');
    expect(slip, contains('450 g X'));
    expect(slip, contains('Rs 126.00'));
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

  test('a bill prints the legal name and quantity first, without the trading name or email', () {
    const company = CompanyInfo(
      name: 'Cold Store',
      legalName: 'Cold Store Ltd',
      address: 'Royal Road',
      city: 'Port Louis',
      phone: '212 0000',
      email: 'shop@cold.test',
      website: 'cold.test',
      vatRegistered: true,
      vatPricing: VatPricing.inclusive,
      vatNumber: 'VAT20345678',
    );
    final bill = buildBillReceipt(
      company: company,
      when: DateTime(2026, 12, 8, 20, 0),
      lines: const [
        ReceiptLineView(name: 'Dholl puri', soldBy: SoldBy.piece, quantity: 2, unitPrice: 80, amount: 160),
      ],
      details: const ['Terrace · 4'],
      presentation: VatPresentation.inclusive,
      net: 139.13,
      vat: 20.87,
      total: 160,
      paymentLabel: 'Cash',
      tendered: 200,
      change: 40,
      reference: '',
      footer: '',
      columns: 32,
    );
    final text = bill.lines.join('\n');
    expect(text, contains('BILL'));
    expect(text, contains('Cold Store Ltd'));
    expect(text, contains('2 X Dholl puri'));
    expect(text, isNot(contains('cold.test')));
    expect(text, isNot(contains('shop@cold.test')));
    expect(text, isNot(contains('\nCold Store\n')));

    final billTest = buildBillReceipt(
      company: company,
      when: DateTime(2026, 12, 8, 20, 0),
      lines: const [
        ReceiptLineView(name: 'Sample dish', soldBy: SoldBy.piece, quantity: 1, unitPrice: 80, amount: 80),
        ReceiptLineView(name: 'Second dish', soldBy: SoldBy.piece, quantity: 2, unitPrice: 120, amount: 240),
      ],
      details: const ['Terrace · 4'],
      presentation: VatPresentation.inclusive,
      net: 278.26,
      vat: 41.74,
      total: 320,
      paymentLabel: 'Cash',
      tendered: 500,
      change: 180,
      reference: '',
      footer: '',
      columns: 32,
      heading: 'BILL TEST',
    );
    final billText = billTest.lines.join('\n');
    expect(billText, contains('BILL TEST'));
    expect(billText, contains('1 X Sample dish'));
    expect(billText, contains('2 X Second dish'));
    expect(billText, contains('Rs'));
    expect(billText, isNot(contains('KITCHEN')));
  });

  test('a kitchen ticket lists the dishes and notes without prices', () {
    final ticket = buildKitchenTicket(
      number: 'ORD-20261208-3',
      when: DateTime(2026, 12, 8, 19, 5),
      place: 'Terrace · 4',
      customer: 'Asha',
      items: const [
        CartLine(productId: 'dish', name: 'Dholl puri', sellingPrice: 80, soldBy: SoldBy.piece, pieces: 2),
      ],
      notes: 'No chilli',
      added: false,
      columns: 32,
    );
    final text = ticket.lines.join('\n');
    expect(text, contains('KITCHEN'));
    expect(text, isNot(contains('KITCHEN TEST')));
    expect(text, contains('ORD-20261208-3'));
    expect(text, contains('Terrace · 4'));
    expect(text, contains('2 X Dholl puri'));
    expect(text, contains('NOTES'));
    expect(text, contains('No chilli'));
    expect(text, isNot(contains('Rs')));
    expect(ticket.bytes.sublist(ticket.bytes.length - 4), [0x1D, 0x56, 0x42, 0x00]);

    final kitchenTest = buildKitchenTicket(
      number: 'ORD-TEST',
      when: DateTime(2026, 12, 8, 19, 5),
      place: 'Terrace · 4',
      customer: '',
      items: const [
        CartLine(productId: 'sample-1', name: 'Sample dish', sellingPrice: 80, soldBy: SoldBy.piece),
        CartLine(productId: 'sample-2', name: 'Second dish', sellingPrice: 120, soldBy: SoldBy.piece, pieces: 2),
      ],
      notes: 'No chilli',
      added: false,
      columns: 32,
      title: 'KITCHEN TEST',
    );
    final kitchenText = kitchenTest.lines.join('\n');
    expect(kitchenText, contains('KITCHEN TEST'));
    expect(kitchenText, contains('1 X Sample dish'));
    expect(kitchenText, contains('2 X Second dish'));
    expect(kitchenText, isNot(contains('Rs')));
    expect(kitchenText, isNot(contains('BILL')));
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
