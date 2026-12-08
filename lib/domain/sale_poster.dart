class SaleException implements Exception {
  const SaleException(this.message);
  final String message;
  @override
  String toString() => message;
}

class SaleLineDraft {
  const SaleLineDraft({
    required this.productId,
    required this.description,
    required this.quantity,
    required this.unitPrice,
    required this.vatRate,
  });

  final String productId;
  final String description;
  final double quantity;
  final double unitPrice;
  final double vatRate;
}

class SaleDraft {
  const SaleDraft({
    required this.customerName,
    required this.invoiceDate,
    required this.createdAt,
    required this.method,
    required this.reference,
    required this.paidAmount,
    required this.lines,
    this.notes = '',
  });

  final String customerName;
  final String invoiceDate;
  final DateTime createdAt;
  final String method;
  final String reference;
  final double paidAmount;
  final List<SaleLineDraft> lines;
  final String notes;
}

class PostedSale {
  const PostedSale({required this.id, required this.number});
  final String id;
  final String number;
}

abstract class SaleGateway {
  Future<String> nextInvoiceNumber();
  Future<void> insertInvoice(Map<String, dynamic> row);
  Future<void> insertLines(List<Map<String, dynamic>> rows);
  Future<void> insertPayment(Map<String, dynamic> row);
}

bool isDuplicateWrite(Object error) {
  final text = error.toString().toLowerCase();
  return text.contains('23505') || text.contains('duplicate');
}

bool missingProductIdColumn(Object error) {
  final text = error.toString().toLowerCase();
  if (!text.contains('product_id')) return false;
  return text.contains('schema cache') ||
      text.contains('could not find') ||
      text.contains('42703') ||
      text.contains('pgrst204') ||
      text.contains('does not exist');
}

/// Reserves one INV- number and reuses it until the invoice, lines, and payment exist.
class SalePoster {
  String? reservedNumber;
  String? reservedId;
  bool invoiceInserted = false;
  bool linesInserted = false;
  bool omitProductId = false;
  String? paymentId;
  List<String>? lineIds;

  void reset() {
    reservedNumber = null;
    reservedId = null;
    invoiceInserted = false;
    linesInserted = false;
    omitProductId = false;
    paymentId = null;
    lineIds = null;
  }

  Future<PostedSale> post({
    required SaleGateway gateway,
    required SaleDraft draft,
    required String Function() newId,
  }) async {
    if (reservedNumber == null) {
      final number = (await gateway.nextInvoiceNumber()).trim();
      if (!number.startsWith('INV-')) {
        throw const SaleException('The invoice number was not reserved.');
      }
      reservedNumber = number;
    }
    reservedId ??= newId();
    final now = draft.createdAt.toUtc().toIso8601String();

    if (!invoiceInserted) {
      try {
        await gateway.insertInvoice({
          'id': reservedId,
          'number': reservedNumber,
          'source': 'sale',
          'customer_id': null,
          'customer_name': draft.customerName,
          'customer_phone': '',
          'bill_to': '',
          'invoice_date': draft.invoiceDate,
          'due_date': draft.invoiceDate,
          'status': 'paid',
          'notes': draft.notes.trim(),
          'journal_entry_id': null,
          'created_at': now,
          'updated_at': now,
        });
        invoiceInserted = true;
      } catch (error) {
        if (!isDuplicateWrite(error)) rethrow;
        invoiceInserted = true;
      }
    }

    if (!linesInserted || lineIds == null || lineIds!.length != draft.lines.length) {
      if (!linesInserted) {
        lineIds = [for (final _ in draft.lines) newId()];
      }
    }

    if (!linesInserted) {
      Future<void> writeLines(bool includeProduct) {
        final rows = <Map<String, dynamic>>[];
        for (var i = 0; i < draft.lines.length; i++) {
          final line = draft.lines[i];
          final row = <String, dynamic>{
            'id': lineIds![i],
            'invoice_id': reservedId,
            'description': line.description,
            'menu_item_id': line.productId,
            'quantity': line.quantity,
            'unit_price': line.unitPrice,
            'vat_rate': line.vatRate,
          };
          if (includeProduct) row['product_id'] = null;
          rows.add(row);
        }
        return gateway.insertLines(rows);
      }

      try {
        await writeLines(!omitProductId);
        linesInserted = true;
      } catch (error) {
        if (!omitProductId && missingProductIdColumn(error)) {
          omitProductId = true;
          await writeLines(false);
          linesInserted = true;
        } else {
          rethrow;
        }
      }
    }

    paymentId ??= newId();
    try {
      await gateway.insertPayment({
        'id': paymentId,
        'invoice_id': reservedId,
        'paid_on': draft.invoiceDate,
        'amount': draft.paidAmount,
        'method': draft.method,
        'reference': draft.reference,
        'journal_entry_id': null,
      });
    } catch (error) {
      if (!isDuplicateWrite(error)) rethrow;
    }

    return PostedSale(id: reservedId!, number: reservedNumber!);
  }
}
