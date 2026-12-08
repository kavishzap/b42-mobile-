import 'package:flutter_test/flutter_test.dart';
import 'package:lokal360_pos/data/company_store.dart';
import 'package:lokal360_pos/data/pos_api.dart';
import 'package:lokal360_pos/data/settings_store.dart';
import 'package:lokal360_pos/domain/pricing.dart';
import 'package:lokal360_pos/domain/receipt.dart';
import 'package:lokal360_pos/domain/settings.dart';
import 'package:lokal360_pos/printing/receipt_printer.dart';
import 'package:lokal360_pos/screens/login_screen.dart';
import 'package:lokal360_pos/state/pos_controller.dart';
import 'package:lokal360_pos/theme/pos_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('settings default to stay signed in, light, 80 mm, pin 2, and no password', () async {
    SharedPreferences.setMockInitialValues({});
    final loaded = await SettingsStore().load();
    expect(loaded.staySignedIn, isTrue);
    expect(loaded.theme, PosThemeChoice.light);
    expect(loaded.paper, PaperWidth.mm80);
    expect(loaded.paper.columns, 48);
    expect(PaperWidth.mm44.columns, 24);
    expect(loaded.autoPrint, isTrue);
    expect(loaded.openDrawerOnCash, isTrue);
    expect(loaded.drawerPin, 2);
    expect(loaded.scannerEnabled, isTrue);
    expect(loaded.lateBeep, isTrue);
    expect(loaded.printerPort, 9100);
    await SettingsStore().save(loaded.copyWith(savedEmail: 'cashier@shop.test', staySignedIn: false, lateBeep: false));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys().any((key) => key.toLowerCase().contains('password')), isFalse);
    expect(prefs.getString(SettingsStore.emailKey), 'cashier@shop.test');
    expect(prefs.getBool(SettingsStore.lateBeepKey), isFalse);
    const kitchen = TillPrinter(
      role: PrinterRole.kitchen,
      kind: PrinterKind.network,
      name: 'Kitchen',
      address: '192.168.1.40',
      port: 9100,
      usbVendorId: '',
      usbProductId: '',
    );
    const counter = TillPrinter(
      role: PrinterRole.counter,
      kind: PrinterKind.network,
      name: 'Counter',
      address: '192.168.1.41',
      port: 9100,
      usbVendorId: '',
      usbProductId: '',
    );
    await SettingsStore().save(loaded.withPrinter(kitchen).withPrinter(kitchen).withPrinter(counter));
    final saved = await SettingsStore().load();
    expect(saved.printers.length, 2);
    expect(saved.printerFor(PrinterRole.kitchen)?.address, '192.168.1.40');
    expect(saved.printerFor(PrinterRole.counter)?.address, '192.168.1.41');
  });

  test('company details from the shop table are kept for printing', () async {
    final shop = companyFromRow({
      'name': 'Lokal360',
      'legal_name': 'Lokal360 Ltd',
      'brn': 'C123',
      'vat_number': 'VAT200',
      'tan': 'TAN9',
      'address': 'Royal Road',
      'city': 'Port Louis',
      'phone': '2120000',
      'email': 'hi@lokal360.mu',
      'website': 'lokal360.mu',
    });
    expect(shop.displayName, 'Lokal360');
    expect(shop.legalName, 'Lokal360 Ltd');
    expect(shop.vatRegistered, isTrue);
    expect(shop.vatPricing, VatPricing.inclusive);
    expect(shop.printedVatNumber, 'VAT200');
    expect(shop.tan, 'TAN9');
    expect(shop.email, 'hi@lokal360.mu');
    SharedPreferences.setMockInitialValues({});
    await CompanyStore().save(shop);
    final loaded = await CompanyStore().load();
    expect(loaded?.legalName, 'Lokal360 Ltd');
    expect(loaded?.phone, '2120000');
    expect(loaded?.brn, 'C123');
    expect(loaded?.website, 'lokal360.mu');
  });

  test('theme colours are the specified values', () {
    expect(PosColors.light.background, const Color(0xfff8fafc));
    expect(PosColors.light.card, const Color(0xffffffff));
    expect(PosColors.light.text, const Color(0xff0f172a));
    expect(PosColors.light.primary, const Color(0xff2563eb));
    expect(PosColors.light.border, const Color(0xffe2e8f0));
    expect(PosColors.light.muted, const Color(0xff64748b));
    expect(PosColors.dark.background, const Color(0xff0b1220));
    expect(PosColors.dark.card, const Color(0xff111827));
    expect(PosColors.black.background, const Color(0xff000000));
    expect(PosColors.black.card, const Color(0xff0a0a0a));
    expect(buildPosTheme(PosThemeChoice.light).cardTheme.shape, isA<RoundedRectangleBorder>());
    final shape = buildPosTheme(PosThemeChoice.light).cardTheme.shape! as RoundedRectangleBorder;
    expect(shape.borderRadius, BorderRadius.circular(12));
  });

  testWidgets('login offers email, password, and stay signed in', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildPosTheme(PosThemeChoice.light),
        home: LoginScreen(
          initialEmail: 'cashier@shop.test',
          initialStay: true,
          busy: false,
          error: null,
          onSubmit: (email, password, stay) async {},
        ),
      ),
    );
    expect(find.text('Lokal360 POS'), findsOneWidget);
    expect(find.text('Stay signed in'), findsOneWidget);
    expect(find.text('Sign up'), findsNothing);
    expect(find.text('Forgot password'), findsNothing);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
  });

  test('a missing employee is refused and a bad password uses the till message', () async {
    SharedPreferences.setMockInitialValues({});
    final api = _Api();
    final controller = PosController(settingsStore: SettingsStore(), api: api, printer: _Printer(), settings: PosSettings.defaults);
    api.signInError = const AuthFailure(invalidCredentials: true, message: 'Invalid login credentials');
    await controller.signIn('cashier@shop.test', 'wrong', true);
    expect(controller.loginError, 'Invalid email or password.');
    expect(controller.signedIn, isFalse);

    api.signInError = null;
    api.employee = false;
    await controller.signIn('cashier@shop.test', 'secret', true);
    expect(controller.loginError, 'This employee cannot use the till');
    expect(api.signedOut, isTrue);
    expect(controller.signedIn, isFalse);
  });

  test('available menu rows become order items and unavailable rows are skipped', () {
    final item = productFromMenuRow({
      'id': 'dish-1',
      'name': 'Dholl puri',
      'name_en': 'Split pea wrap',
      'description': 'With rougaille',
      'price': 80,
      'manufactured_price': 25,
      'is_available': true,
      'category_id': 'street',
      'menu_categories': {'name': 'Street food', 'display_order': 2, 'is_active': true},
    });
    expect(item?.name, 'Dholl puri');
    expect(item?.alternateName, 'Split pea wrap');
    expect(item?.sellingPrice, 80);
    expect(item?.buyingPrice, 25);
    expect(item?.soldBy, SoldBy.piece);
    expect(item?.categoryId, 'street');
    expect(item?.categoryName, 'Street food');
    expect(item?.categoryOrder, 2);
    expect(orderNumberFor(DateTime(2026, 12, 8, 22, 15, 4), 1), 'ORD-20261208-1');
    expect(orderNumberFor(DateTime(2026, 12, 8, 22, 15, 4), 100), 'ORD-20261208-100');
    expect(nextDailyOrderNumber('ORD-20261208-100'), 'ORD-20261208-101');
    final order = serviceOrderFromRow({
      'id': 'ord-1',
      'order_number': 'ORD-1',
      'status': 'open',
      'notes': 'No chilli',
      'created_at': '2026-12-08T18:00:00Z',
      'customer_name': '',
      'zones': {'name': 'Terrace'},
      'restaurant_tables': {'name': '4'},
      'order_items': [
        {'name': 'Dholl puri', 'quantity': 2, 'unit_price': 80},
      ],
    });
    expect(order.zoneName, 'Terrace');
    expect(order.tableName, '4');
    expect(order.notes, 'No chilli');
    expect(order.items.single.quantity, 2);
    expect(orderStatusLabel('preparing'), 'Preparing');
    expect(orderStatuses.contains('served'), isFalse);
    expect(orderStatusLabel('served'), 'Completed');
    expect(kitchenStatus('served'), 'completed');
    final timed = serviceOrderFromRow({
      'id': 'ord-2',
      'order_number': 'ORD-2',
      'status': 'preparing',
      'created_at': '2026-12-08T18:00:00Z',
      'order_items': [
        {'name': 'Soup', 'quantity': 1, 'unit_price': 10, 'menu_items': {'preparation_time': 5}},
        {'name': 'Grill', 'quantity': 1, 'unit_price': 40, 'menu_items': {'preparation_time': 20}},
      ],
    });
    expect(timed.prepMinutes, 20);
    expect(timed.isLate(DateTime.parse('2026-12-08T18:19:00Z')), isFalse);
    expect(timed.isLate(DateTime.parse('2026-12-08T18:20:00Z')), isTrue);
    expect(timed.copyWith(status: 'served').isLate(DateTime.parse('2026-12-08T18:40:00Z')), isFalse);
    expect(item?.matchesQuery('wrap'), isTrue);
    expect(productFromMenuRow({'id': 'dish-2', 'name': 'Off', 'price': 10, 'is_available': false}), isNull);
    expect(
      productFromMenuRow({
        'id': 'dish-3',
        'name': 'Hidden',
        'price': 10,
        'is_available': true,
        'category_id': 'old',
        'menu_categories': {'name': 'Retired', 'display_order': 9, 'is_active': false},
      }),
      isNull,
    );
  });

  test('employee login matches email, portal password, and active employment', () {
    const row = {
      'user_id': 'user-1',
      'email': 'cashier@shop.test',
      'first_name': 'Ada',
      'last_name': 'Cashier',
      'is_active': true,
      'end_date': null,
      'portal_password': 'secret',
    };
    final allowed = assessEmployee(row, authUserId: 'user-1', password: 'secret', today: DateTime(2026, 12, 8));
    expect(allowed.allowed, isTrue);
    expect(allowed.name, 'Ada Cashier');

    final wrongPassword = assessEmployee(row, authUserId: 'user-1', password: 'other', today: DateTime(2026, 12, 8));
    expect(wrongPassword.badPassword, isTrue);

    final inactive = assessEmployee({...row, 'is_active': false}, authUserId: 'user-1', password: 'secret');
    expect(inactive.allowed, isFalse);
    expect(inactive.badPassword, isFalse);

    final left = assessEmployee({...row, 'end_date': '2026-12-07'}, authUserId: 'user-1', password: 'secret', today: DateTime(2026, 12, 8));
    expect(left.allowed, isFalse);

    final otherUser = assessEmployee({...row, 'user_id': 'user-2'}, authUserId: 'user-1', password: 'secret');
    expect(otherUser.allowed, isFalse);

    final authPasswordOnly = assessEmployee({...row, 'portal_password': ''}, authUserId: 'user-1', password: 'secret');
    expect(authPasswordOnly.allowed, isTrue);
  });

  test('a table order stores the zone, table, notes, and category', () async {
    SharedPreferences.setMockInitialValues({});
    final api = _Api();
    final printer = _Printer();
    final controller = PosController(
      settingsStore: SettingsStore(),
      api: api,
      printer: printer,
      settings: PosSettings.defaults.withPrinter(
        const TillPrinter(
          role: PrinterRole.kitchen,
          kind: PrinterKind.bluetooth,
          name: 'Kitchen',
          address: 'AA:BB:CC:DD:EE:FF',
          port: 9100,
          usbVendorId: '',
          usbProductId: '',
        ),
      ),
      clock: () => DateTime(2026, 12, 8, 22, 15, 4),
    );
    controller.zones = const [DiningZone(id: 'terrace', name: 'Terrace', description: '')];
    controller.tables = const [DiningTable(id: 'table-4', name: '4', zoneId: 'terrace', capacity: 4)];
    controller.employeeId = 'emp-1';
    controller.selectZone('terrace');
    controller.selectTable('table-4');
    controller.addProduct(
      const Product(id: 'dish', name: 'Dholl puri', sellingPrice: 80, soldBy: SoldBy.piece, barcode: '', categoryId: 'street'),
    );
    controller.setOrderNotes('No chilli');
    controller.setCustomer('Asha');
    controller.setCustomerPhone('57123456');
    await controller.placeOrder();
    expect(controller.saleError, isNull);
    expect(controller.cart, isEmpty);
    expect(controller.toast, 'Order ORD-20261208-1 sent.');
    expect(printer.sent, isNotEmpty);
    expect(api.placed?.zoneId, 'terrace');
    expect(api.placed?.tableId, 'table-4');
    expect(api.placed?.notes, 'No chilli');
    expect(api.placed?.customerName, 'Asha');
    expect(api.placed?.customerPhone, '57123456');
    expect(api.placed?.employeeId, 'emp-1');
    expect(api.placed?.lines.single.categoryId, 'street');
    expect(api.placed?.lines.single.menuItemId, 'dish');
    expect(api.placed?.lines.single.quantity, 1);
    expect(api.placed?.lines.single.unitPrice, 80);

    controller.openTableIds = {};
    controller.addProduct(
      const Product(id: 'dish', name: 'Dholl puri', sellingPrice: 80, soldBy: SoldBy.piece, barcode: '', categoryId: 'street'),
    );
    await controller.placeOrder();
    expect(controller.saleError, 'Enter a customer name or mobile number.');
    expect(api.placed?.customerName, 'Asha');
  });

  test('cash opens the drawer and card does not', () async {
    SharedPreferences.setMockInitialValues({});
    final api = _Api()..employee = true;
    final printer = _Printer();
    final controller = PosController(
      settingsStore: SettingsStore(),
      api: api,
      printer: printer,
      settings: PosSettings.defaults,
      clock: () => DateTime.utc(2026, 11, 26, 8),
    );
    controller.company = const CompanyInfo(
      name: 'Cold Store',
      address: 'Royal Road',
      city: '',
      phone: '212 0000',
      vatRegistered: false,
      vatPricing: VatPricing.exclusive,
      vatNumber: 'VAT20345678',
    );
    controller.products = const [Product(id: 'lamb', name: 'Lamb', sellingPrice: 280, soldBy: SoldBy.weight, barcode: '123')];
    controller.onBarcode('123');
    controller.setGrams('lamb', '450');
    controller.setTendered('200');
    await controller.charge();
    expect(api.nextCalls, 1);
    expect(controller.completed?.number, 'INV-12');
    expect(printer.sent.last, isNot(equals(drawerPulse(2))));
    expect(printer.sent.last.length, greaterThan(drawerPulse(2).length));
    expect(printer.sent.last.sublist(printer.sent.last.length - 5), drawerPulse(2));

    controller.openNewSale();
    controller.setPayMethod(PayMethod.card);
    controller.addProduct(const Product(id: 'ice', name: 'Ice', sellingPrice: 50, soldBy: SoldBy.piece, barcode: ''));
    await controller.charge();
    expect(api.nextCalls, 2);
    expect(_hasPulse(printer.sent.last), isFalse);
  });

  test('reprint does not reserve another number', () async {
    SharedPreferences.setMockInitialValues({});
    final api = _Api();
    final printer = _Printer();
    final controller = PosController(settingsStore: SettingsStore(), api: api, printer: printer, settings: PosSettings.defaults);
    controller.company = CompanyInfo.empty;
    await controller.reprint(
      PastSale(
        id: 'sale-1',
        number: 'INV-4',
        createdAt: DateTime.utc(2026, 11, 26, 9),
        customerName: 'Cash sale',
        status: 'paid',
        lines: const [StoredLine(productId: null, description: 'Ice', quantity: 1, unitPrice: 50, vatRate: 0)],
        method: 'cash',
        reference: '',
        paid: 50,
        total: 50,
      ),
    );
    expect(api.nextCalls, 0);
    expect(printer.sent, isNotEmpty);
    expect(String.fromCharCodes(printer.sent.single.where((byte) => byte >= 32 && byte < 127)), contains('INV-4'));
  });
}

