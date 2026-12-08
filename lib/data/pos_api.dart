import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/pricing.dart';
import '../domain/sale_poster.dart';
import '../printing/logo_raster.dart';

class SessionSnapshot {
  const SessionSnapshot({required this.userId, required this.email});
  final String userId;
  final String email;
}

class EmployeeAccess {
  const EmployeeAccess.allowed({required this.id, required this.name, required this.email})
      : allowed = true,
        badPassword = false;

  const EmployeeAccess.denied({this.badPassword = false})
      : allowed = false,
        id = '',
        name = '',
        email = '';

  final bool allowed;
  final bool badPassword;
  final String id;
  final String name;
  final String email;
}

/// An auth user may use the till only as an active employee.
/// A stored portal password must match the one just typed. An empty portal
/// password means the auth password is the credential.
EmployeeAccess assessEmployee(
  Map? row, {
  required String authUserId,
  String? password,
  DateTime? today,
}) {
  if (row == null) return const EmployeeAccess.denied();
  final linkedUserId = _text(row['user_id']);
  if (linkedUserId.isNotEmpty && linkedUserId != authUserId) return const EmployeeAccess.denied();
  if (row['is_active'] != true) return const EmployeeAccess.denied();
  if (!_stillEmployed(row['end_date'], today ?? DateTime.now())) return const EmployeeAccess.denied();
  final portalPassword = _text(row['portal_password']);
  if (password != null && portalPassword.isNotEmpty && portalPassword != password) {
    return const EmployeeAccess.denied(badPassword: true);
  }
  final name = '${_text(row['first_name'])} ${_text(row['last_name'])}'.trim();
  return EmployeeAccess.allowed(id: _text(row['id']), name: name, email: _text(row['email']).trim());
}

bool _stillEmployed(Object? endDate, DateTime today) {
  final raw = _text(endDate).trim();
  if (raw.isEmpty) return true;
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) return true;
  final end = DateTime(parsed.year, parsed.month, parsed.day);
  final day = DateTime(today.year, today.month, today.day);
  return !end.isBefore(day);
}

class AuthFailure implements Exception {
  const AuthFailure({required this.invalidCredentials, required this.message});
  final bool invalidCredentials;
  final String message;
}

class PastSale {
  const PastSale({
    required this.id,
    required this.number,
    required this.createdAt,
    required this.customerName,
    required this.status,
    required this.lines,
    required this.method,
    required this.reference,
    required this.paid,
    required this.total,
    this.notes = '',
  });

  final String id;
  final String number;
  final DateTime createdAt;
  final String customerName;
  final String status;
  final List<StoredLine> lines;
  final String method;
  final String reference;
  final double paid;
  final double total;
  final String notes;
}

class DiningZone {
  const DiningZone({required this.id, required this.name, required this.description});

  final String id;
  final String name;
  final String description;
}

class DiningTable {
  const DiningTable({required this.id, required this.name, required this.zoneId, required this.capacity});

  final String id;
  final String name;
  final String zoneId;
  final int capacity;
}

class DiningFloor {
  const DiningFloor({required this.zones, required this.tables, required this.openTableIds});

  final List<DiningZone> zones;
  final List<DiningTable> tables;
  final Set<String> openTableIds;
}

class TableOrderLine {
  const TableOrderLine({
    required this.id,
    required this.menuItemId,
    required this.categoryId,
    required this.name,
    required this.quantity,
    required this.unitPrice,
  });

  final String id;
  final String menuItemId;
  final String categoryId;
  final String name;
  final double quantity;
  final double unitPrice;
}

class TableOrderDraft {
  const TableOrderDraft({
    required this.id,
    required this.orderNumber,
    required this.zoneId,
    required this.tableId,
    required this.notes,
    required this.customerName,
    required this.customerPhone,
    required this.employeeId,
    required this.lines,
  });

