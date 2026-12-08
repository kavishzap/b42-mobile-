import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/settings.dart';

class SettingsStore {
  static const stayKey = 'stay_signed_in';
  static const emailKey = 'saved_email';
  static const themeKey = 'theme';
  static const printerKindKey = 'printer_kind';
  static const printerNameKey = 'printer_name';
  static const printerAddressKey = 'printer_address';
  static const printerPortKey = 'printer_port';
  static const usbVendorKey = 'usb_vendor_id';
  static const usbProductKey = 'usb_product_id';
  static const paperKey = 'paper_width';
  static const footerKey = 'footer';
  static const autoPrintKey = 'auto_print';
  static const drawerOnCashKey = 'open_drawer_on_cash';
  static const drawerPinKey = 'drawer_pin';
  static const scannerKey = 'scanner_enabled';
  static const lateBeepKey = 'late_beep';
  static const unknownBarcodeKey = 'last_unknown_barcode';
  static const printersKey = 'printers';

  Future<PosSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    return PosSettings(
      staySignedIn: prefs.getBool(stayKey) ?? true,
      savedEmail: prefs.getString(emailKey) ?? '',
      theme: _theme(prefs.getString(themeKey)),
      printerKind: _kind(prefs.getString(printerKindKey)),
      printerName: prefs.getString(printerNameKey) ?? '',
      printerAddress: prefs.getString(printerAddressKey) ?? '',
      printerPort: prefs.getInt(printerPortKey) ?? 9100,
      usbVendorId: prefs.getString(usbVendorKey) ?? '',
      usbProductId: prefs.getString(usbProductKey) ?? '',
      paper: prefs.getInt(paperKey) == 44 ? PaperWidth.mm44 : PaperWidth.mm80,
      footer: prefs.getString(footerKey) ?? '',
      autoPrint: prefs.getBool(autoPrintKey) ?? true,
      openDrawerOnCash: prefs.getBool(drawerOnCashKey) ?? true,
      drawerPin: prefs.getInt(drawerPinKey) == 5 ? 5 : 2,
      scannerEnabled: prefs.getBool(scannerKey) ?? true,
      lateBeep: prefs.getBool(lateBeepKey) ?? true,
      lastUnknownBarcode: prefs.getString(unknownBarcodeKey) ?? '',
      printers: _printers(prefs.getString(printersKey)),
    );
  }

  Future<void> save(PosSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(stayKey, settings.staySignedIn);
    await prefs.setString(emailKey, settings.savedEmail);
    await prefs.setString(themeKey, settings.theme.name);
    await prefs.setString(printerKindKey, settings.printerKind.name);
    await prefs.setString(printerNameKey, settings.printerName);
    await prefs.setString(printerAddressKey, settings.printerAddress);
    await prefs.setInt(printerPortKey, settings.printerPort == 0 ? 9100 : settings.printerPort);
    await prefs.setString(usbVendorKey, settings.usbVendorId);
    await prefs.setString(usbProductKey, settings.usbProductId);
    await prefs.setInt(paperKey, settings.paper.millimeters);
    await prefs.setString(footerKey, settings.footer);
    await prefs.setBool(autoPrintKey, settings.autoPrint);
    await prefs.setBool(drawerOnCashKey, settings.openDrawerOnCash);
    await prefs.setInt(drawerPinKey, settings.drawerPin == 5 ? 5 : 2);
    await prefs.setBool(scannerKey, settings.scannerEnabled);
    await prefs.setBool(lateBeepKey, settings.lateBeep);
    await prefs.setString(unknownBarcodeKey, settings.lastUnknownBarcode);
    await prefs.setString(printersKey, jsonEncode([for (final printer in settings.printers) printer.toJson()]));
  }

  List<TillPrinter> _printers(String? raw) {
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final printers = <TillPrinter>[];
      for (final item in decoded) {
        final printer = TillPrinter.fromJson(item);
        if (printer == null) continue;
        if (printers.any((current) => current.role == printer.role)) continue;
        printers.add(printer);
        if (printers.length == 2) break;
      }
      return printers;
    } catch (_) {
      return const [];
    }
  }

  PosThemeChoice _theme(String? value) {
    return PosThemeChoice.values.where((choice) => choice.name == value).firstOrNull ?? PosThemeChoice.light;
  }

  PrinterKind _kind(String? value) {
    return PrinterKind.values.where((kind) => kind.name == value).firstOrNull ?? PrinterKind.bluetooth;
  }
}
