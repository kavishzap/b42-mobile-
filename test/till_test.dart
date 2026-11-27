import 'package:flutter_test/flutter_test.dart';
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
    expect(loaded.printerPort, 9100);
    await SettingsStore().save(loaded.copyWith(savedEmail: 'cashier@shop.test', staySignedIn: false));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys().any((key) => key.toLowerCase().contains('password')), isFalse);
    expect(prefs.getString(SettingsStore.emailKey), 'cashier@shop.test');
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

  test('a missing profile is refused and a bad password uses the till message', () async {
    SharedPreferences.setMockInitialValues({});
    final api = _Api();
    final controller = PosController(settingsStore: SettingsStore(), api: api, printer: _Printer(), settings: PosSettings.defaults);
    api.signInError = const AuthFailure(invalidCredentials: true, message: 'Invalid login credentials');
    await controller.signIn('cashier@shop.test', 'wrong', true);
    expect(controller.loginError, 'Invalid email or password.');
    expect(controller.signedIn, isFalse);

    api.signInError = null;
    api.profile = false;
    await controller.signIn('cashier@shop.test', 'secret', true);
    expect(controller.loginError, 'This account cannot use the till');
    expect(api.signedOut, isTrue);
    expect(controller.signedIn, isFalse);
  });

  test('cash opens the drawer and card does not', () async {
    SharedPreferences.setMockInitialValues({});
    final api = _Api()..profile = true;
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
  bool profile = true;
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
  Future<bool> profileExists(String userId) async => profile;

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