  final String id;
  final String orderNumber;
  final String zoneId;
  final String tableId;
  final String notes;
  final String customerName;
  final String customerPhone;
  final String employeeId;
  final List<TableOrderLine> lines;
}

class PlacedOrder {
  const PlacedOrder({required this.id, required this.number, required this.addedToOpenOrder});

  final String id;
  final String number;
  final bool addedToOpenOrder;
}

String orderDateKey(DateTime when) {
  final local = when.toLocal();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${local.year}${two(local.month)}${two(local.day)}';
}

/// ORD-YYYYMMDD-N, where N is how many orders already exist today, plus one.
String orderNumberFor(DateTime when, int sequence) {
  final count = sequence < 1 ? 1 : sequence;
  return 'ORD-${orderDateKey(when)}-$count';
}

String nextDailyOrderNumber(String current) {
  final mark = current.lastIndexOf('-');
  if (mark <= 0) return current;
  final sequence = int.tryParse(current.substring(mark + 1));
  if (sequence == null) return current;
  return '${current.substring(0, mark + 1)}${sequence + 1}';
}

const orderStatuses = ['open', 'preparing', 'completed', 'cancelled'];

/// Older rows may still say served. The kitchen treats that as completed.
String kitchenStatus(String status) => status == 'served' ? 'completed' : status;

String orderStatusLabel(String status) {
  switch (kitchenStatus(status)) {
    case 'open':
      return 'Open';
    case 'preparing':
      return 'Preparing';
    case 'completed':
      return 'Completed';
    case 'cancelled':
      return 'Cancelled';
    default:
      return status;
  }
}

class ServiceOrderItem {
  const ServiceOrderItem({required this.name, required this.quantity, required this.unitPrice, this.prepMinutes});

  final String name;
  final double quantity;
  final double unitPrice;
  final int? prepMinutes;
}

class ServiceOrder {
  const ServiceOrder({
    required this.id,
    required this.number,
    required this.status,
    required this.notes,
    required this.createdAt,
    required this.zoneName,
    required this.tableName,
    required this.customerName,
    this.customerPhone = '',
    this.prepMinutes,
    required this.items,
  });

  final String id;
  final String number;
  final String status;
  final String notes;
  final DateTime createdAt;
  final String zoneName;
  final String tableName;
  final String customerName;
  final String customerPhone;
  final int? prepMinutes;
  final List<ServiceOrderItem> items;

  DateTime? get readyAt {
    final minutes = prepMinutes;
    if (minutes == null) return null;
    return createdAt.add(Duration(minutes: minutes));
  }

  bool isLate(DateTime now) {
    if (status != 'open' && status != 'preparing') return false;
    final due = readyAt;
    if (due == null) return false;
    return !now.isBefore(due);
  }

  ServiceOrder copyWith({String? status}) {
    return ServiceOrder(
      id: id,
      number: number,
      status: status ?? this.status,
      notes: notes,
      createdAt: createdAt,
      zoneName: zoneName,
      tableName: tableName,
      customerName: customerName,
      customerPhone: customerPhone,
      prepMinutes: prepMinutes,
      items: items,
    );
  }
}

ServiceOrder serviceOrderFromRow(Map row) {
  final zone = _embedded(row['zones']);
  final table = _embedded(row['restaurant_tables']);
  final rawItems = row['order_items'];
  final items = <ServiceOrderItem>[
    for (final item in rawItems is List ? rawItems : const [])
      if (item is Map)
        ServiceOrderItem(
          name: _text(item['name']).trim(),
          quantity: _number(item['quantity']),
          unitPrice: _number(item['unit_price']),
          prepMinutes: _prepMinutes(_embedded(item['menu_items'])?['preparation_time']),
        ),
  ];
  return ServiceOrder(
    id: _text(row['id']),
    number: _text(row['order_number']),
    status: _text(row['status']),
    notes: _text(row['notes']).trim(),
    createdAt: DateTime.tryParse(_text(row['created_at'])) ?? DateTime.now(),
    zoneName: zone == null ? '' : _text(zone['name']).trim(),
    tableName: table == null ? '' : _text(table['name']).trim(),
    customerName: _text(row['customer_name']).trim(),
    customerPhone: _text(row['customer_phone']).trim(),
    prepMinutes: _maxPrep(items),
    items: items,
  );
}

