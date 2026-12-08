enum PosThemeChoice { light, dark, black }

enum PrinterKind { bluetooth, usb, network }

enum PrinterRole {
  counter,
  kitchen;

  String get label => this == PrinterRole.counter ? 'Counter' : 'Kitchen';
}

class TillPrinter {
  const TillPrinter({
    required this.role,
    required this.kind,
    required this.name,
    required this.address,
    required this.port,
    required this.usbVendorId,
    required this.usbProductId,
  });

  final PrinterRole role;
  final PrinterKind kind;
  final String name;
  final String address;
  final int port;
  final String usbVendorId;
  final String usbProductId;

  bool get isReady {
    if (kind == PrinterKind.usb) return usbVendorId.trim().isNotEmpty && usbProductId.trim().isNotEmpty;
    return address.trim().isNotEmpty;
  }

  String get deviceLabel {
    if (name.trim().isNotEmpty) return name.trim();
    if (address.trim().isNotEmpty) return address.trim();
    if (usbVendorId.trim().isNotEmpty) return '$usbVendorId:$usbProductId';
    return 'Not set';
  }

  Map<String, Object> toJson() {
    return {
      'role': role.name,
      'kind': kind.name,
      'name': name,
      'address': address,
      'port': port == 0 ? 9100 : port,
      'usb_vendor_id': usbVendorId,
      'usb_product_id': usbProductId,
    };
  }

  static TillPrinter? fromJson(Object? value) {
    if (value is! Map) return null;
    final role = PrinterRole.values.where((item) => item.name == value['role']).firstOrNull;
    final kind = PrinterKind.values.where((item) => item.name == value['kind']).firstOrNull;
    if (role == null || kind == null) return null;
    final port = value['port'];
    return TillPrinter(
      role: role,
      kind: kind,
      name: value['name'] is String ? value['name'] as String : '',
      address: value['address'] is String ? value['address'] as String : '',
      port: port is int && port > 0 ? port : 9100,
      usbVendorId: value['usb_vendor_id'] is String ? value['usb_vendor_id'] as String : '',
      usbProductId: value['usb_product_id'] is String ? value['usb_product_id'] as String : '',
    );
  }
}

enum PaperWidth {
  mm80,
  mm44;

  int get columns => this == PaperWidth.mm44 ? 24 : 48;
  int get millimeters => this == PaperWidth.mm44 ? 44 : 80;
  String get label => '$millimeters mm';
}

class PosSettings {
  const PosSettings({
    required this.staySignedIn,
    required this.savedEmail,
    required this.theme,
    required this.printerKind,
    required this.printerName,
    required this.printerAddress,
    required this.printerPort,
    required this.usbVendorId,
    required this.usbProductId,
    required this.paper,
    required this.footer,
    required this.autoPrint,
    required this.openDrawerOnCash,
    required this.drawerPin,
    required this.scannerEnabled,
    required this.lateBeep,
    required this.lastUnknownBarcode,
    this.printers = const [],
  });

  final bool staySignedIn;
  final String savedEmail;
  final PosThemeChoice theme;
  final PrinterKind printerKind;
  final String printerName;
  final String printerAddress;
  final int printerPort;
  final String usbVendorId;
  final String usbProductId;
  final PaperWidth paper;
  final String footer;
  final bool autoPrint;
  final bool openDrawerOnCash;
  final int drawerPin;
  final bool scannerEnabled;
  final bool lateBeep;
  final String lastUnknownBarcode;
  final List<TillPrinter> printers;

  TillPrinter? printerFor(PrinterRole role) {
    for (final printer in printers) {
      if (printer.role == role) return printer;
    }
    return null;
  }

  PosSettings using(TillPrinter printer) {
    return copyWith(
      printerKind: printer.kind,
      printerName: printer.name,
      printerAddress: printer.address,
      printerPort: printer.port == 0 ? 9100 : printer.port,
      usbVendorId: printer.usbVendorId,
      usbProductId: printer.usbProductId,
    );
  }

  PosSettings withPrinter(TillPrinter printer) {
    return copyWith(printers: [for (final current in printers) if (current.role != printer.role) current, printer]);
  }

  PosSettings withoutPrinter(PrinterRole role) {
    return copyWith(printers: [for (final current in printers) if (current.role != role) current]);
  }

  static const defaults = PosSettings(
    staySignedIn: true,
    savedEmail: '',
    theme: PosThemeChoice.light,
    printerKind: PrinterKind.bluetooth,
    printerName: '',
    printerAddress: '',
    printerPort: 9100,
    usbVendorId: '',
    usbProductId: '',
    paper: PaperWidth.mm80,
    footer: '',
    autoPrint: true,
    openDrawerOnCash: true,
    drawerPin: 2,
    scannerEnabled: true,
    lateBeep: true,
    lastUnknownBarcode: '',
  );

  PosSettings copyWith({
    bool? staySignedIn,
    String? savedEmail,
    PosThemeChoice? theme,
    PrinterKind? printerKind,
    String? printerName,
    String? printerAddress,
    int? printerPort,
    String? usbVendorId,
    String? usbProductId,
    PaperWidth? paper,
    String? footer,
    bool? autoPrint,
    bool? openDrawerOnCash,
    int? drawerPin,
    bool? scannerEnabled,
    bool? lateBeep,
    String? lastUnknownBarcode,
    List<TillPrinter>? printers,
  }) {
    return PosSettings(
      staySignedIn: staySignedIn ?? this.staySignedIn,
      savedEmail: savedEmail ?? this.savedEmail,
      theme: theme ?? this.theme,
      printerKind: printerKind ?? this.printerKind,
      printerName: printerName ?? this.printerName,
      printerAddress: printerAddress ?? this.printerAddress,
      printerPort: printerPort ?? this.printerPort,
      usbVendorId: usbVendorId ?? this.usbVendorId,
      usbProductId: usbProductId ?? this.usbProductId,
      paper: paper ?? this.paper,
      footer: footer ?? this.footer,
      autoPrint: autoPrint ?? this.autoPrint,
      openDrawerOnCash: openDrawerOnCash ?? this.openDrawerOnCash,
      drawerPin: drawerPin ?? this.drawerPin,
      scannerEnabled: scannerEnabled ?? this.scannerEnabled,
      lateBeep: lateBeep ?? this.lateBeep,
      lastUnknownBarcode: lastUnknownBarcode ?? this.lastUnknownBarcode,
      printers: printers ?? this.printers,
    );
  }
}

class NamedDevice {
  const NamedDevice({
    required this.name,
    required this.address,
    this.vendorId = '',
    this.productId = '',
  });

  final String name;
  final String address;
  final String vendorId;
  final String productId;
}
