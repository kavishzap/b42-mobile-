import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

import '../data/company_store.dart';
import '../data/pos_api.dart';
import '../data/settings_store.dart';
import '../domain/pricing.dart';
import '../domain/receipt.dart';
import '../domain/sale_poster.dart';
import '../domain/settings.dart';
import '../printing/logo_raster.dart';
import '../printing/receipt_printer.dart';

class CompletedSale {
  const CompletedSale({
    required this.id,
    required this.number,
    required this.status,
    required this.createdAt,
    required this.customerName,
    required this.method,
    required this.reference,
    required this.tendered,
    required this.change,
    required this.lines,
    required this.net,
    required this.vat,
    required this.due,
    required this.presentation,
    this.notes = '',
  });

  final String id;
  final String number;
  final String status;
  final DateTime createdAt;
  final String customerName;
  final PayMethod method;
  final String reference;
  final double? tendered;
  final double? change;
  final List<ReceiptLineView> lines;
  final double net;
  final double vat;
  final double due;
  final VatPresentation presentation;
  final String notes;

  CompletedSale copyWith({String? status}) {
    return CompletedSale(
      id: id,
      number: number,
      status: status ?? this.status,
      createdAt: createdAt,
      customerName: customerName,
      method: method,
      reference: reference,
      tendered: tendered,
      change: change,
      lines: lines,
      net: net,
      vat: vat,
      due: due,
      presentation: presentation,
      notes: notes,
    );
  }
}

class PosController extends ChangeNotifier {
  PosController({
    required this.settingsStore,
    required this.api,
    required this.printer,
    PosSettings? settings,
    CompanyStore? companyStore,
    DateTime Function()? clock,
    String Function()? newId,
  }) : settings = settings ?? PosSettings.defaults,
       companyStore = companyStore ?? CompanyStore(),
       _clock = clock ?? DateTime.now,
       _newId = newId ?? (() => _uuid.v4());

  final SettingsStore settingsStore;
  final CompanyStore companyStore;
  final PosApi api;
  final ReceiptPrinter printer;
  final DateTime Function() _clock;
  final String Function() _newId;
  final SalePoster poster = SalePoster();

  PosSettings settings;
  bool booting = true;
  bool signedIn = false;
  bool loginBusy = false;
  String? loginError;
  String employeeId = '';
  String employeeName = '';
  String employeeEmail = '';
  CompanyInfo company = CompanyInfo.empty;
  List<Product> products = [];
  List<Product> menuItems = [];
  List<DiningZone> zones = [];
  List<DiningTable> tables = [];
  Set<String> openTableIds = {};
  String? selectedZoneId;
  String? selectedTableId;
  String? catalogError;
  String? menuError;
  String? floorError;
  List<CartLine> cart = [];
  String customerName = '';
  String customerPhone = '';
  PayMethod payMethod = PayMethod.cash;
  String tenderedText = '';
  String cardReference = '';
  String orderNotes = '';
  CompletedSale? completed;
  bool chargeBusy = false;
  String? saleError;
  int todayCount = 0;
  int ordersToday = 0;
  double todayTotal = 0;
  List<PastSale> recent = [];
  List<ServiceOrder> serviceOrders = [];
  String? ordersError;
  StreamSubscription<void>? _kitchenWatch;
  Timer? _kitchenRefresh;
  String? updatingOrderId;
  List<PastSale> todaySales = [];
  String? dashboardError;
  String? todaySalesError;
  bool printerConnected = false;
  bool kitchenConnected = false;
  bool printerBusy = false;
  int navIndex = 0;
  String? toast;
  String? focusProductId;
  int cartRevision = 0;
  bool _disposed = false;
  static final Uuid _uuid = Uuid();

  bool get cartLocked => completed != null || poster.invoiceInserted;

  DiningZone? get selectedZone {
    for (final zone in zones) {
      if (zone.id == selectedZoneId) return zone;
    }
    return null;
  }

  DiningTable? get selectedTable {
    for (final table in tables) {
      if (table.id == selectedTableId) return table;
    }
    return null;
  }

  CartQuote? get quote {
    if (cart.isEmpty) return null;
    return quoteCart(cart, company);
  }