int? _prepMinutes(Object? value) {
  if (value == null) return null;
  final minutes = _number(value).round();
  if (minutes <= 0) return null;
  return minutes;
}

int? _maxPrep(List<ServiceOrderItem> items) {
  int? longest;
  for (final item in items) {
    final minutes = item.prepMinutes;
    if (minutes == null) continue;
    if (longest == null || minutes > longest) longest = minutes;
  }
  return longest;
}

Map? _embedded(Object? value) {
  if (value is Map) return value;
  if (value is List && value.isNotEmpty && value.first is Map) return value.first as Map;
  return null;
}

class DashboardData {
  const DashboardData({required this.count, required this.total, required this.recent, this.ordersToday = 0});
  final int count;
  final double total;
  final int ordersToday;
  final List<PastSale> recent;
}

abstract class PosApi implements SaleGateway {
  SessionSnapshot? currentSession();
  Future<SessionSnapshot> signIn(String email, String password);
  Future<void> signOut();
  Future<EmployeeAccess> employeeAccess(String userId, String email, {String? password});
  Future<CompanyInfo> fetchCompany();
  Future<List<Product>> fetchProducts();
  Future<List<Product>> fetchMenuItems();
  Future<DiningFloor> fetchDiningFloor();
  Future<PlacedOrder> placeTableOrder(TableOrderDraft draft);
  Future<String> nextOrderNumber(DateTime when);
  Future<List<ServiceOrder>> fetchServiceOrders();

  /// Emits when an order or its dishes change on another device.
  Stream<void> watchServiceOrders();
  Future<List<ServiceOrder>> fetchTodayBillOrders(DateTime when);
  Future<List<ServiceOrder>> searchBillOrders({required String by, required String query});
  Future<void> updateOrderStatus({required String id, required String status});
  Future<void> saveProduct(ProductDraft draft);
  Future<void> deleteProduct(String id);
  Future<DashboardData> fetchDashboard(String today);
  Future<List<PastSale>> fetchTodaySales(String today);
  Future<void> voidInvoice({required String id, required String number});
}

class SupabasePosApi implements PosApi {
  SupabasePosApi(this.client);
  final SupabaseClient client;

  @override
  SessionSnapshot? currentSession() {
    final user = client.auth.currentUser;
    if (user == null) return null;
    return SessionSnapshot(userId: user.id, email: user.email ?? '');
  }

  @override
  Future<SessionSnapshot> signIn(String email, String password) async {
    try {
      final response = await client.auth.signInWithPassword(email: email.trim(), password: password);
      final user = response.user;
      if (user == null) {
        throw const AuthFailure(invalidCredentials: true, message: 'Invalid email or password.');
      }
      return SessionSnapshot(userId: user.id, email: user.email ?? email.trim());
    } on AuthFailure {
      rethrow;
    } on AuthException catch (error) {
      final text = error.message.toLowerCase();
      final invalid = text.contains('invalid') || text.contains('credential') || text.contains('password');
      throw AuthFailure(
        invalidCredentials: invalid,
        message: invalid ? 'Invalid email or password.' : error.message,
      );
    } catch (_) {
      throw const AuthFailure(
        invalidCredentials: false,
        message: 'The till could not reach the shop. Try again.',
      );
    }
  }

  @override
  Future<void> signOut() => client.auth.signOut();

  static const _employeeColumns =
      'id, user_id, email, first_name, last_name, is_active, end_date, portal_password';

