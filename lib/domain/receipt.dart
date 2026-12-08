import 'pricing.dart';

class ReceiptLineView {
  const ReceiptLineView({
    required this.name,
    required this.soldBy,
    required this.quantity,
    required this.unitPrice,
    required this.amount,
  });

  final String name;
  final SoldBy soldBy;
  final double quantity;
  final double unitPrice;
  final double amount;
}

class BuiltReceipt {
  const BuiltReceipt({required this.lines, required this.bytes});

  final List<String> lines;
  final List<int> bytes;
}

List<int> drawerPulse(int pin) {
  final pinByte = pin == 5 ? 0x01 : 0x00;
  return [0x1B, 0x70, pinByte, 0x19, 0xFA];
}

List<int> saleJob({
  required List<int> receipt,
  required bool printReceipt,
  required bool openDrawer,
  required int drawerPin,
}) {
  final bytes = <int>[];
  if (printReceipt) bytes.addAll(receipt);
  if (openDrawer) bytes.addAll(drawerPulse(drawerPin));
  return bytes;
}

List<String> wrapText(String text, int width) {
  if (width < 1) return [text];
  final lines = <String>[];
  for (final raw in text.split('\n')) {
    var rest = raw.trim();
    if (rest.isEmpty) {
      lines.add('');
      continue;
    }
    while (rest.length > width) {
      var breakAt = rest.lastIndexOf(' ', width);
      if (breakAt <= 0) breakAt = width;
      lines.add(rest.substring(0, breakAt).trimRight());
      rest = rest.substring(breakAt).trimLeft();
    }
    if (rest.isNotEmpty) lines.add(rest);
  }
  return lines;
}

List<String> pairLine(String left, String right, int width) {
  if (right.length >= width) {
    return [...wrapText(left, width), right.substring(0, width)];
  }
  final room = width - right.length - 1;
  if (room <= 0) return [...wrapText(left, width), right.padLeft(width)];
  final leftLines = wrapText(left, room);
  final last = leftLines.removeLast();
  final gap = width - last.length - right.length;
  return [...leftLines, last + (' ' * gap) + right];
}

class _Encoder {
  _Encoder(this.columns);

  final int columns;
  final lines = <String>[];
  final bytes = <int>[];

  void start() {
    bytes.addAll(const [0x1B, 0x40, 0x1B, 0x4D, 0x00]);
  }

  void alignCenter() => bytes.addAll(const [0x1B, 0x61, 0x01]);

  void alignLeft() => bytes.addAll(const [0x1B, 0x61, 0x00]);

  void bold(bool on) => bytes.addAll([0x1B, 0x45, on ? 1 : 0]);

  void charSize(int value) => bytes.addAll([0x1D, 0x21, value]);

  void text(String value) {
    final wrapped = wrapText(value, columns);
    if (wrapped.isEmpty) {
      lines.add('');
      bytes.add(0x0A);
      return;
    }
    for (final line in wrapped) {
      lines.add(line);
      bytes.addAll(_encode(line));
    }
  }

  void rawLines(List<String> rows) {
    for (final line in rows) {
      lines.add(line);
      bytes.addAll(_encode(line));
    }
  }

  void rule() {
    final line = '-' * columns;
    lines.add(line);
    bytes.addAll(_encode(line));
  }

  void feed(int count) {
    for (var i = 0; i < count; i++) {
      bytes.add(0x0A);
    }
  }

  void cut() => bytes.addAll(const [0x1D, 0x56, 0x42, 0x00]);
}

List<int> _encode(String line) {
  final units = <int>[];
  for (final rune in line.runes) {
    if (rune >= 0x20 && rune <= 0x7E) {
      units.add(rune);
    } else if (rune >= 0xA0 && rune <= 0xFF) {
      units.add(rune);
    } else if (rune != 0x0A) {
      units.add(0x3F);
    }
  }
  units.add(0x0A);
  return units;
}

String _itemLabel(ReceiptLineView line) {
  final quantity = line.soldBy == SoldBy.weight ? formatGrams(line.quantity) : formatCount(line.quantity);
  return '$quantity X ${line.name}';
}

void _writeShop(_Encoder encoder, CompanyInfo company) {
  encoder.alignCenter();
  if (company.logoBytes.isNotEmpty) {
    encoder.bytes.addAll(company.logoBytes);
    encoder.bytes.add(0x0A);
  }
  encoder.bold(true);
  encoder.text(company.displayName);
  encoder.bold(false);
  final legal = company.legalName.trim();
  if (legal.isNotEmpty && legal.toLowerCase() != company.displayName.toLowerCase()) encoder.text(legal);
  if (company.addressLine.isNotEmpty) encoder.text(company.addressLine);
  if (company.phone.trim().isNotEmpty) encoder.text(company.phone.trim());
  if (company.email.trim().isNotEmpty) encoder.text(company.email.trim());
  if (company.website.trim().isNotEmpty) encoder.text(company.website.trim());
  final vatNumber = company.printedVatNumber;
  if (vatNumber != null) encoder.text('VAT $vatNumber');
  final tan = company.tan.trim();
  if (tan.isNotEmpty) encoder.text('TAN $tan');
}