  String _id() => _newId();

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _persist() {
    unawaited(settingsStore.save(settings));
  }

  String? takeToast() {
    final message = toast;
    toast = null;
    return message;
  }

  String? takeFocusProduct() {
    final id = focusProductId;
    focusProductId = null;
    return id;
  }

  Future<void> boot() async {
    booting = true;
    _notify();
    try {
      settings = await settingsStore.load();
      final cached = await companyStore.load();
      if (cached != null) company = await _withLogo(cached);
      final session = api.currentSession();
      if (!settings.staySignedIn) {
        if (session != null) await api.signOut();
        signedIn = false;
      } else if (session != null) {
        await _enter(session);
      }
    } catch (_) {
      signedIn = false;
      loginError = 'The till could not reach the shop. Try again.';
    } finally {
      booting = false;
      _notify();
    }
  }

  Future<void> signIn(String email, String password, bool stay) async {
    loginBusy = true;
    loginError = null;
    _notify();
    try {
      final session = await api.signIn(email, password);
      settings = settings.copyWith(staySignedIn: stay, savedEmail: stay ? email.trim() : '');
      await settingsStore.save(settings);
      await _enter(session, password: password);
    } on AuthFailure catch (error) {
      signedIn = false;
      loginError = error.invalidCredentials ? 'Invalid email or password.' : error.message;
    } catch (_) {
      signedIn = false;
      loginError = 'The till could not reach the shop. Try again.';
    } finally {
      loginBusy = false;
      _notify();
    }
  }

  Future<void> _enter(SessionSnapshot session, {String? password}) async {
    final access = await api.employeeAccess(session.userId, session.email, password: password);
    if (!access.allowed) {
      await api.signOut();
      signedIn = false;
      employeeId = '';
      employeeName = '';
      employeeEmail = '';
      loginError = access.badPassword ? 'Invalid email or password.' : 'This employee cannot use the till';
      return;
    }
    signedIn = true;
    loginError = null;
    employeeId = access.id;
    employeeName = access.name;
    employeeEmail = access.email.isEmpty ? session.email : access.email;
    navIndex = 0;
    await _loadShop();
  }

  Future<void> signOut() async {
    await api.signOut();
    if (!settings.staySignedIn) {
      settings = settings.copyWith(savedEmail: '');
      await settingsStore.save(settings);
    }
    signedIn = false;
    employeeId = '';
    employeeName = '';
    employeeEmail = '';
    _stopKitchenWatch();
    cart = [];
    completed = null;
    poster.reset();
    navIndex = 0;
    _notify();
  }

  Future<void> _loadShop() async {
    await _refreshCompany(keepCached: true);
    await refreshCatalog();
    await refreshMenu();
    await refreshFloor();
    await refreshOrders();
    await refreshDashboard();
  }

  Future<void> refreshCompany() async {
    await _refreshCompany(keepCached: true);
    _notify();
  }

  Future<void> _refreshCompany({required bool keepCached}) async {
    try {
      final remote = await api.fetchCompany();
      if (remote.name.trim().isEmpty && remote.legalName.trim().isEmpty && remote.phone.trim().isEmpty) {
        if (!keepCached) company = CompanyInfo.empty;
        return;
      }
      company = await _withLogo(remote);
      await companyStore.save(company);
    } catch (_) {
      if (!keepCached) company = CompanyInfo.empty;
      catalogError = 'The shop details could not be loaded.';
    }
  }

  Future<void> refreshCatalog() async {
    try {
      products = await api.fetchProducts();
      catalogError = null;
    } catch (_) {
      catalogError = 'The products could not be loaded.';
    }
    _notify();
  }

  Future<void> refreshFloor() async {
    try {
      final floor = await api.fetchDiningFloor();
      zones = floor.zones;
      tables = floor.tables;
      openTableIds = floor.openTableIds;
      floorError = null;
      if (selectedZoneId != null && zones.every((zone) => zone.id != selectedZoneId)) {
        selectedZoneId = null;
        selectedTableId = null;
      }
      if (selectedTableId != null && tables.every((table) => table.id != selectedTableId)) {
        selectedTableId = null;
      }
    } catch (_) {
      floorError = 'The floor could not be loaded.';
    }
    _notify();
  }

