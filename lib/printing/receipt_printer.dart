import '../domain/settings.dart';

abstract class ReceiptPrinter {
  Future<bool> probe(PosSettings settings);
  Future<void> send(PosSettings settings, List<int> bytes);
  Future<List<NamedDevice>> bluetoothDevices();
  Future<List<NamedDevice>> usbDevices();
}
