import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'config/supabase_config.dart';
import 'data/pos_api.dart';
import 'data/settings_store.dart';
import 'domain/settings.dart';
import 'printing/esc_pos_printer.dart';
import 'state/pos_controller.dart';
import 'theme/pos_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations(const [
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  final store = SettingsStore();
  final settings = await store.load();
  if (supabaseUrl.isEmpty || supabaseAnonKey.isEmpty) {
    runApp(MaterialApp(home: _MissingKey(theme: settings.theme)));
    return;
  }
  await Supabase.initialize(url: supabaseUrl, publishableKey: supabaseAnonKey);
  final controller = PosController(
    settingsStore: store,
    api: SupabasePosApi(Supabase.instance.client),
    printer: EscPosPrinter(),
    settings: settings,
  );
  runApp(Lokal360App(controller: controller));
  await controller.boot();
}

class _MissingKey extends StatelessWidget {
  const _MissingKey({required this.theme});

  final PosThemeChoice theme;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Lokal360 POS',
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Lokal360 POS needs the Supabase publishable key from the back office.',
              textAlign: TextAlign.center,
              style: TextStyle(color: PosColors.of(theme).text, fontSize: 18),
            ),
          ),
        ),
      ),
    );
  }
}