  Future<void> refreshMenu() async {
    try {
      menuItems = await api.fetchMenuItems();
      menuError = null;
    } catch (_) {
      menuError = 'The menu could not be loaded.';
    }
    _notify();
  }

  Future<String?> saveProduct(ProductDraft draft) async {
    try {
      await api.saveProduct(draft);
      await refreshCatalog();
      return null;
    } on ProductException catch (error) {
      return error.message;
    } catch (_) {
      return 'The product was not saved.';
    }
  }

  Future<String?> deleteProduct(String id) async {
    try {
      await api.deleteProduct(id);
      await refreshCatalog();
      return null;
    } on ProductException catch (error) {
      return error.message;
    } catch (_) {
      return 'The product was not deleted.';
    }
  }

  Future<void> refreshDashboard() async {
    try {
      final data = await api.fetchDashboard(localDate(_clock()));
      todayCount = data.count;
      todayTotal = data.total;
      ordersToday = data.ordersToday;
      recent = data.recent;
      dashboardError = null;
    } catch (_) {
      dashboardError = 'Today’s sales could not be loaded.';
    }
    _notify();
  }

  Future<void> refreshOrders() async {
    try {
      serviceOrders = await api.fetchServiceOrders();
      ordersError = null;
    } catch (_) {
      ordersError = 'Orders could not be loaded.';
    }
    _notify();
  }

  void _watchKitchen() {
    if (_kitchenWatch != null) return;
    _kitchenWatch = api.watchServiceOrders().listen((_) => _scheduleKitchenRefresh());
  }

  void _scheduleKitchenRefresh() {
    _kitchenRefresh?.cancel();
    _kitchenRefresh = Timer(const Duration(milliseconds: 400), () {
      if (_disposed || !signedIn || navIndex != 2) return;
      unawaited(refreshOrders());
    });
  }

  void _stopKitchenWatch() {
    _kitchenRefresh?.cancel();
    _kitchenRefresh = null;
    final watch = _kitchenWatch;
    _kitchenWatch = null;
    watch?.cancel();
  }

  Future<void> changeOrderStatus(String id, String status) async {
    if (!orderStatuses.contains(status)) return;
    updatingOrderId = id;
    ordersError = null;
    _notify();
    try {
      await api.updateOrderStatus(id: id, status: status);
      serviceOrders = [for (final order in serviceOrders) order.id == id ? order.copyWith(status: status) : order];
      unawaited(refreshFloor());
    } on SaleException catch (error) {
      ordersError = error.message;
    } catch (_) {
      ordersError = 'The status was not changed.';
    } finally {
      updatingOrderId = null;
      _notify();
    }
  }

  Future<void> refreshTodaySales() async {
    try {
      todaySales = await api.fetchTodaySales(localDate(_clock()));
      todaySalesError = null;
    } catch (_) {
      todaySalesError = 'Today’s sales could not be loaded.';
    }
    _notify();
  }

  Future<CompanyInfo> _withLogo(CompanyInfo shop) async {
    if (shop.logoBytes.isNotEmpty) return shop;
    try {
      final data = await rootBundle.load('assets/branding/l360_icon.png');
      final bytes = logoRasterBytes(data.buffer.asUint8List());
      if (bytes.isEmpty) return shop;
      return shop.withLogo(bytes);
    } catch (_) {
      return shop;
    }
  }

  Future<void> refreshPrinter() async {
    printerConnected = await _probe(PrinterRole.counter);
    kitchenConnected = await _probe(PrinterRole.kitchen);
    _notify();
  }

  Future<bool> _probe(PrinterRole role) async {
    final target = settings.printerFor(role);
    if (target == null) {
      if (role != PrinterRole.counter || settings.printerAddress.trim().isEmpty) return false;
      try {
        return await printer.probe(settings);
      } catch (_) {
        return false;
      }
    }
    if (!target.isReady) return false;
    try {
      return await printer.probe(settings.using(target));
    } catch (_) {
      return false;
    }
  }

