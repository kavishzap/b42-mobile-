enum SoldBy { piece, weight }

enum VatPricing { inclusive, exclusive }

enum VatPresentation { off, exclusive, inclusive }

enum PayMethod { cash, card }

class CompanyInfo {
  const CompanyInfo({
    required this.name,
    required this.address,
    required this.city,
    required this.phone,
    required this.vatRegistered,
    required this.vatPricing,
    required this.vatNumber,
    this.legalName = '',
    this.email = '',
    this.website = '',
    this.tan = '',
    this.brn = '',
    this.logoSource = '',
    this.logoBytes = const [],
  });

  final String name;
  final String legalName;
  final String address;
  final String city;
  final String phone;
  final String email;
  final String website;
  final bool vatRegistered;
  final VatPricing vatPricing;
  final String vatNumber;
  final String brn;
  final String tan;
  final String logoSource;
  final List<int> logoBytes;

  String get displayName {
    final trading = name.trim();
    if (trading.isNotEmpty) return trading;
    final legal = legalName.trim();
    if (legal.isNotEmpty) return legal;
    return 'Lokal360 POS';
  }

  String get addressLine {
    return [address, city].map((part) => part.trim()).where((part) => part.isNotEmpty).join(', ');
  }

  /// Printed only while the back office says the shop is VAT registered.
  String? get printedVatNumber {
    if (!vatRegistered) return null;
    final number = vatNumber.trim();
    if (number.isEmpty) return null;
    return number;
  }

  VatPresentation get presentation {
    if (!vatRegistered) return VatPresentation.off;
    return vatPricing == VatPricing.inclusive ? VatPresentation.inclusive : VatPresentation.exclusive;
  }

  CompanyInfo withLogo(List<int> bytes) {
    return CompanyInfo(
      name: name,
      legalName: legalName,
      address: address,
      city: city,
      phone: phone,
      email: email,
      website: website,
      vatRegistered: vatRegistered,
      vatPricing: vatPricing,
      vatNumber: vatNumber,
      brn: brn,
      tan: tan,
      logoSource: logoSource,
      logoBytes: bytes,
    );
  }

  static const empty = CompanyInfo(
    name: '',
    address: '',
    city: '',
    phone: '',
    vatRegistered: false,
    vatPricing: VatPricing.exclusive,
    vatNumber: '',
  );
}

class Product {
  const Product({
    required this.id,
    required this.name,
    required this.sellingPrice,
    required this.soldBy,
    required this.barcode,
    this.buyingPrice = 0,
    this.description = '',
    this.alternateName = '',
    this.categoryId = '',
    this.categoryName = '',
    this.categoryOrder = 0,
  });

  final String id;
  final String name;
  final double sellingPrice;
  final double buyingPrice;
  final SoldBy soldBy;
  final String barcode;
  final String description;
  final String alternateName;
  final String categoryId;
  final String categoryName;
  final int categoryOrder;

  bool matchesQuery(String query) {
    final needle = query.trim().toLowerCase();
    if (needle.isEmpty) return true;
    return name.toLowerCase().contains(needle) ||
        alternateName.toLowerCase().contains(needle) ||
        description.toLowerCase().contains(needle);
  }
}

class CartLine {
  const CartLine({
    required this.productId,
    required this.name,
    required this.sellingPrice,
    required this.soldBy,
    this.pieces = 1,
    this.grams = 0,
    this.categoryId = '',
  });

  final String productId;
  final String name;
  final double sellingPrice;
  final SoldBy soldBy;
  final double pieces;
  final double grams;
  final String categoryId;

  factory CartLine.fromProduct(Product product, {double pieces = 1, double grams = 0}) {
    return CartLine(
      productId: product.id,
      name: product.name,
      sellingPrice: product.sellingPrice,
      soldBy: product.soldBy,
      pieces: pieces,
      grams: grams,
      categoryId: product.categoryId,
    );
  }

  CartLine copyWith({double? pieces, double? grams}) {
    return CartLine(
      productId: productId,
      name: name,
      sellingPrice: sellingPrice,
      soldBy: soldBy,
      pieces: pieces ?? this.pieces,
      grams: grams ?? this.grams,
      categoryId: categoryId,
    );
  }
}

class StoredLine {
  const StoredLine({
    required this.productId,
    required this.description,
    required this.quantity,
    required this.unitPrice,
    required this.vatRate,
  });

  final String? productId;
  final String description;
  final double quantity;
  final double unitPrice;
  final double vatRate;
}

class LinePrice {
  const LinePrice({
    required this.quantity,
    required this.unitPrice,
    required this.vatRate,
    required this.screenAmount,
    required this.net,
    required this.vat,
    required this.gross,
  });

  /// Kilograms for a weight line, pieces otherwise. This is what is stored.
  final double quantity;
  final double unitPrice;
  final double vatRate;
  final double screenAmount;
  final double net;
  final double vat;
  final double gross;
}

class CartQuote {
  const CartQuote({
    required this.lines,
    required this.net,
    required this.vat,
    required this.due,
    required this.presentation,
  });

  final List<LinePrice> lines;
  final double net;
  final double vat;
  final double due;
  final VatPresentation presentation;
}

double roundMoney(num value) {
  final negative = value < 0;
  final abs = negative ? -value.toDouble() : value.toDouble();
  final cents = (abs * 100 + 1e-8).round();
  final result = cents / 100.0;
  return negative ? -result : result;
}

double round3(num value) {
  final negative = value < 0;
  final abs = negative ? -value.toDouble() : value.toDouble();
  final mills = (abs * 1000 + 1e-8).round();
  final result = mills / 1000.0;
  return negative ? -result : result;
}

int centsOf(double value) => (roundMoney(value) * 100).round();

