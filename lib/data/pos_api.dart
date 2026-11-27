import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/pricing.dart';
import '../domain/sale_poster.dart';
import '../printing/logo_raster.dart';

class SessionSnapshot {
  const SessionSnapshot({required this.userId, required this.email});
  final String userId;
  final String email;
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
}

class DashboardData {
  const DashboardData({required this.count, required this.total, required this.recent});
  final int count;
  final double total;
  final List<PastSale> recent;
}

abstract class PosApi implements SaleGateway {
  SessionSnapshot? currentSession();
  Future<SessionSnapshot> signIn(String email, String password);
  Future<void> signOut();
  Future<bool> profileExists(String userId);
  Future<CompanyInfo> fetchCompany();
  Future<List<Product>> fetchProducts();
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

  @override
  Future<bool> profileExists(String userId) async {
    final row = await client.from('profiles').select('id').eq('id', userId).maybeSingle();
    return row != null;
  }

  @override
  Future<CompanyInfo> fetchCompany() async {
    final row = await client.from('company').select().limit(1).maybeSingle();
    if (row == null) return CompanyInfo.empty;
    return CompanyInfo(
      name: _text(row['name']),
      address: _text(row['address']),
      city: _text(row['city']),
      phone: _text(row['phone']),
      vatRegistered: row['vat_registered'] == true,
      vatPricing: row['vat_pricing'] == 'inclusive' ? VatPricing.inclusive : VatPricing.exclusive,
      vatNumber: _text(row['vat_number']),
      brn: _text(row['brn']),
      logoBytes: logoRaster(_text(row['logo'])),
    );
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
    final todayRows = await client
        .from('invoices')
        .select('id, invoice_lines(quantity, unit_price, vat_rate)')
        .eq('source', 'sale')
        .eq('invoice_date', today)
        .inFilter('status', ['paid', 'issued']);
    final todaySales = [for (final row in todayRows as List<dynamic>) _sale(row)];
    final recentRows = await client
        .from('invoices')
        .select(
          'id, number, status, created_at, customer_name, invoice_lines(description, quantity, unit_price, vat_rate), invoice_payments(amount, method, reference)',
        )
        .eq('source', 'sale')
        .neq('status', 'void')
        .order('created_at', ascending: false)
        .limit(8);
    final recent = [
      for (final row in recentRows as List<dynamic>)
        if (_text(row['number']).startsWith('INV-')) _sale(row),
    ];
    return DashboardData(
      count: todaySales.length,
      total: roundMoney(todaySales.fold<double>(0, (sum, sale) => sum + sale.total)),
      recent: recent,
    );
  }

  @override
  Future<List<PastSale>> fetchTodaySales(String today) async {
    final rows = await client
        .from('invoices')
        .select(
          'id, number, status, created_at, customer_name, invoice_lines(description, quantity, unit_price, vat_rate), invoice_payments(amount, method, reference)',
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

double _number(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? 0;
  return 0;
}