  /// Sends only to the named printer. Never falls back to the other one.
  Future<String?> _sendTo(PrinterRole role, List<int> bytes) async {
    final target = settings.printerFor(role);
    if (target == null || !target.isReady) return 'Add the ${role.label} printer in Settings.';
    try {
      await printer.send(settings.using(target), bytes);
      if (role == PrinterRole.kitchen) {
        kitchenConnected = true;
      } else {
        printerConnected = true;
      }
      return null;
    } catch (_) {
      if (role == PrinterRole.kitchen) {
        kitchenConnected = false;
      } else {
        printerConnected = false;
      }
      return 'The ${role.label} printer did not print.';
    }
  }

  Future<void> _sendReceipt(List<int> bytes) async {
    final counter = settings.printerFor(PrinterRole.counter);
    await printer.send(counter == null ? settings : settings.using(counter), bytes);
  }

  void setNav(int index) {
    navIndex = index;
    _notify();
    if (index != 2) _stopKitchenWatch();
    if (index == 0) {
      unawaited(refreshDashboard());
    } else if (index == 1) {
      unawaited(refreshCompany());
      unawaited(refreshMenu());
      unawaited(refreshFloor());
    } else if (index == 2) {
      _watchKitchen();
      unawaited(refreshOrders());
    } else if (index == 3 || index == 4) {
      unawaited(refreshCompany());
    }
  }

  void openNewSale() {
    if (poster.invoiceInserted && completed == null) {
      navIndex = 1;
      _notify();
      return;
    }
    completed = null;
    cart = [];
    customerName = '';
    customerPhone = '';
    tenderedText = '';
    cardReference = '';
    orderNotes = '';
    saleError = null;
    selectedZoneId = null;
    selectedTableId = null;
    payMethod = PayMethod.cash;
    cartRevision += 1;
    if (!poster.invoiceInserted) {
      poster.lineIds = null;
    }
    navIndex = 1;
    _notify();
    unawaited(refreshCompany());
    unawaited(refreshMenu());
  }

  void setCustomer(String value) {
    customerName = value;
    _notify();
  }

  void setCustomerPhone(String value) {
    customerPhone = value;
    _notify();
  }

  void setPayMethod(PayMethod method) {
    payMethod = method;
    _notify();
  }

  void setTendered(String value) {
    tenderedText = value;
    _notify();
  }

  void setCardReference(String value) {
    cardReference = value;
    _notify();
  }

  void setOrderNotes(String value) {
    orderNotes = value;
    _notify();
  }

  void selectZone(String id) {
    selectedZoneId = id;
    selectedTableId = null;
    saleError = null;
    _notify();
  }

  void selectTable(String id) {
    selectedTableId = id;
    cart = [];
    orderNotes = '';
    customerName = '';
    customerPhone = '';
    saleError = null;
    cartRevision += 1;
    _notify();
    unawaited(refreshMenu());
  }

  void clearZone() {
    selectedZoneId = null;
    selectedTableId = null;
    cart = [];
    orderNotes = '';
    customerName = '';
    customerPhone = '';
    saleError = null;
    cartRevision += 1;
    _notify();
  }

  void clearTable() {
    selectedTableId = null;
    cart = [];
    orderNotes = '';
    customerName = '';
    customerPhone = '';
    saleError = null;
    cartRevision += 1;
    _notify();
  }