int gramsFromKg(double kilograms) => (kilograms * 1000).round();

String cashSaleName(String typed) {
  final name = typed.trim();
  return name.isEmpty ? 'Cash sale' : name;
}

String paymentMethodValue(PayMethod method) => method == PayMethod.card ? 'bank' : 'cash';

double? parseMoney(String raw) {
  final text = raw.trim().replaceAll(' ', '').replaceAll(',', '.');
  if (text.isEmpty) return null;
  final value = double.tryParse(text);
  if (value == null || value < 0) return null;
  return roundMoney(value);
}

double parseGrams(String raw) {
  final text = raw.trim().replaceAll(' ', '').replaceAll(',', '.');
  if (text.isEmpty) return 0;
  final value = double.tryParse(text);
  if (value == null || value <= 0) return 0;
  return value;
}

String formatRs(double value) {
  final negative = value < 0;
  final fixed = roundMoney(value.abs()).toStringAsFixed(2);
  final parts = fixed.split('.');
  final whole = parts[0];
  final buffer = StringBuffer();
  for (var i = 0; i < whole.length; i++) {
    if (i > 0 && (whole.length - i) % 3 == 0) buffer.write(',');
    buffer.write(whole[i]);
  }
  return '${negative ? '-' : ''}Rs $buffer.${parts[1]}';
}

String formatCount(double pieces) {
  if (pieces == pieces.roundToDouble()) return pieces.toInt().toString();
  return pieces.toString();
}

String formatGrams(double kilograms) {
  final grams = gramsFromKg(kilograms);
  return '$grams g';
}

String localDate(DateTime value) {
  final date = value.toLocal();
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '${date.year}-$month-$day';
}

String formatWhen(DateTime value) {
  final date = value.toLocal();
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final hour = date.hour.toString().padLeft(2, '0');
  final minute = date.minute.toString().padLeft(2, '0');
  return '${date.day} ${months[date.month - 1]} ${date.year}  $hour:$minute';
}

String formatClock(DateTime value) {
  final date = value.toLocal();
  final hour = date.hour.toString().padLeft(2, '0');
  final minute = date.minute.toString().padLeft(2, '0');
  return '$hour:$minute';
}

LinePrice priceLine({
  required SoldBy soldBy,
  required double typedQuantity,
  required double sellingPrice,
  required CompanyInfo company,
}) {
  final quantity = soldBy == SoldBy.weight ? round3(typedQuantity / 1000) : round3(typedQuantity);
  final rate = company.vatRegistered ? 15.0 : 0.0;
  final unitPrice = company.vatRegistered && company.vatPricing == VatPricing.inclusive && rate > 0
      ? roundMoney(sellingPrice / 1.15)
      : roundMoney(sellingPrice);
  final screen = roundMoney(quantity * sellingPrice);
  if (!company.vatRegistered) {
    return LinePrice(
      quantity: quantity,
      unitPrice: unitPrice,
      vatRate: 0,
      screenAmount: screen,
      net: screen,
      vat: 0,
      gross: screen,
    );
  }
  if (company.vatPricing == VatPricing.exclusive) {
    final vat = roundMoney(screen * 0.15);
    return LinePrice(
      quantity: quantity,
      unitPrice: unitPrice,
      vatRate: rate,
      screenAmount: screen,
      net: screen,
      vat: vat,
      gross: roundMoney(screen + vat),
    );
  }
  final net = rate > 0 ? roundMoney(screen / 1.15) : screen;
  return LinePrice(
    quantity: quantity,
    unitPrice: unitPrice,
    vatRate: rate,
    screenAmount: screen,
    net: net,
    vat: roundMoney(screen - net),
    gross: screen,
  );
}

CartQuote quoteCart(List<CartLine> cart, CompanyInfo company) {
  final lines = [
    for (final line in cart)
      priceLine(
        soldBy: line.soldBy,
        typedQuantity: line.soldBy == SoldBy.weight ? line.grams : line.pieces,
        sellingPrice: line.sellingPrice,
        company: company,
      ),
  ];
  final net = roundMoney(lines.fold<double>(0, (sum, line) => sum + line.net));
  final vat = roundMoney(lines.fold<double>(0, (sum, line) => sum + line.vat));
  final due = company.presentation == VatPresentation.inclusive
      ? roundMoney(lines.fold<double>(0, (sum, line) => sum + line.gross))
      : roundMoney(net + vat);
  return CartQuote(lines: lines, net: net, vat: vat, due: due, presentation: company.presentation);
}

/// Gross from the stored exclusive unit price, matching the back office.
double storedGross(List<StoredLine> lines) {
  var net = 0.0;
  var vat = 0.0;
  for (final line in lines) {
    final lineNet = roundMoney(line.quantity * line.unitPrice);
    net += lineNet;
    vat += roundMoney(lineNet * (line.vatRate / 100));
  }
  return roundMoney(roundMoney(net) + roundMoney(vat));
}

double storedNet(List<StoredLine> lines) {
  var net = 0.0;
  for (final line in lines) {
    net += roundMoney(line.quantity * line.unitPrice);
  }
  return roundMoney(net);
}

double storedVat(List<StoredLine> lines) {
  var vat = 0.0;
  for (final line in lines) {
    final lineNet = roundMoney(line.quantity * line.unitPrice);
    vat += roundMoney(lineNet * (line.vatRate / 100));
  }
  return roundMoney(vat);
}

SoldBy soldByFor({
  required List<Product> products,
  required String? productId,
  required String description,
}) {
  if (productId != null) {
    for (final product in products) {
      if (product.id == productId) return product.soldBy;
    }
  }
  for (final product in products) {
    if (product.name == description) return product.soldBy;
  }
  return SoldBy.piece;
}
