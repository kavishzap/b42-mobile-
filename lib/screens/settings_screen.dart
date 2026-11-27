import 'package:flutter/material.dart';

import '../domain/pricing.dart';
import '../domain/settings.dart';
import '../state/pos_controller.dart';
import '../theme/pos_theme.dart';
import '../widgets/pos_card.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.controller});

  final PosController controller;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _footer;
  late final TextEditingController _address;
  late final TextEditingController _port;
  List<NamedDevice> _devices = [];
  String? _deviceError;
  bool _finding = false;

  PosController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _footer = TextEditingController(text: controller.settings.footer);
    _address = TextEditingController(text: controller.settings.printerAddress);
    _port = TextEditingController(text: '${controller.settings.printerPort == 0 ? 9100 : controller.settings.printerPort}');
  }

  @override
  void dispose() {
    _footer.dispose();
    _address.dispose();
    _port.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = colorsOf(context);
    final settings = controller.settings;
    final company = controller.company;
    final appearance = _section(colors, 'Appearance', [
          SegmentedButton<PosThemeChoice>(
            segments: const [
              ButtonSegment(value: PosThemeChoice.light, label: Text('Light')),
              ButtonSegment(value: PosThemeChoice.dark, label: Text('Dark')),
              ButtonSegment(value: PosThemeChoice.black, label: Text('Black')),
            ],
            selected: {settings.theme},
            onSelectionChanged: (value) => controller.updateSettings(settings.copyWith(theme: value.first)),
          ),
        ]);
    final printer = _section(colors, 'Printer', [
          Text('The cash drawer is plugged into the printer.', style: TextStyle(color: colors.muted)),
          const SizedBox(height: 12),
          SegmentedButton<PrinterKind>(
            segments: const [
              ButtonSegment(value: PrinterKind.bluetooth, label: Text('Bluetooth')),
              ButtonSegment(value: PrinterKind.usb, label: Text('USB')),
              ButtonSegment(value: PrinterKind.network, label: Text('Network')),
            ],
            selected: {settings.printerKind},
            onSelectionChanged: (value) {
              controller.updateSettings(settings.copyWith(printerKind: value.first));
              setState(() => _devices = []);
            },
          ),
          const SizedBox(height: 12),
          if (settings.printerKind == PrinterKind.network) ...[
            TextField(
              controller: _address,
              decoration: const InputDecoration(labelText: 'IP address'),
              keyboardType: TextInputType.text,
              autocorrect: false,
              onChanged: (value) => controller.updateSettings(controller.settings.copyWith(printerAddress: value.trim())),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _port,
              decoration: const InputDecoration(labelText: 'Port'),
              keyboardType: TextInputType.number,
              onChanged: (value) {
                final port = int.tryParse(value.trim());
                controller.updateSettings(controller.settings.copyWith(printerPort: port == null || port <= 0 ? 9100 : port));
              },
            ),
          ] else
            OutlinedButton(onPressed: _finding ? null : _find, child: Text(_finding ? 'Looking…' : 'Find printers')),
          if (_deviceError != null) ...[
            const SizedBox(height: 8),
            Text(_deviceError!, style: const TextStyle(color: Color(0xffdc2626))),
          ],
          for (final device in _devices)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(device.name.isEmpty ? device.address : device.name),
              subtitle: Text(device.address.isEmpty ? '${device.vendorId}:${device.productId}' : device.address),
              onTap: () => controller.choosePrinter(device),
            ),
          if (settings.printerName.isNotEmpty || settings.printerAddress.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Saved: ${settings.printerName.isEmpty ? settings.printerAddress : settings.printerName}',
                style: TextStyle(color: colors.muted),
              ),
            ),
          const SizedBox(height: 8),
          Text(controller.printerConnected ? 'Connected' : 'Not connected', style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          Text('Paper width', style: TextStyle(color: colors.muted)),
          const SizedBox(height: 8),
          SegmentedButton<PaperWidth>(
            segments: const [
              ButtonSegment(value: PaperWidth.mm80, label: Text('80 mm')),
              ButtonSegment(value: PaperWidth.mm44, label: Text('44 mm')),
            ],
            selected: {settings.paper},
            onSelectionChanged: (value) => controller.updateSettings(controller.settings.copyWith(paper: value.first)),
          ),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: controller.printerBusy ? null : controller.testPrint, child: const Text('Test print')),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: controller.printerBusy ? null : _confirmDrawer, child: const Text('Test drawer')),
          const SizedBox(height: 12),
          TextField(
            controller: _footer,
            minLines: 2,
            maxLines: 4,
            decoration: const InputDecoration(labelText: 'Footer text'),
            onChanged: (value) => controller.updateSettings(controller.settings.copyWith(footer: value)),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Auto-print after a charged sale'),
            value: settings.autoPrint,
            onChanged: (value) => controller.updateSettings(controller.settings.copyWith(autoPrint: value)),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Open drawer on cash sale'),
            value: settings.openDrawerOnCash,
            onChanged: (value) => controller.updateSettings(controller.settings.copyWith(openDrawerOnCash: value)),
          ),
          const SizedBox(height: 8),
          Text('Drawer pin', style: TextStyle(color: colors.muted)),
          const SizedBox(height: 8),
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 2, label: Text('Pin 2')),
              ButtonSegment(value: 5, label: Text('Pin 5')),
            ],
            selected: {settings.drawerPin == 5 ? 5 : 2},
            onSelectionChanged: (value) => controller.updateSettings(controller.settings.copyWith(drawerPin: value.first)),
          ),
        ]);
    final scanner = _section(colors, 'Barcode scanner', [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Enable scanner'),
            subtitle: Text('The scanner types the barcode and ends with Enter.', style: TextStyle(color: colors.muted)),
            value: settings.scannerEnabled,
            onChanged: (value) => controller.updateSettings(controller.settings.copyWith(scannerEnabled: value)),
          ),
        ]);
    final shop = _section(colors, 'Shop', [
          _fact(colors, 'Company', company.displayName),
          _fact(colors, 'VAT registered', company.vatRegistered ? 'Yes' : 'No'),
          _fact(colors, 'VAT pricing', company.vatPricing == VatPricing.inclusive ? 'VAT inclusive' : 'VAT exclusive'),
        ]);
    final signOut = Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: OutlinedButton(onPressed: controller.signOut, child: const Text('Sign out')),
    );
    final wide = MediaQuery.sizeOf(context).width >= 900;
    if (!wide) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [appearance, printer, scanner, shop, signOut],
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: ListView(padding: const EdgeInsets.only(bottom: 16), children: [printer])),
          const SizedBox(width: 16),
          Expanded(child: ListView(padding: const EdgeInsets.only(bottom: 16), children: [appearance, scanner, shop, signOut])),
        ],
      ),
    );
  }

  Widget _section(PosColors colors, String title, List<Widget> children) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: PosCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _fact(PosColors colors, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(child: Text(label, style: TextStyle(color: colors.muted))),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Future<void> _find() async {
    setState(() {
      _finding = true;
      _deviceError = null;
    });
    try {
      final devices = controller.settings.printerKind == PrinterKind.usb ? await controller.findUsb() : await controller.findBluetooth();
      if (!mounted) return;
      setState(() => _devices = devices);
    } catch (error) {
      if (!mounted) return;
      setState(() => _deviceError = error.toString().replaceFirst('PrinterException: ', ''));
    } finally {
      if (mounted) setState(() => _finding = false);
    }
  }

  Future<void> _confirmDrawer() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Test the cash drawer?'),
        content: const Text('This opens the drawer and does not print a receipt.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Open drawer')),
        ],
      ),
    );
    if (yes == true) await controller.testDrawer();
  }
}
