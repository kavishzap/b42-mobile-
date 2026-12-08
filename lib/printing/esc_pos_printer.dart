import 'dart:io';

import 'package:flutter_pos_printer_platform_image_3/flutter_pos_printer_platform_image_3.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';

import '../domain/settings.dart';
import 'receipt_printer.dart';

class PrinterException implements Exception {
  const PrinterException(this.message);
  final String message;
  @override
  String toString() => message;
}

class EscPosPrinter implements ReceiptPrinter {
  String? _bluetoothMac;
  String? _usbKey;

  @override
  Future<bool> probe(PosSettings settings) async {
    try {
      switch (settings.printerKind) {
        case PrinterKind.bluetooth:
          return _probeBluetooth(settings);
        case PrinterKind.usb:
          return _probeUsb(settings);
        case PrinterKind.network:
          return _probeNetwork(settings);
      }
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> send(PosSettings settings, List<int> bytes) async {
    if (bytes.isEmpty) return;
    switch (settings.printerKind) {
      case PrinterKind.bluetooth:
        await _sendBluetooth(settings, bytes);
      case PrinterKind.usb:
        await _sendUsb(settings, bytes);
      case PrinterKind.network:
        await _sendNetwork(settings, bytes);
    }
  }

  @override
  Future<List<NamedDevice>> bluetoothDevices() async {
    final granted = await PrintBluetoothThermal.isPermissionBluetoothGranted;
    if (!granted) {
      throw const PrinterException('Allow Bluetooth so the till can reach the printer.');
    }
    final paired = await PrintBluetoothThermal.pairedBluetooths;
    return [
      for (final device in paired)
        NamedDevice(name: device.name, address: device.macAdress),
    ];
  }

  @override
  Future<List<NamedDevice>> usbDevices() async {
    final found = <NamedDevice>[];
    await PrinterManager.instance.discovery(type: PrinterType.usb).forEach((device) {
      found.add(
        NamedDevice(
          name: device.name,
          address: '',
          vendorId: device.vendorId ?? '',
          productId: device.productId ?? '',
        ),
      );
    });
    return found;
  }

  Future<bool> _probeBluetooth(PosSettings settings) async {
    final mac = settings.printerAddress.trim();
    if (mac.isEmpty) return false;
    final wanted = mac.toLowerCase();
    final already = _bluetoothMac == wanted && await PrintBluetoothThermal.connectionStatus;
    if (already) return true;
    if (await PrintBluetoothThermal.connectionStatus) {
      await PrintBluetoothThermal.disconnect;
      _bluetoothMac = null;
      await Future<void>.delayed(const Duration(milliseconds: 400));
    }
    final connected = await PrintBluetoothThermal.connect(macPrinterAddress: mac);
    _bluetoothMac = connected ? wanted : null;
    return connected;
  }

  Future<void> _sendBluetooth(PosSettings settings, List<int> bytes) async {
    final connected = await _probeBluetooth(settings);
    if (!connected) throw const PrinterException('The Bluetooth printer is not connected.');
    final wrote = await PrintBluetoothThermal.writeBytes(bytes);
    if (!wrote) throw const PrinterException('The printer did not accept the ticket.');
  }

  Future<bool> _probeUsb(PosSettings settings) async {
    if (settings.usbVendorId.trim().isEmpty || settings.usbProductId.trim().isEmpty) return false;
    final key = '${settings.usbVendorId.trim()}:${settings.usbProductId.trim()}';
    if (_usbKey != null && _usbKey != key) {
      await PrinterManager.instance.disconnect(type: PrinterType.usb);
      _usbKey = null;
    }
    final connected = await PrinterManager.instance.connect(
      type: PrinterType.usb,
      model: UsbPrinterInput(
        name: settings.printerName,
        vendorId: settings.usbVendorId,
        productId: settings.usbProductId,
      ),
    );
    if (connected) _usbKey = key;
    return connected;
  }

  Future<void> _sendUsb(PosSettings settings, List<int> bytes) async {
    final connected = await _probeUsb(settings);
    if (!connected) throw const PrinterException('The USB printer is not connected.');
    final wrote = await PrinterManager.instance.send(type: PrinterType.usb, bytes: bytes);
    if (!wrote) throw const PrinterException('The printer did not accept the ticket.');
  }

  Future<bool> _probeNetwork(PosSettings settings) async {
    final host = settings.printerAddress.trim();
    if (host.isEmpty) return false;
    final port = settings.printerPort == 0 ? 9100 : settings.printerPort;
    try {
      final socket = await Socket.connect(host, port, timeout: const Duration(seconds: 4));
      await socket.close();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _sendNetwork(PosSettings settings, List<int> bytes) async {
    final host = settings.printerAddress.trim();
    if (host.isEmpty) throw const PrinterException('Enter the printer IP address.');
    final port = settings.printerPort == 0 ? 9100 : settings.printerPort;
    final socket = await Socket.connect(host, port, timeout: const Duration(seconds: 5));
    try {
      socket.add(bytes);
      await socket.flush();
      await Future<void>.delayed(const Duration(milliseconds: 250));
    } finally {
      await socket.close();
    }
  }
}
