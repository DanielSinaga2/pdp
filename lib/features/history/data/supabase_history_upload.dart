import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../domain/history_repository.dart';

class SupabaseHistoryUpload {
  SupabaseHistoryUpload._();

  static const isConfigured =
      String.fromEnvironment('SUPABASE_URL') != '' &&
      String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY') != '';

  static Future<AuthResponse>? _signIn;

  static Future<void> send(HistoryEntry entry) async {
    final client = Supabase.instance.client;
    final user = await _getUser(client.auth);
    final scannedAt = entry.scannedAt.toUtc().toIso8601String();
    final id = const Uuid().v5(
      Namespace.url.value,
      'padisehat:${user.id}:${entry.id}:$scannedAt',
    );

    await client.from('scan_history').upsert({
      'id': id,
      'user_id': user.id,
      'label_code': entry.label.code,
      'confidence': entry.confidence,
      'scanned_at': scannedAt,
      'is_simulated': entry.isSimulated,
    }, onConflict: 'id');
  }

  static Future<User> _getUser(GoTrueClient auth) async {
    final existingUser = auth.currentSession?.user;
    if (existingUser != null) return existingUser;

    final request = _signIn ??= auth.signInAnonymously();
    try {
      final response = await request;
      final user = response.session?.user;
      if (user == null) throw StateError('Sesi anonim tidak tersedia.');
      return user;
    } finally {
      if (identical(_signIn, request)) _signIn = null;
    }
  }
}