bool _hasPulse(List<int> bytes) {
  for (var i = 0; i <= bytes.length - 5; i++) {
    if (bytes[i] == 0x1B && bytes[i + 1] == 0x70) return true;
  }
  return false;
}

class _Printer implements ReceiptPrinter {
  final sent = <List<int>>[];

  @override
  Future<List<NamedDevice>> bluetoothDevices() async => const [];

  @override
  Future<bool> probe(PosSettings settings) async => false;

  @override
  Future<void> send(PosSettings settings, List<int> bytes) async {
    sent.add(bytes);
  }

  @override
  Future<List<NamedDevice>> usbDevices() async => const [];
}

class _Api implements PosApi {
  AuthFailure? signInError;
  bool employee = true;
  bool signedOut = false;
  int nextCalls = 0;

  @override
  SessionSnapshot? currentSession() => null;

  @override
  Future<CompanyInfo> fetchCompany() async => CompanyInfo.empty;

  @override
  Future<DashboardData> fetchDashboard(String today) async => const DashboardData(count: 0, total: 0, recent: []);

  @override
  Future<List<PastSale>> fetchTodaySales(String today) async => const [];

  @override
  Future<List<Product>> fetchProducts() async => const [];

  @override
  Future<List<Product>> fetchMenuItems() async => const [];