  Future<void> placeOrder() async {
    if (chargeBusy) return;
    final zone = selectedZone;
    final table = selectedTable;
    if (zone == null || table == null) {
      saleError = 'Choose a zone and a table first.';
      _notify();
      return;
    }
    final guestName = customerName.trim();
    final guestPhone = customerPhone.trim();
    if (!openTableIds.contains(table.id) && guestName.isEmpty && guestPhone.isEmpty) {
      saleError = 'Enter a customer name or mobile number.';
      _notify();
      return;
    }
    if (cart.isEmpty) {
      saleError = 'Add a dish first.';
      _notify();
      return;
    }
    if (cart.any((line) => line.categoryId.isEmpty)) {
      saleError = 'A dish is missing its category.';
      _notify();
      return;
    }
    if (cart.any((line) => line.soldBy == SoldBy.weight && line.grams <= 0)) {
      saleError = 'Enter the weight in grams.';
      _notify();
      return;
    }
    chargeBusy = true;
    saleError = null;
    _notify();
    final ticketItems = [...cart];
    final ticketNotes = orderNotes.trim();
    final ticketPlace = [zone.name, table.name].where((value) => value.trim().isNotEmpty).join(' · ');
    final ticketGuest = [guestName, guestPhone].where((value) => value.isNotEmpty).join(' · ');
    try {
      final placed = await api.placeTableOrder(
        TableOrderDraft(
          id: _id(),
          orderNumber: await api.nextOrderNumber(_clock()),
          zoneId: zone.id,
          tableId: table.id,
          notes: orderNotes.trim(),
          customerName: guestName,
          customerPhone: guestPhone,
          employeeId: employeeId,
          lines: [
            for (final line in cart)
              TableOrderLine(
                id: _id(),
                menuItemId: line.productId,
                categoryId: line.categoryId,
                name: line.name,
                quantity: line.soldBy == SoldBy.weight ? line.grams / 1000 : line.pieces,
                unitPrice: line.sellingPrice,
              ),
          ],
        ),
      );
      cart = [];
      orderNotes = '';
      customerName = '';
      customerPhone = '';
      tenderedText = '';
      cardReference = '';
      cartRevision += 1;
      openTableIds = {...openTableIds, table.id};
      final problem = await _printKitchenTicket(
        number: placed.number,
        place: ticketPlace,
        customer: ticketGuest,
        items: ticketItems,
        notes: ticketNotes,
        added: placed.addedToOpenOrder,
      );
      final saved = placed.addedToOpenOrder ? 'Added to ${placed.number}.' : 'Order ${placed.number} sent.';
      toast = problem == null ? saved : '$saved $problem';
      unawaited(refreshOrders());
    } on SaleException catch (error) {
      saleError = error.message;
    } catch (_) {
      saleError = 'The order was not saved. Try again.';
    } finally {
      chargeBusy = false;
      _notify();
    }
  }

  bool addProduct(Product product) {
    if (cartLocked) return false;
    final index = cart.indexWhere((line) => line.productId == product.id);
    if (product.soldBy == SoldBy.weight) {
      if (index < 0) cart = [...cart, CartLine.fromProduct(product, pieces: 0, grams: 0)];
      focusProductId = product.id;
      saleError = null;
      _notify();
      return true;
    }
    if (index < 0) {
      cart = [...cart, CartLine.fromProduct(product)];
    } else {
      final line = cart[index];
      final next = [...cart];
      next[index] = line.copyWith(pieces: line.pieces + 1);
      cart = next;
    }
    saleError = null;
    _notify();
    return true;
  }

  void setGrams(String productId, String raw) {
    if (cartLocked) return;
    final grams = parseGrams(raw);
    cart = [
      for (final line in cart)
        if (line.productId == productId) line.copyWith(grams: grams) else line,
    ];
    _notify();
  }

  void increment(String productId) {
    if (cartLocked) return;
    cart = [
      for (final line in cart)
        if (line.productId == productId && line.soldBy == SoldBy.piece) line.copyWith(pieces: line.pieces + 1) else line,
    ];
    _notify();
  }

  void decrement(String productId) {
    if (cartLocked) return;
    cart = [
      for (final line in cart)
        if (line.productId == productId && line.soldBy == SoldBy.piece && line.pieces > 1)
          line.copyWith(pieces: line.pieces - 1)
        else
          line,
    ];
    _notify();
  }

  void removeLine(String productId) {
    if (cartLocked) return;
    cart = [for (final line in cart) if (line.productId != productId) line];
    _notify();
  }

  void clearCart() {
    if (cartLocked) return;
    cart = [];
    customerName = '';
    customerPhone = '';
    tenderedText = '';
    cardReference = '';
    orderNotes = '';
    saleError = null;
    cartRevision += 1;
    _notify();
  }

  void onBarcode(String raw) {
    if (!settings.scannerEnabled || cartLocked) return;
    final code = raw.trim();
    if (code.isEmpty) return;
    final matches = products.where((product) => product.barcode.trim().isNotEmpty && product.barcode.trim() == code).toList();
    if (matches.length != 1) {
      settings = settings.copyWith(lastUnknownBarcode: code);
      _persist();
      toast = 'No product for this barcode';
      _notify();
      return;
    }
    if (settings.lastUnknownBarcode.isNotEmpty) {
      settings = settings.copyWith(lastUnknownBarcode: '');
      _persist();
    }
    addProduct(matches.first);
  }