void _writeBillShop(_Encoder encoder, CompanyInfo company) {
  encoder.alignCenter();
  if (company.logoBytes.isNotEmpty) {
    encoder.bytes.addAll(company.logoBytes);
    encoder.bytes.add(0x0A);
  }
  encoder.bold(true);
  final legal = company.legalName.trim();
  encoder.text(legal.isNotEmpty ? legal : company.displayName);
  encoder.bold(false);
  if (company.addressLine.isNotEmpty) encoder.text(company.addressLine);
  if (company.phone.trim().isNotEmpty) encoder.text(company.phone.trim());
  final vatNumber = company.printedVatNumber;
  if (vatNumber != null) encoder.text('VAT $vatNumber');
  final tan = company.tan.trim();
  if (tan.isNotEmpty) encoder.text('TAN $tan');
}

void _writeLines(_Encoder encoder, List<ReceiptLineView> lines) {
  for (final line in lines) {
    encoder.rawLines(pairLine(_itemLabel(line), formatRs(line.amount), encoder.columns));
  }
}

void _writeTotals(
  _Encoder encoder, {
  required VatPresentation presentation,
  required double net,
  required double vat,
  required double total,
}) {
  switch (presentation) {
    case VatPresentation.off:
      encoder.bold(true);
      encoder.rawLines(pairLine('Total', formatRs(total), encoder.columns));
      encoder.bold(false);
    case VatPresentation.exclusive:
      encoder.rawLines(pairLine('Net', formatRs(net), encoder.columns));
      encoder.rawLines(pairLine('VAT 15%', formatRs(vat), encoder.columns));
      encoder.bold(true);
      encoder.rawLines(pairLine('Total', formatRs(total), encoder.columns));
      encoder.bold(false);
    case VatPresentation.inclusive:
      encoder.bold(true);
      encoder.rawLines(pairLine('Total', formatRs(total), encoder.columns));
      encoder.bold(false);
      encoder.text('Includes VAT');
      encoder.rawLines(pairLine('VAT', formatRs(vat), encoder.columns));
  }
}

void _writePayment(
  _Encoder encoder, {
  required String paymentLabel,
  required double total,
  required double? tendered,
  required double? change,
  required String reference,
}) {
  if (paymentLabel == 'Cash' && tendered != null && change != null) {
    encoder.text('Cash');
    encoder.rawLines(pairLine('Tendered', formatRs(tendered), encoder.columns));
    encoder.rawLines(pairLine('Change', formatRs(change), encoder.columns));
    return;
  }
  encoder.rawLines(pairLine(paymentLabel, formatRs(total), encoder.columns));
  if (reference.trim().isNotEmpty) encoder.text(reference.trim());
}

void _writeFooter(_Encoder encoder, String footer) {
  final text = footer.trim();
  if (text.isEmpty) return;
  encoder.alignCenter();
  for (final line in text.split('\n')) {
    encoder.text(line);
  }
  encoder.alignLeft();
}

BuiltReceipt buildSaleReceipt({
  required CompanyInfo company,
  required String number,
  required DateTime when,
  required List<ReceiptLineView> lines,
  required VatPresentation presentation,
  required double net,
  required double vat,
  required double total,
  required String paymentLabel,
  required double? tendered,
  required double? change,
  required String reference,
  required String footer,
  required int columns,
  String notes = '',
}) {
  if (!number.startsWith('INV-')) {
    throw ArgumentError('A receipt needs an INV- number.');
  }
  final encoder = _Encoder(columns)..start();
  _writeShop(encoder, company);
  final brn = company.brn.trim();
  if (brn.isNotEmpty) encoder.text('BR $brn');
  encoder.text(number);
  encoder.text(formatWhen(when));
  encoder.alignLeft();
  encoder.rule();
  _writeLines(encoder, lines);
  encoder.rule();
  _writeTotals(encoder, presentation: presentation, net: net, vat: vat, total: total);
  _writePayment(encoder, paymentLabel: paymentLabel, total: total, tendered: tendered, change: change, reference: reference);
  final note = notes.trim();
  if (note.isNotEmpty) {
    encoder.text('Notes');
    encoder.text(note);
  }
  _writeFooter(encoder, footer);
  encoder.feed(3);
  encoder.cut();
  return BuiltReceipt(lines: encoder.lines, bytes: encoder.bytes);
}