  @override
  Future<DiningFloor> fetchDiningFloor() async => const DiningFloor(zones: [], tables: [], openTableIds: {});

  TableOrderDraft? placed;

  @override
  Future<String> nextOrderNumber(DateTime when) async => orderNumberFor(when, 1);

  @override
  Future<List<ServiceOrder>> fetchServiceOrders() async => const [];

  @override
  Stream<void> watchServiceOrders() => const Stream.empty();

  @override
  Future<List<ServiceOrder>> fetchTodayBillOrders(DateTime when) async => const [];

  @override
  Future<List<ServiceOrder>> searchBillOrders({required String by, required String query}) async => const [];

  @override
  Future<void> updateOrderStatus({required String id, required String status}) async {}

  @override
  Future<PlacedOrder> placeTableOrder(TableOrderDraft draft) async {
    placed = draft;
    return PlacedOrder(id: draft.id, number: draft.orderNumber, addedToOpenOrder: false);
  }

  @override
  Future<void> saveProduct(ProductDraft draft) async {}

  @override
  Future<void> deleteProduct(String id) async {}

  @override
  Future<void> insertInvoice(Map<String, dynamic> row) async {}

  @override
  Future<void> insertLines(List<Map<String, dynamic>> rows) async {}

  @override
  Future<void> insertPayment(Map<String, dynamic> row) async {}

  @override
  Future<String> nextInvoiceNumber() async {
    nextCalls += 1;
    return 'INV-${11 + nextCalls}';
  }

  @override
  Future<EmployeeAccess> employeeAccess(String userId, String email, {String? password}) async {
    if (!employee) return const EmployeeAccess.denied();
    return EmployeeAccess.allowed(id: 'emp-1', name: 'Ada Cashier', email: email);
  }

  @override
  Future<SessionSnapshot> signIn(String email, String password) async {
    final error = signInError;
    if (error != null) throw error;
    return SessionSnapshot(userId: 'user-1', email: email);
  }

  @override
  Future<void> signOut() async {
    signedOut = true;
  }

  @override
  Future<void> voidInvoice({required String id, required String number}) async {}
}
