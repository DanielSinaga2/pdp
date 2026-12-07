import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class CloudLoginPage extends StatefulWidget {
  const CloudLoginPage({super.key, required this.client});
  final SupabaseClient client;

  @override
  State<CloudLoginPage> createState() => _CloudLoginPageState();
}

class _CloudLoginPageState extends State<CloudLoginPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _message;

  Future<void> _login() async {
    if (_busy) return;
    if (_email.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _message = 'Isi email dan kata sandi.');
      return;
    }
    setState(() { _busy = true; _message = null; });
    try {
      await widget.client.auth.signInWithPassword(
        email: _email.text.trim(), password: _password.text,
      );
    } on AuthException {
      if (mounted) setState(() => _message =
          'Login gagal. Periksa email, kata sandi, dan status verifikasi akun.');
    } catch (_) {
      if (mounted) setState(() => _message = 'Koneksi gagal. Coba lagi.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('PadiSehat — Masuk')),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(24),
            children: [
              const Text('Masuk untuk menyimpan riwayat pada akun cloud Anda.'),
              const SizedBox(height: 20),
              TextField(controller: _email, enabled: !_busy,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                decoration: const InputDecoration(labelText: 'Email')),
              const SizedBox(height: 12),
              TextField(controller: _password, enabled: !_busy,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Kata sandi')),
              if (_message != null) ...[
                const SizedBox(height: 12),
                Text(_message!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ],
              const SizedBox(height: 20),
              FilledButton(onPressed: _busy ? null : _login,
                child: Text(_busy ? 'Memproses…' : 'Masuk')),
            ],
          ),
        ),
      ),
    ),
  );
}
