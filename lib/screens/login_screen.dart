import 'package:flutter/material.dart';

import '../theme/pos_theme.dart';
import '../widgets/pos_card.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    required this.initialEmail,
    required this.initialStay,
    required this.busy,
    required this.error,
    required this.onSubmit,
  });

  final String initialEmail;
  final bool initialStay;
  final bool busy;
  final String? error;
  final Future<void> Function(String email, String password, bool stay) onSubmit;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  late final TextEditingController _email;
  late final TextEditingController _password;
  late bool _stay;

  @override
  void initState() {
    super.initState();
    _email = TextEditingController(text: widget.initialEmail);
    _password = TextEditingController();
    _stay = widget.initialStay;
  }

  @override
  void didUpdateWidget(LoginScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialEmail != oldWidget.initialEmail && _email.text == oldWidget.initialEmail) {
      _email.text = widget.initialEmail;
    }
    if (widget.initialStay != oldWidget.initialStay) _stay = widget.initialStay;
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = colorsOf(context);
    final wide = MediaQuery.sizeOf(context).width >= 700;
    final form = _form(colors, showLogo: !wide);
    return Scaffold(
      body: SafeArea(
        child: wide
            ? Row(
                children: [
                  Expanded(child: _brand(colors)),
                  Expanded(
                    child: Center(
                      child: SingleChildScrollView(padding: const EdgeInsets.all(32), child: form),
                    ),
                  ),
                ],
              )
            : Center(child: SingleChildScrollView(padding: const EdgeInsets.all(24), child: form)),
      ),
    );
  }

  Widget _brand(PosColors colors) {
    return ColoredBox(
      color: colors.card,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.asset('assets/branding/lokal360_logo.png', height: 96, fit: BoxFit.contain),
              const SizedBox(height: 20),
              Text('Sign in with your employee email and password.', textAlign: TextAlign.center, style: TextStyle(color: colors.muted, fontSize: 18)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _form(PosColors colors, {required bool showLogo}) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440),
      child: PosCard(
        padding: const EdgeInsets.all(28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showLogo) ...[
              Image.asset('assets/branding/lokal360_logo.png', height: 72, alignment: Alignment.centerLeft, fit: BoxFit.contain),
              const SizedBox(height: 12),
            ],
            Text('Lokal360 POS', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: colors.text)),
            if (showLogo) ...[
              const SizedBox(height: 8),
              Text('Sign in with your employee email and password.', style: TextStyle(color: colors.muted, fontSize: 16)),
            ],
            const SizedBox(height: 28),
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(labelText: 'Email'),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _password,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              decoration: const InputDecoration(labelText: 'Password'),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: Text('Stay signed in', style: TextStyle(color: colors.text, fontSize: 16))),
                Switch(value: _stay, onChanged: widget.busy ? null : (value) => setState(() => _stay = value)),
              ],
            ),
            if (widget.error != null) ...[
              const SizedBox(height: 8),
              Text(widget.error!, style: const TextStyle(color: Color(0xffdc2626), fontSize: 15)),
            ],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: widget.busy ? null : _submit,
              child: widget.busy
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('Sign in'),
            ),
          ],
        ),
      ),
    );
  }

  void _submit() {
    widget.onSubmit(_email.text.trim(), _password.text, _stay);
  }
}
