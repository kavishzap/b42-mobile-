enum PosThemeChoice { light, dark, black }

enum PrinterKind { bluetooth, usb, network }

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
    required this.lastUnknownBarcode,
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
  final String lastUnknownBarcode;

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
    String? lastUnknownBarcode,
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
      lastUnknownBarcode: lastUnknownBarcode ?? this.lastUnknownBarcode,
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