BuiltReceipt buildTestReceipt({
  required CompanyInfo company,
  required String footer,
  required int columns,
  String heading = 'TEST PRINT',
}) {
  final sample = priceLine(soldBy: SoldBy.piece, typedQuantity: 1, sellingPrice: 10, company: company);
  final quote = CartQuote(
    lines: [sample],
    net: sample.net,
    vat: sample.vat,
    due: sample.gross,
    presentation: company.presentation,
  );
  final encoder = _Encoder(columns)..start();
  _writeShop(encoder, company);
  final brn = company.brn.trim();
  if (brn.isNotEmpty) encoder.text('BR $brn');
  encoder.text(heading);
  encoder.alignLeft();
  encoder.rule();
  _writeLines(encoder, [
    ReceiptLineView(
      name: 'Sample item',
      soldBy: SoldBy.piece,
      quantity: 1,
      unitPrice: 10,
      amount: sample.screenAmount,
    ),
  ]);
  encoder.rule();
  _writeTotals(encoder, presentation: quote.presentation, net: quote.net, vat: quote.vat, total: quote.due);
  _writeFooter(encoder, footer);
  encoder.feed(3);
  encoder.cut();
  return BuiltReceipt(lines: encoder.lines, bytes: encoder.bytes);
}

BuiltReceipt buildBillReceipt({
  required CompanyInfo company,
  required DateTime when,
  required List<ReceiptLineView> lines,
  required List<String> details,
  required VatPresentation presentation,
  required double net,
  required double vat,
  required double total,
  required String paymentLabel,
  required double? tendered,
  required double? change,
  required String reference,
  required String footer,
  required int columns,
  String heading = 'BILL',
}) {
  final encoder = _Encoder(columns)..start();
  _writeBillShop(encoder, company);
  final brn = company.brn.trim();
  if (brn.isNotEmpty) encoder.text('BR $brn');
  encoder.bold(true);
  encoder.text(heading);
  encoder.bold(false);
  encoder.text(formatWhen(when));
  encoder.alignLeft();
  for (final detail in details) {
    final text = detail.trim();
    if (text.isNotEmpty) encoder.text(text);
  }
  encoder.rule();
  _writeLines(encoder, lines);
  encoder.rule();
  _writeTotals(encoder, presentation: presentation, net: net, vat: vat, total: total);
  _writePayment(encoder, paymentLabel: paymentLabel, total: total, tendered: tendered, change: change, reference: reference);
  _writeFooter(encoder, footer);
  encoder.feed(3);
  encoder.cut();
  return BuiltReceipt(lines: encoder.lines, bytes: encoder.bytes);
}

BuiltReceipt buildKitchenTicket({
  required String number,
  required DateTime when,
  required String place,
  required String customer,
  required List<CartLine> items,
  required String notes,
  required bool added,
  required int columns,
  String title = '',
}) {
  final encoder = _Encoder(columns)..start();
  encoder.alignCenter();
  encoder.charSize(0x11);
  encoder.bold(true);
  final banner = title.trim().isNotEmpty ? title.trim() : (added ? 'ADDED' : 'KITCHEN');
  encoder.text(banner);
  encoder.charSize(0x01);
  encoder.text(number);
  if (place.trim().isNotEmpty) encoder.text(place.trim());
  encoder.charSize(0x00);
  encoder.bold(false);
  encoder.text(formatWhen(when));
  if (customer.trim().isNotEmpty) encoder.text(customer.trim());
  encoder.alignLeft();
  encoder.rule();
  encoder.charSize(0x01);
  encoder.bold(true);
  for (final line in items) {
    final quantity = line.soldBy == SoldBy.weight ? formatGrams(line.grams / 1000) : formatCount(line.pieces);
    encoder.text('$quantity X ${line.name}');
  }
  encoder.charSize(0x00);
  encoder.bold(false);
  final note = notes.trim();
  if (note.isNotEmpty) {
    encoder.rule();
    encoder.bold(true);
    encoder.text('NOTES');
    encoder.bold(false);
    encoder.text(note);
  }
  encoder.feed(3);
  encoder.cut();
  return BuiltReceipt(lines: encoder.lines, bytes: encoder.bytes);
}

List<ReceiptLineView> receiptLinesForSale({
  required List<CartLine> cart,
  required List<LinePrice> prices,
}) {
  return [
    for (var i = 0; i < cart.length; i++)
      ReceiptLineView(
        name: cart[i].name,
        soldBy: cart[i].soldBy,
        quantity: prices[i].quantity,
        unitPrice: cart[i].sellingPrice,
        amount: prices[i].screenAmount,
      ),
  ];
}

List<ReceiptLineView> receiptLinesForStored({
  required List<StoredLine> lines,
  required List<Product> products,
  required VatPresentation presentation,
}) {
  return [
    for (final line in lines)
      ReceiptLineView(
        name: line.description,
        soldBy: soldByFor(products: products, productId: line.productId, description: line.description),
        quantity: line.quantity,
        unitPrice: presentation == VatPresentation.inclusive && line.vatRate > 0
            ? roundMoney(line.unitPrice * (1 + line.vatRate / 100))
            : line.unitPrice,
        amount: presentation == VatPresentation.inclusive && line.vatRate > 0
            ? roundMoney(line.quantity * roundMoney(line.unitPrice * (1 + line.vatRate / 100)))
            : roundMoney(line.quantity * line.unitPrice),
      ),
  ];
}
