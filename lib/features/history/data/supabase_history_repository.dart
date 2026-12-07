import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../knowledge/domain/condition_label.dart';
import '../../settings/domain/settings_repository.dart';
import '../domain/history_repository.dart';

/// Cloud implementation. The local repository remains available in local mode.
/// RLS enforces ownership independently of these client-side filters.
class SupabaseHistoryRepository implements HistoryRepository {
  SupabaseHistoryRepository(this._client);

  final SupabaseClient _client;
  static const _table = 'scan_history';
  static const _bucket = 'scan-photos';
  static const _pageSize = 500;
  static const _maxBytes = 15 * 1024 * 1024;

  Future<String>? _sessionCreation;

  // Create an anonymous identity only when a valid result needs saving.
  // Concurrent saves share the same sign-in request. Existing sessions
  // are reused so prior cloud history remains accessible.
  Future<String> _ensureOwner() async {
    final existing = _client.auth.currentSession?.user.id;
    if (existing != null) return existing;
    final pending = _sessionCreation ??= _createAnonymousOwner();
    try {
      return await pending;
    } finally {
      if (identical(_sessionCreation, pending)) _sessionCreation = null;
    }
  }

  Future<String> _createAnonymousOwner() async {
    await _client.auth.signInAnonymously();
    return _userId();
  }

  String _userId() {
    final id = _client.auth.currentSession?.user.id;
    if (id == null) throw StateError('Sesi penyimpanan cloud belum tersedia.');
    return id;
  }

  void _checkSession(String owner) {
    if (_userId() != owner) throw StateError('Sesi penyimpanan cloud telah berubah.');
  }

  @override
  Future<void> save({
    required ConditionLabel label,
    required double confidence,
    required DateTime scannedAt,
    required bool isSimulated,
    required Uint8List photo,
  }) async {
    if (isSimulated ||
        !confidence.isFinite ||
        confidence < AppSettings.minimumConfidencePercent / 100 ||
        confidence > 1) {
      throw ArgumentError('Hanya prediksi nyata dengan confidence minimal '
          '${AppSettings.minimumConfidencePercent}%.');
    }
    final bytes = await _png(photo);
    final owner = await _ensureOwner();
    _checkSession(owner);
    final random = Random.secure();
    final token = List.generate(
      16, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    final path = '$owner/$token.png';
    await _client.storage.from(_bucket).uploadBinary(
      path,
      bytes,
      fileOptions: const FileOptions(contentType: 'image/png', upsert: false),
    );
    try {
      _checkSession(owner);
      await _client.from(_table).insert({
        'label_code': label.code,
        'confidence': confidence,
        'scanned_at': scannedAt.toUtc().toIso8601String(),
        'photo_path': path,
        'is_simulated': false,
      });
    } catch (_) {
      // A timeout may occur after a successful insert. Only remove the object
      // if a subsequent query confirms that no history row references it.
      try {
        _checkSession(owner);
        final row = await _client.from(_table).select('id')
            .eq('user_id', owner).eq('photo_path', path).maybeSingle();
        if (row == null) {
          _checkSession(owner);
          await _client.storage.from(_bucket).remove([path]);
        } else {
          return;
        }
      } catch (_) {
        // Keep the object if commit status cannot be determined.
      }
      rethrow;
    }
  }

  @override
  Future<List<HistoryEntry>> list({ConditionLabel? label}) async {
    final pending = _sessionCreation;
    if (pending != null) await pending;
    final owner = _client.auth.currentSession?.user.id;
    if (owner == null) return [];
    final entries = <HistoryEntry>[];
    for (var offset = 0; ; offset += _pageSize) {
      _checkSession(owner);
      var query = _client.from(_table)
          .select('id,label_code,confidence,scanned_at,is_simulated')
          .eq('user_id', owner);
      if (label != null) query = query.eq('label_code', label.code);
      final rows = await query.order('scanned_at', ascending: false)
          .order('id', ascending: false).range(offset, offset + _pageSize - 1);
      _checkSession(owner);
      entries.addAll(rows.map((row) => HistoryEntry(
        id: (row['id'] as num).toInt(),
        label: ConditionLabel.values.firstWhere(
          (label) => label.code == row['label_code'],
        ),
        confidence: (row['confidence'] as num).toDouble(),
        scannedAt: DateTime.parse(row['scanned_at'] as String).toUtc(),
        isSimulated: row['is_simulated'] as bool,
      )));
      if (rows.length < _pageSize) return entries;
    }
  }

  Future<String?> _photoPath(int id, String owner) async {
    final row = await _client.from(_table).select('photo_path')
        .eq('id', id).eq('user_id', owner).maybeSingle();
    _checkSession(owner);
    return row?['photo_path'] as String?;
  }

  @override
  Future<Uint8List?> readPhoto(int id) async {
    try {
      final owner = _userId();
      final path = await _photoPath(id, owner);
      if (path == null) return null;
      final bytes = await _client.storage.from(_bucket).download(path);
      _checkSession(owner);
      return bytes;
    } on Exception {
      return null;
    } on StateError {
      return null;
    }
  }

  @override
  Future<void> delete(int id) async {
    final owner = _client.auth.currentSession?.user.id;
    if (owner == null) return;
    final path = await _photoPath(id, owner);
    if (path == null) return;
    // Remove through Storage API, never SQL on storage.objects.
    // If the network fails, keep the row so deletion can be retried.
    await _client.storage.from(_bucket).remove([path]);
    _checkSession(owner);
    await _client.from(_table).delete().eq('id', id).eq('user_id', owner);
  }

  // Decode/re-encode instead of trusting the filename or MIME type.
  // PNG output also omits original EXIF metadata.
  Future<Uint8List> _png(Uint8List original) async {
    final codec = await ui.instantiateImageCodec(original,
        targetWidth: 1200, targetHeight: 1200, allowUpscaling: false);
    try {
      final frame = await codec.getNextFrame();
      try {
        final data = await frame.image.toByteData(format: ui.ImageByteFormat.png);
        if (data == null || data.lengthInBytes > _maxBytes) {
          throw const FormatException('Foto terlalu besar atau tidak valid.');
        }
        return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      } finally {
        frame.image.dispose();
      }
    } finally {
      codec.dispose();
    }
  }
}
