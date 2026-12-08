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
  PrinterRole? _role;
  PrinterKind _kind = PrinterKind.bluetooth;

  PosController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _footer = TextEditingController(text: controller.settings.footer);
    _address = TextEditingController();
    _port = TextEditingController(text: '9100');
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
    final openRoles = [for (final role in PrinterRole.values) if (settings.printerFor(role) == null) role];
    final selectedRole = openRoles.contains(_role) ? _role! : (openRoles.isEmpty ? null : openRoles.first);
    final printer = _section(colors, 'Printers', [
          Text(
            'Add one Counter printer and one Kitchen printer. Orders always print in the kitchen. Bills always print at the counter.',
            style: TextStyle(color: colors.muted),
          ),
          const SizedBox(height: 12),
          for (final saved in settings.printers) ...[
            _savedPrinter(colors, saved),
            const SizedBox(height: 8),
          ],
          if (selectedRole != null) ...[
            DropdownButtonFormField<PrinterRole>(
              key: ValueKey(openRoles.map((role) => role.name).join()),
              initialValue: selectedRole,
              decoration: const InputDecoration(labelText: 'Printer', isDense: true),
              items: [
                for (final role in openRoles) DropdownMenuItem(value: role, child: Text(role.label)),
              ],
              onChanged: (value) => setState(() {
                _role = value;
                _devices = [];
              }),
            ),
            const SizedBox(height: 12),
            SegmentedButton<PrinterKind>(
              segments: const [
                ButtonSegment(value: PrinterKind.bluetooth, label: Text('Bluetooth')),
                ButtonSegment(value: PrinterKind.usb, label: Text('USB')),
                ButtonSegment(value: PrinterKind.network, label: Text('Network')),
              ],
              selected: {_kind},
              onSelectionChanged: (value) => setState(() {
                _kind = value.first;
                _devices = [];
              }),
            ),
            const SizedBox(height: 12),
            if (_kind == PrinterKind.network) ...[
              TextField(
                controller: _address,
                decoration: const InputDecoration(labelText: 'IP address'),
                keyboardType: TextInputType.text,
                autocorrect: false,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _port,
                decoration: const InputDecoration(labelText: 'Port'),
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 12),
              FilledButton(onPressed: () => _addNetwork(selectedRole), child: Text('Add ${selectedRole.label} printer')),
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
                onTap: () => _addDevice(selectedRole, device),
              ),
          ],
          const SizedBox(height: 4),
          Text('The cash drawer uses the Counter printer.', style: TextStyle(color: colors.muted)),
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
    final orders = _section(colors, 'Orders', [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Beep when an order is late'),
            subtitle: Text('Sounds on the Orders screen while a dish is past its prep time.', style: TextStyle(color: colors.muted)),
            value: settings.lateBeep,
            onChanged: (value) => controller.updateSettings(controller.settings.copyWith(lateBeep: value)),
          ),
        ]);
    final shop = _section(colors, 'Shop', [
          if (controller.employeeName.isNotEmpty) _fact(colors, 'Employee', controller.employeeName),
          if (controller.employeeEmail.isNotEmpty) _fact(colors, 'Email', controller.employeeEmail),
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
        children: [appearance, orders, printer, shop, signOut],
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: ListView(padding: const EdgeInsets.only(bottom: 16), children: [printer])),
          const SizedBox(width: 16),
          Expanded(child: ListView(padding: const EdgeInsets.only(bottom: 16), children: [appearance, orders, shop, signOut])),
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

  Widget _savedPrinter(PosColors colors, TillPrinter printer) {
    final connected = printer.role == PrinterRole.kitchen ? controller.kitchenConnected : controller.printerConnected;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(printer.role.label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              Text('${printer.deviceLabel} · ${connected ? 'Connected' : 'Not connected'}', style: TextStyle(color: colors.muted)),
            ],
          ),
        ),
        TextButton(onPressed: controller.printerBusy ? null : () => controller.testPrint(printer.role), child: const Text('Test')),
        TextButton(onPressed: () => _confirmRemove(printer), child: const Text('Remove')),
      ],
    );
  }

  Future<void> _addDevice(PrinterRole role, NamedDevice device) async {
    await controller.saveTillPrinter(
      TillPrinter(
        role: role,
        kind: _kind,
        name: device.name,
        address: device.address,
        port: 9100,
        usbVendorId: device.vendorId,
        usbProductId: device.productId,
      ),
    );
    if (!mounted) return;
    setState(() => _devices = []);
  }

  Future<void> _addNetwork(PrinterRole role) async {
    final address = _address.text.trim();
    if (address.isEmpty) {
      setState(() => _deviceError = 'Enter the printer IP address.');
      return;
    }
    final port = int.tryParse(_port.text.trim());
    await controller.saveTillPrinter(
      TillPrinter(
        role: role,
        kind: PrinterKind.network,
        name: role.label,
        address: address,
        port: port == null || port <= 0 ? 9100 : port,
        usbVendorId: '',
        usbProductId: '',
      ),
    );
    if (!mounted) return;
    _address.clear();
    setState(() => _deviceError = null);
  }

  Future<void> _find() async {
    setState(() {
      _finding = true;
      _deviceError = null;
    });
    try {
      final devices = _kind == PrinterKind.usb ? await controller.findUsb() : await controller.findBluetooth();
      if (!mounted) return;
      setState(() => _devices = devices);
    } catch (error) {
      if (!mounted) return;
      setState(() => _deviceError = error.toString().replaceFirst('PrinterException: ', ''));
    } finally {
      if (mounted) setState(() => _finding = false);
    }
  }

  Future<void> _confirmRemove(TillPrinter printer) async {
    final job = printer.role == PrinterRole.kitchen ? 'orders' : 'bills';
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remove the ${printer.role.label} printer?'),
        content: Text('${printer.deviceLabel} will no longer print $job.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Remove')),
        ],
      ),
    );
    if (yes == true) await controller.removeTillPrinter(printer.role);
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
