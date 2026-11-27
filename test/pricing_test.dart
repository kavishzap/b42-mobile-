import 'package:flutter_test/flutter_test.dart';
import 'package:lokal360_pos/domain/pricing.dart';

void main() {
  const shopOff = CompanyInfo(
    name: 'Cold Store',
    address: 'Royal Road',
    city: 'Port Louis',
    phone: '212 0000',
    vatRegistered: false,
    vatPricing: VatPricing.exclusive,
    vatNumber: 'VAT20345678',
  );
  const shopExclusive = CompanyInfo(
    name: 'Cold Store',
    address: 'Royal Road',
    city: '',
    phone: '212 0000',
    vatRegistered: true,
    vatPricing: VatPricing.exclusive,
    vatNumber: 'VAT20345678',
  );
  const shopInclusive = CompanyInfo(
    name: 'Cold Store',
    address: '',
    city: '',
    phone: '',
    vatRegistered: true,
    vatPricing: VatPricing.inclusive,
    vatNumber: 'VAT20345678',
  );

  test('weight is stored as kilograms, not grams', () {
    final line = priceLine(soldBy: SoldBy.weight, typedQuantity: 450, sellingPrice: 280, company: shopOff);
    expect(line.quantity, 0.45);
    expect(line.unitPrice, 280);
    expect(line.vatRate, 0);
    expect(line.screenAmount, 126);
    expect(gramsFromKg(line.quantity), 450);
    expect(shopOff.printedVatNumber, isNull);
  });

  test('exclusive VAT is added on top of the selling price', () {
    final line = priceLine(soldBy: SoldBy.piece, typedQuantity: 1, sellingPrice: 100, company: shopExclusive);
    expect(line.unitPrice, 100);
    expect(line.vatRate, 15);
    expect(line.net, 100);
    expect(line.vat, 15);
    expect(line.gross, 115);
  });

  test('inclusive VAT is converted to an exclusive unit price', () {
    final line = priceLine(soldBy: SoldBy.piece, typedQuantity: 1, sellingPrice: 115, company: shopInclusive);
    expect(line.unitPrice, 100);
    expect(line.vatRate, 15);
    expect(line.screenAmount, 115);
    expect(line.vat, 15);
    expect(line.gross, 115);
  });

  test('a blank customer is a cash sale and card is stored as bank', () {
    expect(cashSaleName('  '), 'Cash sale');
    expect(cashSaleName('Ada'), 'Ada');
    expect(paymentMethodValue(PayMethod.card), 'bank');
    expect(paymentMethodValue(PayMethod.cash), 'cash');
  });

  test('stored gross matches net plus VAT', () {
    final total = storedGross(const [
      StoredLine(productId: 'p', description: 'Lamb', quantity: 0.45, unitPrice: 280, vatRate: 15),
    ]);
    expect(total, 144.9);
  });
}