  Future<void> charge() async {
    if (chargeBusy || completed != null) return;
    if (cart.isEmpty) {
      saleError = 'Add a menu item first.';
      _notify();
      return;
    }
    if (cart.any((line) => line.soldBy == SoldBy.weight && line.grams <= 0)) {
      saleError = 'Enter the weight in grams.';
      _notify();
      return;
    }
    final priced = quoteCart(cart, company);
    if (priced.due <= 0) {
      saleError = 'The total must be more than zero.';
      _notify();
      return;
    }
    double? tendered;
    double? change;
    if (payMethod == PayMethod.cash) {
      tendered = parseMoney(tenderedText);
      if (tendered == null) {
        saleError = 'Enter the cash tendered.';
        _notify();
        return;
      }
      if (centsOf(tendered) < centsOf(priced.due)) {
        saleError = 'The cash tendered is less than the total.';
        _notify();
        return;
      }
      change = roundMoney(tendered - priced.due);
    }
    chargeBusy = true;
    saleError = null;
    _notify();
    final when = _clock();
    try {
      final posted = await poster.post(
        gateway: api,
        newId: _id,
        draft: SaleDraft(
          customerName: cashSaleName(customerName),
          invoiceDate: localDate(when),
          createdAt: when,
          method: paymentMethodValue(payMethod),
          reference: payMethod == PayMethod.card ? cardReference.trim() : '',
          paidAmount: priced.due,
          notes: orderNotes.trim(),
          lines: [
            for (var i = 0; i < cart.length; i++)
              SaleLineDraft(
                productId: cart[i].productId,
                description: cart[i].name,
                quantity: priced.lines[i].quantity,
                unitPrice: priced.lines[i].unitPrice,
                vatRate: priced.lines[i].vatRate,
              ),
          ],
        ),
      );
      final views = receiptLinesForSale(cart: cart, prices: priced.lines);
      completed = CompletedSale(
        id: posted.id,
        number: posted.number,
        status: 'paid',
        createdAt: when,
        customerName: cashSaleName(customerName),
        method: payMethod,
        reference: payMethod == PayMethod.card ? cardReference.trim() : '',
        tendered: tendered,
        change: change,
        lines: views,
        net: priced.net,
        vat: priced.vat,
        due: priced.due,
        presentation: priced.presentation,
        notes: orderNotes.trim(),
      );
      poster.reset();
      await _afterCharge(completed!);
      await refreshDashboard();
    } on SaleException catch (error) {
      saleError = error.message;
    } catch (_) {
      saleError = 'The sale was not saved. Try Charge again.';
    } finally {
      chargeBusy = false;
      _notify();
    }
  }

  Future<void> _afterCharge(CompletedSale sale) async {
    final printReceipt = settings.autoPrint;
    final openDrawer = sale.method == PayMethod.cash && settings.openDrawerOnCash;
    final receipt = printReceipt ? _bytesForCompleted(sale) : const <int>[];
    final bytes = saleJob(
      receipt: receipt,
      printReceipt: printReceipt,
      openDrawer: openDrawer,
      drawerPin: settings.drawerPin,
    );
    if (bytes.isEmpty) return;
    try {
      await _sendReceipt(bytes);
      printerConnected = true;
    } catch (_) {
      printerConnected = false;
      toast = printReceipt ? 'Sale saved. The receipt did not print.' : 'Sale saved. The cash drawer did not open.';
    }
  }

  Future<void> voidSale() async {
    final sale = completed;
    if (sale == null || !sale.number.startsWith('INV-') || sale.status == 'void') return;
    try {
      await api.voidInvoice(id: sale.id, number: sale.number);
      completed = sale.copyWith(status: 'void');
      toast = '${sale.number} is void.';
      await refreshDashboard();
      await refreshTodaySales();
    } catch (_) {
      saleError = 'The sale was not voided.';
      _notify();
    }
  }

