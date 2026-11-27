import 'package:flutter/material.dart';

import 'screens/home_shell.dart';
import 'screens/login_screen.dart';
import 'state/pos_controller.dart';
import 'theme/pos_theme.dart';

class Lokal360App extends StatelessWidget {
  const Lokal360App({super.key, required this.controller});

  final PosController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        return MaterialApp(
          title: 'Lokal360 POS',
          debugShowCheckedModeBanner: false,
          theme: buildPosTheme(controller.settings.theme),
          home: controller.booting
              ? const _BootScreen()
              : controller.signedIn
              ? HomeShell(controller: controller)
              : LoginScreen(
                  initialEmail: controller.settings.savedEmail,
                  initialStay: controller.settings.staySignedIn,
                  busy: controller.loginBusy,
                  error: controller.loginError,
                  onSubmit: controller.signIn,
                ),
        );
      },
    );
  }
}

class _BootScreen extends StatelessWidget {
  const _BootScreen();

  @override
  Widget build(BuildContext context) {
    final colors = colorsOf(context);
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset('assets/branding/lokal360_logo.png', height: 72, fit: BoxFit.contain),
            const SizedBox(height: 12),
            Text('Lokal360 POS', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: colors.text)),
            const SizedBox(height: 16),
            const CircularProgressIndicator(),
          ],
        ),
      ),
    );
  }
}