  @override
  Future<EmployeeAccess> employeeAccess(String userId, String email, {String? password}) async {
    try {
      final row = await _employeeRow(userId: userId, email: email);
      return assessEmployee(row, authUserId: userId, password: password);
    } on PostgrestException catch (error) {
      final text = '${error.code ?? ''} ${error.message}'.toLowerCase();
      if (error.code == '42501' || text.contains('row-level') || text.contains('permission')) {
        return const EmployeeAccess.denied();
      }
      rethrow;
    }
  }

  Future<Map?> _employeeRow({required String userId, required String email}) async {
    if (userId.isNotEmpty) {
      final byUser = await client.from('employees').select(_employeeColumns).eq('user_id', userId).limit(1);
      if (byUser.isNotEmpty) return byUser.first;
    }
    final trimmed = email.trim();
    if (trimmed.isEmpty) return null;
    final rows = await client.from('employees').select(_employeeColumns).ilike('email', _ilikeExact(trimmed)).limit(5);
    Map? match;
    for (final row in rows) {
      if (_text(row['email']).trim().toLowerCase() != trimmed.toLowerCase()) continue;
      if (match != null) return null;
      match = row;
    }
    return match;
  }

  @override
  Future<CompanyInfo> fetchCompany() async {
    final row = await client
        .from('company')
        .select('name, legal_name, brn, vat_number, tan, address, city, phone, email, website, logo')
        .eq('id', 1)
        .maybeSingle();
    if (row == null) return CompanyInfo.empty;
    return companyFromRow(row);
  }

  @override
  Future<List<Product>> fetchMenuItems() async {
    final rows = await client
        .from('menu_items')
        .select(
          'id, name, name_en, description, price, manufactured_price, is_available, is_featured, category_id, menu_categories(name, display_order, is_active)',
        )
        .eq('is_available', true)
        .order('is_featured', ascending: false)
        .order('name');
    return [
      for (final row in rows) ?productFromMenuRow(row),
    ];
  }