  Future<void> voidPastSale(PastSale sale) async {
    if (!sale.number.startsWith('INV-') || sale.status == 'void') return;
    try {
      await api.voidInvoice(id: sale.id, number: sale.number);
      if (completed?.id == sale.id) completed = completed!.copyWith(status: 'void');
      toast = '${sale.number} is void.';
      await refreshDashboard();
      await refreshTodaySales();
    } catch (_) {
      toast = 'The sale was not voided.';
      _notify();
    }
  }

  Future<void> reprint(PastSale sale) async {
    if (!sale.number.startsWith('INV-')) {
      toast = 'This sale has no invoice number.';
      _notify();
      return;
    }
    final presentation = sale.lines.every((line) => line.vatRate == 0)
        ? VatPresentation.off
        : company.vatPricing == VatPricing.inclusive
        ? VatPresentation.inclusive
        : VatPresentation.exclusive;
    final views = receiptLinesForStored(lines: sale.lines, products: products, presentation: presentation);
    final vat = storedVat(sale.lines);
    final total = presentation == VatPresentation.inclusive
        ? roundMoney(views.fold<double>(0, (sum, line) => sum + line.amount))
        : storedGross(sale.lines);
    final net = presentation == VatPresentation.inclusive ? roundMoney(total - vat) : storedNet(sale.lines);
    try {
      final built = buildSaleReceipt(
        company: company,
        number: sale.number,
        when: sale.createdAt,
        lines: views,
        presentation: presentation,
        net: net,
        vat: vat,
        total: total,
        paymentLabel: sale.method == 'bank' ? 'Card' : 'Cash',
        tendered: null,
        change: null,
        reference: sale.reference,
        footer: settings.footer,
        notes: sale.notes,
        columns: settings.paper.columns,
      );
      await _sendReceipt(built.bytes);
      printerConnected = true;
      toast = 'Receipt ${sale.number} sent.';
    } catch (_) {
      printerConnected = false;
      toast = 'The receipt did not print.';
    }
    _notify();
  }

  Future<void> openDrawer() async {
    await _sendDrawer(announce: false);
  }

  Future<void> testDrawer() async {
    await _sendDrawer(announce: true);
  }

  Future<void> _sendDrawer({required bool announce}) async {
    if (printerBusy) return;
    printerBusy = true;
    _notify();
    try {
      await _sendReceipt(drawerPulse(settings.drawerPin));
      printerConnected = true;
      if (announce) toast = 'Drawer pulse sent.';
    } catch (_) {
      printerConnected = false;
      toast = 'The cash drawer did not open. Check the printer.';
    } finally {
      printerBusy = false;
      _notify();
    }
  }

  Future<String?> _printKitchenTicket({
    required String number,
    required String place,
    required String customer,
    required List<CartLine> items,
    required String notes,
    required bool added,
  }) async {
    final built = buildKitchenTicket(
      number: number,
      when: _clock(),
      place: place,
      customer: customer,
      items: items,
      notes: notes,
      added: added,
      columns: settings.paper.columns,
    );
    return _sendTo(PrinterRole.kitchen, built.bytes);
  }

  Future<void> printCompiledBill({
    required List<ServiceOrder> orders,
    required CartQuote quote,
    required List<ReceiptLineView> lines,
    required PayMethod method,
    required double? tendered,
    required double? change,
    required String reference,
  }) async {
    if (printerBusy || orders.isEmpty) return;
    printerBusy = true;
    _notify();
    final details = <String>[
      for (final order in orders) ...[
        order.number,
        if (order.zoneName.isNotEmpty) 'zone: ${order.zoneName}',
        if (order.tableName.isNotEmpty) 'table no: ${order.tableName}',
        if (order.customerName.isNotEmpty) 'name: ${order.customerName}',
        if (order.customerPhone.isNotEmpty) 'mobile: ${order.customerPhone}',
      ],
    ];
    try {
      final built = buildBillReceipt(
        company: company,
        when: _clock(),
        lines: lines,
        details: details,
        presentation: quote.presentation,
        net: quote.net,
        vat: quote.vat,
        total: quote.due,
        paymentLabel: method == PayMethod.card ? 'Card' : 'Cash',
        tendered: tendered,
        change: change,
        reference: reference,
        footer: settings.footer,
        columns: settings.paper.columns,
      );
      final problem = await _sendTo(PrinterRole.counter, built.bytes);
      toast = problem ?? 'Bill sent to the Counter printer.';
    } catch (_) {
      toast = 'The bill did not print.';
    } finally {
      printerBusy = false;
      _notify();
    }
  }

  Future<void> testPrint([PrinterRole role = PrinterRole.counter]) async {
    if (printerBusy) return;
    printerBusy = true;
    _notify();
    try {
      final built = role == PrinterRole.kitchen ? _kitchenTest() : _billTest();
      final problem = await _sendTo(role, built.bytes);
      toast = problem ?? '${role == PrinterRole.kitchen ? 'Kitchen' : 'Bill'} test sent to the ${role.label} printer.';
    } catch (_) {
      toast = 'The test receipt did not print.';
    } finally {
      printerBusy = false;
      _notify();
    }
  }

  BuiltReceipt _kitchenTest() {
    return buildKitchenTicket(
      number: 'ORD-TEST',
      when: _clock(),
      place: 'Terrace · 4',
      customer: '',
      items: const [
        CartLine(productId: 'sample-1', name: 'Sample dish', sellingPrice: 80, soldBy: SoldBy.piece, pieces: 1),
        CartLine(productId: 'sample-2', name: 'Second dish', sellingPrice: 120, soldBy: SoldBy.piece, pieces: 2),
      ],
      notes: 'No chilli',
      added: false,
      columns: settings.paper.columns,
      title: 'KITCHEN TEST',
    );
  }

  BuiltReceipt _billTest() {
    const cart = [
      CartLine(productId: 'sample-1', name: 'Sample dish', sellingPrice: 80, soldBy: SoldBy.piece, pieces: 1),
      CartLine(productId: 'sample-2', name: 'Second dish', sellingPrice: 120, soldBy: SoldBy.piece, pieces: 2),
    ];
    final quote = quoteCart(cart, company);
    final tendered = 500.0;
    return buildBillReceipt(
      company: company,
      when: _clock(),
      lines: receiptLinesForSale(cart: cart, prices: quote.lines),
      details: const ['zone: Terrace', 'table no: 4', 'name: Sample'],
      presentation: quote.presentation,
      net: quote.net,
      vat: quote.vat,
      total: quote.due,
      paymentLabel: 'Cash',
      tendered: tendered,
      change: roundMoney(tendered - quote.due),
      reference: '',
      footer: settings.footer,
      columns: settings.paper.columns,
      heading: 'BILL TEST',
    );
  }

  Future<void> saveTillPrinter(TillPrinter printer) async {
    settings = settings.withPrinter(printer);
    await settingsStore.save(settings);
    await refreshPrinter();
  }

  Future<void> removeTillPrinter(PrinterRole role) async {
    settings = settings.withoutPrinter(role);
    await settingsStore.save(settings);
    await refreshPrinter();
  }

  List<int> _bytesForCompleted(CompletedSale sale) {
    final built = buildSaleReceipt(
      company: company,
      number: sale.number,
      when: sale.createdAt,
      lines: sale.lines,
      presentation: sale.presentation,
      net: sale.net,
      vat: sale.vat,
      total: sale.due,
      paymentLabel: sale.method == PayMethod.card ? 'Card' : 'Cash',
      tendered: sale.tendered,
      change: sale.change,
      reference: sale.reference,
      notes: sale.notes,
      footer: settings.footer,
      columns: settings.paper.columns,
    );
    return built.bytes;
  }

  void updateSettings(PosSettings next) {
    settings = next;
    _persist();
    _notify();
  }

  Future<void> choosePrinter(NamedDevice device) async {
    settings = settings.copyWith(
      printerName: device.name,
      printerAddress: device.address,
      usbVendorId: device.vendorId,
      usbProductId: device.productId,
    );
    await settingsStore.save(settings);
    await refreshPrinter();
  }

  Future<List<NamedDevice>> findBluetooth() => printer.bluetoothDevices();

  Future<List<NamedDevice>> findUsb() => printer.usbDevices();

  @override
  void dispose() {
    _disposed = true;
    _stopKitchenWatch();
    super.dispose();
  }
}