  @override
  Future<DiningFloor> fetchDiningFloor() async {
    final zoneRows = await client.from('zones').select('id, name, description').eq('is_active', true).order('name');
    final tableRows = await client.from('restaurant_tables').select('id, name, zone_id, capacity').eq('is_active', true);
    final openRows = await client.from('orders').select('table_id').eq('status', 'open');
    final zones = [
      for (final row in zoneRows)
        DiningZone(id: _text(row['id']), name: _text(row['name']).trim(), description: _text(row['description']).trim()),
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final tables = [
      for (final row in tableRows)
        DiningTable(
          id: _text(row['id']),
          name: _text(row['name']).trim(),
          zoneId: _text(row['zone_id']),
          capacity: _number(row['capacity']).round(),
        ),
    ]..sort((a, b) => _compareTableNames(a.name, b.name));
    return DiningFloor(
      zones: zones,
      tables: tables,
      openTableIds: {for (final row in openRows) _text(row['table_id'])},
    );
  }

  static const _orderColumns =
      'id, order_number, status, notes, created_at, customer_name, customer_phone, zones(name), restaurant_tables(name), order_items(name, quantity, unit_price, menu_items(preparation_time))';

  @override
  Future<String> nextOrderNumber(DateTime when) async {
    final prefix = 'ORD-${orderDateKey(when)}-';
    final rows = await client.from('orders').select('id').like('order_number', '$prefix%');
    return orderNumberFor(when, (rows as List).length + 1);
  }

  @override
  Stream<void> watchServiceOrders() {
    late StreamController<void> changes;
    final channel = client.channel('kitchen-orders');
    void notify() {
      if (!changes.isClosed) changes.add(null);
    }

    channel
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'orders',
          callback: (_) => notify(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'order_items',
          callback: (_) => notify(),
        );
    changes = StreamController<void>.broadcast(
      onListen: () {
        channel.subscribe();
      },
      onCancel: () {
        client.removeChannel(channel);
      },
    );
    return changes.stream;
  }

  @override
  Future<List<ServiceOrder>> fetchServiceOrders() async {
    final active = await client
        .from('orders')
        .select(_orderColumns)
        .inFilter('status', ['open', 'preparing'])
        .order('created_at', ascending: true)
        .limit(300);
    final rest = await client
        .from('orders')
        .select(_orderColumns)
        .inFilter('status', ['served', 'completed', 'cancelled'])
        .order('created_at', ascending: false)
        .limit(40);
    return [
      for (final row in active) serviceOrderFromRow(row),
      for (final row in rest) serviceOrderFromRow(row),
    ];
  }

  @override
  Future<List<ServiceOrder>> fetchTodayBillOrders(DateTime when) async {
    try {
      final rows = await client
          .from('orders')
          .select(_orderColumns)
          .like('order_number', 'ORD-${orderDateKey(when)}-%')
          .neq('status', 'cancelled')
          .order('created_at', ascending: false)
          .limit(200);
      return [for (final row in rows as List<dynamic>) serviceOrderFromRow(row)];
    } on PostgrestException catch (error) {
      throw SaleException(_orderError(error));
    }
  }

  @override
  Future<List<ServiceOrder>> searchBillOrders({required String by, required String query}) async {
    final needle = query.trim();
    if (needle.isEmpty) return const [];
    final pattern = _ilikeContains(needle);
    try {
      var request = client.from('orders').select(_orderColumns).neq('status', 'cancelled');
      if (by == 'name') {
        request = request.ilike('customer_name', pattern);
      } else if (by == 'phone') {
        request = request.ilike('customer_phone', pattern);
      } else if (by == 'zone') {
        final zones = await client.from('zones').select('id').ilike('name', pattern);
        final ids = [for (final row in zones) _text(row['id'])].where((id) => id.isNotEmpty).toList();
        if (ids.isEmpty) return const [];
        request = request.inFilter('zone_id', ids);
      } else if (by == 'table') {
        final tables = await client.from('restaurant_tables').select('id').ilike('name', pattern);
        final ids = [for (final row in tables) _text(row['id'])].where((id) => id.isNotEmpty).toList();
        if (ids.isEmpty) return const [];
        request = request.inFilter('table_id', ids);
      } else {
        return const [];
      }
      final rows = await request.order('created_at', ascending: false).limit(80);
      return [for (final row in rows) serviceOrderFromRow(row)];
    } on PostgrestException catch (error) {
      throw SaleException(_orderError(error));
    }
  }

  @override
  Future<void> updateOrderStatus({required String id, required String status}) async {
    if (!orderStatuses.contains(status)) throw const SaleException('That status is not available.');
    try {
      await client.from('orders').update({
        'status': status,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', id);
    } on PostgrestException catch (error) {
      throw SaleException(_orderError(error));
    }
  }

  @override
  Future<PlacedOrder> placeTableOrder(TableOrderDraft draft) async {
    if (draft.lines.isEmpty) throw const SaleException('Add a dish first.');
    if (draft.lines.any((line) => line.categoryId.isEmpty || line.quantity <= 0)) {
      throw const SaleException('A dish is missing its category.');
    }
    final existing = await client
        .from('orders')
        .select('id, order_number, notes')
        .eq('table_id', draft.tableId)
        .eq('status', 'open')
        .order('created_at', ascending: false)
        .limit(1);
    if (existing.isNotEmpty) {
      final row = existing.first;
      final id = _text(row['id']);
      final number = _text(row['order_number']);
      await _writeOrderNotes(id, previous: _text(row['notes']), incoming: draft.notes);
      await _writeCustomer(id, name: draft.customerName, phone: draft.customerPhone);
      await _insertOrderItems(id, draft.lines);
      return PlacedOrder(id: id, number: number, addedToOpenOrder: true);
    }
    if (draft.customerName.trim().isEmpty && draft.customerPhone.trim().isEmpty) {
      throw const SaleException('Enter a customer name or mobile number.');
    }
    var number = draft.orderNumber;
    for (var attempt = 0; attempt < 5; attempt++) {
      try {
        final createdBy = draft.employeeId.trim().isEmpty ? null : draft.employeeId.trim();
        await client.from('orders').insert({
          'id': draft.id,
          'order_number': number,
          'table_id': draft.tableId,
          'zone_id': draft.zoneId,
          'status': 'open',
          'notes': draft.notes.trim(),
          'customer_name': draft.customerName.trim(),
          'customer_phone': draft.customerPhone.trim(),
          'created_by': createdBy,
        });
        try {
          await _insertOrderItems(draft.id, draft.lines);
        } catch (error) {
          await client.from('orders').delete().eq('id', draft.id);
          rethrow;
        }
        return PlacedOrder(id: draft.id, number: number, addedToOpenOrder: false);
      } on PostgrestException catch (error) {
        if (error.code == '23505' && attempt < 4) {
          final counted = await nextOrderNumber(DateTime.now());
          number = counted == number ? nextDailyOrderNumber(number) : counted;
          continue;
        }
        throw SaleException(_orderError(error));
      }
    }
    throw const SaleException('The order was not saved. Try again.');
  }

  Future<void> _writeCustomer(String orderId, {required String name, required String phone}) async {
    final nextName = name.trim();
    final nextPhone = phone.trim();
    if (nextName.isEmpty && nextPhone.isEmpty) return;
    await client.from('orders').update({
      if (nextName.isNotEmpty) 'customer_name': nextName,
      if (nextPhone.isNotEmpty) 'customer_phone': nextPhone,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', orderId);
  }

  Future<void> _writeOrderNotes(String orderId, {required String previous, required String incoming}) async {
    final next = incoming.trim();
    if (next.isEmpty) return;
    final prior = previous.trim();
    final notes = prior.isEmpty || prior == next ? next : '$prior\n$next';
    await client.from('orders').update({
      'notes': notes,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', orderId);
  }

  Future<void> _insertOrderItems(String orderId, List<TableOrderLine> lines) async {
    await client.from('order_items').insert([
      for (final line in lines)
        {
          'id': line.id,
          'order_id': orderId,
          'menu_item_id': line.menuItemId,
          'category_id': line.categoryId,
          'name': line.name,
          'quantity': line.quantity,
          'unit_price': line.unitPrice,
        },
    ]);
  }

  @override
  Future<List<Product>> fetchProducts() async {
    final rows = await client.from('products').select('id, name, selling_price, buying_price, sold_by, barcode').order('name');
    return [
      for (final row in rows as List<dynamic>)
        Product(
          id: _text(row['id']),
          name: _text(row['name']),
          sellingPrice: _number(row['selling_price']),
          buyingPrice: _number(row['buying_price']),
          soldBy: row['sold_by'] == 'weight' ? SoldBy.weight : SoldBy.piece,
          barcode: _text(row['barcode']),
        ),
    ];
  }

  @override
  Future<void> saveProduct(ProductDraft draft) async {
    final row = {
      'name': draft.name.trim(),
      'selling_price': draft.sellingPrice,
      'buying_price': draft.buyingPrice,
      'sold_by': draft.soldBy == SoldBy.weight ? 'weight' : 'piece',
      'barcode': draft.barcode.trim().isEmpty ? null : draft.barcode.trim(),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    try {
      if (draft.id == null) {
        await client.from('products').insert(row);
      } else {
        await client.from('products').update(row).eq('id', draft.id!);
      }
    } on PostgrestException catch (error) {
      throw ProductException(_productError(error, deleting: false));
    }
  }

  @override
  Future<void> deleteProduct(String id) async {
    try {
      await client.from('products').delete().eq('id', id);
    } on PostgrestException catch (error) {
      throw ProductException(_productError(error, deleting: true));
    }
  }

  @override
  Future<DashboardData> fetchDashboard(String today) async {
    final orderKey = today.replaceAll('-', '');
    final rows = await client
        .from('orders')
        .select('status, order_items(quantity, unit_price)')
        .like('order_number', 'ORD-$orderKey-%');
    var total = 0.0;
    var orders = 0;
    for (final row in rows as List<dynamic>) {
      if (_text(row['status']) == 'cancelled') continue;
      orders++;
      for (final item in (row['order_items'] as List<dynamic>? ?? const [])) {
        total += roundMoney(_number(item['quantity']) * _number(item['unit_price']));
      }
    }
    return DashboardData(count: orders, total: roundMoney(total), ordersToday: orders, recent: const []);
  }

  @override
  Future<List<PastSale>> fetchTodaySales(String today) async {
    final rows = await client
        .from('invoices')
        .select(
          'id, number, status, notes, created_at, customer_name, invoice_lines(description, quantity, unit_price, vat_rate), invoice_payments(amount, method, reference)',
        )
        .eq('source', 'sale')
        .eq('invoice_date', today)
        .order('created_at', ascending: false);
    return [
      for (final row in rows as List<dynamic>)
        if (_text(row['number']).startsWith('INV-')) _sale(row),
    ];
  }

  PastSale _sale(dynamic row) {
    final lines = <StoredLine>[
      for (final line in (row['invoice_lines'] as List<dynamic>? ?? const []))
        StoredLine(
          productId: line['product_id']?.toString(),
          description: _text(line['description']),
          quantity: _number(line['quantity']),
          unitPrice: _number(line['unit_price']),
          vatRate: _number(line['vat_rate']),
        ),
    ];
    final payments = (row['invoice_payments'] as List<dynamic>? ?? const []);
    final payment = payments.isEmpty ? null : payments.first as Map;
    final created = DateTime.tryParse(_text(row['created_at'])) ?? DateTime.now();
    return PastSale(
      id: _text(row['id']),
      number: _text(row['number']),
      createdAt: created,
      customerName: _text(row['customer_name']),
      status: _text(row['status']),
      lines: lines,
      method: payment == null ? 'cash' : _text(payment['method']),
      reference: payment == null ? '' : _text(payment['reference']),
      paid: payment == null ? 0 : _number(payment['amount']),
      total: storedGross(lines),
      notes: _text(row['notes']).trim(),
    );
  }

  @override
  Future<String> nextInvoiceNumber() async {
    final data = await client.rpc('next_invoice_number');
    if (data is! String) throw const SaleException('The invoice number was not reserved.');
    return data;
  }

  @override
  Future<void> insertInvoice(Map<String, dynamic> row) async {
    await client.from('invoices').insert(row);
  }

  @override
  Future<void> insertLines(List<Map<String, dynamic>> rows) async {
    if (rows.isEmpty) return;
    await client.from('invoice_lines').insert(rows);
  }

  @override
  Future<void> insertPayment(Map<String, dynamic> row) async {
    await client.from('invoice_payments').insert(row);
  }

  @override
  Future<void> voidInvoice({required String id, required String number}) async {
    if (!number.startsWith('INV-')) {
      throw const SaleException('Only a numbered sale can be voided.');
    }
    await client.from('invoices').update({
      'status': 'void',
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', id);
  }
}

class ProductDraft {
  const ProductDraft({
    this.id,
    required this.name,
    required this.sellingPrice,
    required this.buyingPrice,
    required this.soldBy,
    required this.barcode,
  });

  final String? id;
  final String name;
  final double sellingPrice;
  final double buyingPrice;
  final SoldBy soldBy;
  final String barcode;
}

class ProductException implements Exception {
  const ProductException(this.message);
  final String message;
  @override
  String toString() => message;
}

String _productError(PostgrestException error, {required bool deleting}) {
  final text = '${error.code ?? ''} ${error.message}'.toLowerCase();
  if (error.code == '23505' || text.contains('barcode')) return 'A product already uses this barcode.';
  if (error.code == '23503') return 'This product is used on a sale and cannot be deleted.';
  if (error.code == '42501' || text.contains('row-level') || text.contains('permission')) {
    return 'This account cannot change products.';
  }
  return deleting ? 'The product was not deleted.' : 'The product was not saved.';
}

String _text(Object? value) => value?.toString() ?? '';

/// Maps one `menu_items` row onto the till catalog. Unavailable dishes are skipped.
Product? productFromMenuRow(Map row) {
  if (row['is_available'] != true) return null;
  final category = _menuCategory(row['menu_categories']);
  if (category != null && category.$3 == false) return null;
  final name = _text(row['name']).trim();
  final english = _text(row['name_en']).trim();
  final title = name.isNotEmpty ? name : english;
  if (title.isEmpty) return null;
  return Product(
    id: _text(row['id']),
    name: title,
    sellingPrice: _number(row['price']),
    buyingPrice: _number(row['manufactured_price']),
    soldBy: SoldBy.piece,
    barcode: '',
    description: _text(row['description']).trim(),
    alternateName: english.toLowerCase() == title.toLowerCase() ? '' : english,
    categoryId: _text(row['category_id']),
    categoryName: category?.$1 ?? '',
    categoryOrder: category?.$2 ?? 0,
  );
}

/// Name, display order, and whether the category is active.
(String, int, bool)? _menuCategory(Object? value) {
  final row = value is Map
      ? value
      : value is List && value.isNotEmpty && value.first is Map
      ? value.first as Map
      : null;
  if (row == null) return null;
  return (_text(row['name']).trim(), _number(row['display_order']).round(), row['is_active'] != false);
}

String _ilikeExact(String value) => value.replaceAll(r'\', r'\\').replaceAll('%', r'\%').replaceAll('_', r'\_');

String _ilikeContains(String value) {
  final clean = value.replaceAll(r'\', '').replaceAll('%', '').replaceAll('_', '').trim();
  return '%$clean%';
}

CompanyInfo companyFromRow(Map row) {
  final vatNumber = _text(row['vat_number']);
  final pricing = _text(row['vat_pricing']);
  final logo = _text(row['logo']);
  final registered = row['vat_registered'] == true || vatNumber.trim().isNotEmpty;
  final VatPricing vatPricing;
  if (pricing == 'inclusive') {
    vatPricing = VatPricing.inclusive;
  } else if (pricing == 'exclusive') {
    vatPricing = VatPricing.exclusive;
  } else if (registered) {
    vatPricing = VatPricing.inclusive;
  } else {
    vatPricing = VatPricing.exclusive;
  }
  return CompanyInfo(
    name: _text(row['name']),
    legalName: _text(row['legal_name']),
    address: _text(row['address']),
    city: _text(row['city']),
    phone: _text(row['phone']),
    email: _text(row['email']),
    website: _text(row['website']),
    vatRegistered: registered,
    vatPricing: vatPricing,
    vatNumber: vatNumber,
    brn: _text(row['brn']),
    tan: _text(row['tan']),
    logoSource: logo,
    logoBytes: logoRaster(logo),
  );
}

int _compareTableNames(String a, String b) {
  final left = int.tryParse(a);
  final right = int.tryParse(b);
  if (left != null && right != null) return left.compareTo(right);
  return a.toLowerCase().compareTo(b.toLowerCase());
}

String _orderError(PostgrestException error) {
  if (error.code == '23503') return 'That table or dish is no longer available.';
  if (error.code == '23514') return 'The order could not be saved.';
  if (error.code == '42501') return 'This employee cannot place orders.';
  return 'The order was not saved. Try again.';
}

double _number(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? 0;
  return 0;
}
